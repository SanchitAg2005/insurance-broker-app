-- Supabase PostgreSQL Schema for Broker Ledger (broker_policy_app)
-- This file contains all DDL, Constraints, Indexes, Triggers, RLS, and Stored Procedures.

-- Enable UUID extension if not already enabled
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =========================================================================
-- 1. TABLES & CONSTRAINTS
-- =========================================================================

-- A. Brokers Table
CREATE TABLE IF NOT EXISTS public.brokers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

-- B. Clients Table
CREATE TABLE IF NOT EXISTS public.clients (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    phone TEXT NOT NULL,
    nickname TEXT,
    pan_card VARCHAR(10),
    aadhaar_card VARCHAR(12),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

-- C. Insurance Providers Table
CREATE TABLE IF NOT EXISTS public.insurance_providers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

-- D. Policies Table
CREATE TABLE IF NOT EXISTS public.policies (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.clients(id) ON DELETE CASCADE,
    provider_id UUID NOT NULL REFERENCES public.insurance_providers(id) ON DELETE CASCADE,
    broker_id UUID REFERENCES public.brokers(id) ON DELETE SET NULL,
    category TEXT NOT NULL CHECK (category IN ('VEHICLE', 'HEALTH', 'OFFICE')),
    policy_number TEXT NOT NULL,
    pdf_path TEXT,
    expiry_date DATE NOT NULL,
    broker_cost NUMERIC(12, 2) NOT NULL,
    selling_premium NUMERIC(12, 2) NOT NULL,
    
    -- Calculated Column (Premium feature: auto-computed in Database for perfect audit/reporting)
    profit NUMERIC(12, 2) GENERATED ALWAYS AS (selling_premium - broker_cost) STORED,
    
    status TEXT NOT NULL CHECK (status IN ('ACTIVE', 'EXPIRING', 'RENEWED', 'DISCONTINUED', 'EXPIRED')),
    additional_fields JSONB NOT NULL DEFAULT '{}'::jsonb,
    parent_policy_id UUID REFERENCES public.policies(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

-- E. KYC Documents Table
CREATE TABLE IF NOT EXISTS public.kyc_documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.clients(id) ON DELETE CASCADE,
    document_type TEXT NOT NULL CHECK (document_type IN ('PAN_IMAGE', 'AADHAAR_IMAGE', 'CUSTOM')),
    storage_path TEXT NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);


-- =========================================================================
-- 2. AUTO-UPDATE TIMESTAMPS (TRIGGERS)
-- =========================================================================

-- Trigger function to automatically refresh the updated_at column
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Apply to clients table
CREATE OR REPLACE TRIGGER update_clients_updated_at
BEFORE UPDATE ON public.clients
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();

-- Apply to policies table
CREATE OR REPLACE TRIGGER update_policies_updated_at
BEFORE UPDATE ON public.policies
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();


-- =========================================================================
-- 3. INDEXES FOR PERFORMANCE OPTIMIZATION
-- =========================================================================

-- Optimize client-specific lookups & sorting by name
CREATE INDEX IF NOT EXISTS idx_clients_name ON public.clients (name);
CREATE INDEX IF NOT EXISTS idx_clients_nickname ON public.clients (nickname);

-- Optimize fetching policies for a client ordered by expiry date (client details view)
CREATE INDEX IF NOT EXISTS idx_policies_client_expiry ON public.policies (client_id, expiry_date DESC);

-- Partial index for active and expiring policies (dashboard dashboard feeds, metric counts)
CREATE INDEX IF NOT EXISTS idx_policies_active_expiring 
ON public.policies (expiry_date ASC) 
WHERE status IN ('ACTIVE', 'EXPIRING');

-- Optimize KYC document lookups per client
CREATE INDEX IF NOT EXISTS idx_kyc_documents_client ON public.kyc_documents (client_id, created_at DESC);


-- =========================================================================
-- 4. ROW LEVEL SECURITY (RLS) POLICIES
-- =========================================================================

-- Enable Row Level Security on all tables
ALTER TABLE public.brokers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.insurance_providers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kyc_documents ENABLE ROW LEVEL SECURITY;

-- Create basic access policies allowing authenticated app users full CRUD operations
-- (Standard secure setup for multi-device synchronized brokers app)

CREATE POLICY "Allow authenticated users full access on brokers" 
ON public.brokers FOR ALL TO authenticated USING (true) WITH CHECK (true);

CREATE POLICY "Allow authenticated users full access on clients" 
ON public.clients FOR ALL TO authenticated USING (true) WITH CHECK (true);

CREATE POLICY "Allow authenticated users full access on insurance_providers" 
ON public.insurance_providers FOR ALL TO authenticated USING (true) WITH CHECK (true);

CREATE POLICY "Allow authenticated users full access on policies" 
ON public.policies FOR ALL TO authenticated USING (true) WITH CHECK (true);

CREATE POLICY "Allow authenticated users full access on kyc_documents" 
ON public.kyc_documents FOR ALL TO authenticated USING (true) WITH CHECK (true);


-- =========================================================================
-- 5. STORED PROCEDURES (POSTGRES RPC FUNCTIONS)
-- =========================================================================

/**
 * Atomic transaction to handle policy renewal.
 * 1. Updates the status of the old policy to 'RENEWED'.
 * 2. Creates the new policy, linking it back to the old policy as parent_policy_id.
 */
CREATE OR REPLACE FUNCTION public.renew_policy_transaction(
    old_policy_id UUID,
    new_client_id UUID,
    new_provider_id UUID,
    new_category TEXT,
    new_policy_number TEXT,
    new_pdf_path TEXT,
    new_expiry_date DATE,
    new_broker_cost NUMERIC,
    new_selling_premium NUMERIC,
    new_additional_fields JSONB
)
RETURNS VOID AS $$
BEGIN
    -- Step A: Set old policy to RENEWED
    UPDATE public.policies
    SET status = 'RENEWED',
        updated_at = NOW()
    WHERE id = old_policy_id;

    -- Step B: Insert the new renewed policy
    INSERT INTO public.policies (
        client_id,
        provider_id,
        category,
        policy_number,
        pdf_path,
        expiry_date,
        broker_cost,
        selling_premium,
        status,
        additional_fields,
        parent_policy_id
    ) VALUES (
        new_client_id,
        new_provider_id,
        new_category,
        new_policy_number,
        new_pdf_path,
        new_expiry_date,
        new_broker_cost,
        new_selling_premium,
        'ACTIVE',
        new_additional_fields,
        old_policy_id
    );
END;
$$ LANGUAGE plpgsql;


/**
 * Background Automation:
 * Function that can be executed periodically (e.g. daily cron job) to 
 * transition policies to 'EXPIRING' or 'EXPIRED' based on the system date.
 */
CREATE OR REPLACE FUNCTION public.sync_expiry_statuses()
RETURNS VOID AS $$
BEGIN
    -- 1. Transition 'ACTIVE' to 'EXPIRING' if expiring in 30 days or less
    UPDATE public.policies
    SET status = 'EXPIRING',
        updated_at = NOW()
    WHERE status = 'ACTIVE'
      AND expiry_date <= (CURRENT_DATE + INTERVAL '30 days')
      AND expiry_date >= CURRENT_DATE;

    -- 2. Transition 'ACTIVE' or 'EXPIRING' to 'EXPIRED' if the expiry date has passed
    UPDATE public.policies
    SET status = 'EXPIRED',
        updated_at = NOW()
    WHERE status IN ('ACTIVE', 'EXPIRING')
      AND expiry_date < CURRENT_DATE;
END;
$$ LANGUAGE plpgsql;
