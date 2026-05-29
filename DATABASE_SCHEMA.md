# Broker Ledger Database Schema & Query Manual

This document details the PostgreSQL database design, relations, security architecture, storage bucket layouts, and database functions for the **Broker Ledger** application. The database is hosted on **Supabase** and leverages advanced Postgres features (atomic functions, triggers, and Row-Level Security).

---

## 1. Entity-Relationship (ER) Diagram

Below is the visual map of our relational schema, illustrating tables, data types, primary/foreign key connections, and cardinality rules.

```mermaid
erDiagram
    brokers {
        uuid id PK
        text name
        timestamp created_at
    }

    clients {
        uuid id PK
        text name
        text phone
        text nickname
        varchar pan_card
        varchar aadhaar_card
        timestamp created_at
        timestamp updated_at
    }

    insurance_providers {
        uuid id PK
        text name
        timestamp created_at
    }

    policies {
        uuid id PK
        uuid client_id FK
        uuid provider_id FK
        uuid broker_id FK
        text category
        text policy_number
        text pdf_path
        date expiry_date
        numeric broker_cost
        numeric selling_premium
        numeric profit "GENERATED"
        text status
        jsonb additional_fields
        uuid parent_policy_id FK
        timestamp created_at
        timestamp updated_at
    }

    kyc_documents {
        uuid id PK
        uuid client_id FK
        text document_type
        text storage_path
        timestamp created_at
    }

    clients ||--o{ policies : "registers policies"
    clients ||--o{ kyc_documents : "owns uploads"
    insurance_providers ||--o{ policies : "underwrites"
    brokers ||--o{ policies : "manages"
    policies ||--o{ policies : "renews (parent/child relationship)"
```

---

## 2. Detailed Data Dictionary

### A. `brokers` Table
Stores registered brokers associated with standard and dynamic ledger items.

| Column | Type | Constraints | Default | Description |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | `PRIMARY KEY` | `gen_random_uuid()` | Unique broker identifier |
| `name` | `TEXT` | `NOT NULL` | - | Full legal or working name |
| `created_at` | `TIMESTAMPTZ`| `NOT NULL` | `now()` | Audit record creation timestamp |

---

### B. `clients` Table
Directory of clients managed by the broker agency.

| Column | Type | Constraints | Default | Description |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | `PRIMARY KEY` | `gen_random_uuid()` | Unique client identifier |
| `name` | `TEXT` | `NOT NULL` | - | Full client name |
| `phone` | `TEXT` | `NOT NULL` | - | Contact mobile/telephone number |
| `nickname` | `TEXT` | `NULL` | - | Client's preferred moniker (for search) |
| `pan_card` | `VARCHAR(10)`| `NULL` | - | India income tax identifier (validated) |
| `aadhaar_card` | `VARCHAR(12)`| `NULL` | - | Unique identification number (12-digit) |
| `created_at` | `TIMESTAMPTZ`| `NOT NULL` | `now()` | Record creation timestamp |
| `updated_at` | `TIMESTAMPTZ`| `NOT NULL` | `now()` | Auto-updated via trigger on modification |

---

### C. `insurance_providers` Table
List of companies/agencies offering insurance products (e.g., Star Health, HDFC Ergo).

| Column | Type | Constraints | Default | Description |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | `PRIMARY KEY` | `gen_random_uuid()` | Unique provider identifier |
| `name` | `TEXT` | `NOT NULL` | - | Corporate name of insurance agency |
| `created_at` | `TIMESTAMPTZ`| `NOT NULL` | `now()` | Record creation timestamp |

---

### D. `policies` Table
The core ledger table tracking policy purchases, renewals, costs, premiums, and statuses.

| Column | Type | Constraints | Default | Description |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | `PRIMARY KEY` | `gen_random_uuid()` | Unique policy identifier |
| `client_id` | `UUID` | `NOT NULL`, `FOREIGN KEY` | - | Reference to `clients(id)` ON DELETE CASCADE |
| `provider_id` | `UUID` | `NOT NULL`, `FOREIGN KEY` | - | Reference to `insurance_providers(id)` ON DELETE CASCADE |
| `broker_id` | `UUID` | `FOREIGN KEY` | - | Reference to `brokers(id)` ON DELETE SET NULL |
| `category` | `TEXT` | `NOT NULL`, `CHECK(category IN ('VEHICLE', 'HEALTH', 'OFFICE'))` | - | Standard policy insurance category |
| `policy_number` | `TEXT` | `NOT NULL` | - | Numeric/alphanumeric agency identifier |
| `pdf_path` | `TEXT` | `NULL` | - | File path to private storage vault |
| `expiry_date` | `DATE` | `NOT NULL` | - | Exact end-date of active coverage (YYYY-MM-DD) |
| `broker_cost` | `NUMERIC(12,2)`| `NOT NULL` | - | Purchase price paid by the broker agency |
| `selling_premium`| `NUMERIC(12,2)`| `NOT NULL` | - | Total price charged to client |
| **`profit`** | `NUMERIC(12,2)`| **`GENERATED ALWAYS AS STORED`** | `selling_premium - broker_cost` | **Auto-computed** difference (Database-enforced) |
| `status` | `TEXT` | `NOT NULL`, `CHECK(status IN ('ACTIVE', 'EXPIRING', 'RENEWED', 'DISCONTINUED', 'EXPIRED'))` | - | Operational state of the contract |
| `additional_fields`| `JSONB` | `NOT NULL` | `'{}'::jsonb` | Extensible schemaless fields (Postgres JSONB) |
| `parent_policy_id`| `UUID` | `FOREIGN KEY` | - | Reference to `policies(id)` ON DELETE SET NULL |
| `created_at` | `TIMESTAMPTZ`| `NOT NULL` | `now()` | Record creation timestamp |
| `updated_at` | `TIMESTAMPTZ`| `NOT NULL` | `now()` | Auto-updated via trigger on modification |

---

### E. `kyc_documents` Table
Tracks uploads linked to client verification dossiers.

| Column | Type | Constraints | Default | Description |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `UUID` | `PRIMARY KEY` | `gen_random_uuid()` | Unique document identifier |
| `client_id` | `UUID` | `NOT NULL`, `FOREIGN KEY` | - | Reference to `clients(id)` ON DELETE CASCADE |
| `document_type` | `TEXT` | `NOT NULL`, `CHECK(document_type IN ('PAN_IMAGE', 'AADHAAR_IMAGE', 'CUSTOM'))` | - | Identifies uploaded image segment |
| `storage_path` | `TEXT` | `NOT NULL` | - | Location path inside private KYC storage bucket |
| `created_at` | `TIMESTAMPTZ`| `NOT NULL` | `now()` | Record creation timestamp |

---

## 3. Storage Bucket Topography

Supabase Object Storage is configured with two specialized, highly-secure **private buckets** (unreachable by default without authenticated, signed temporary URLs).

### A. KYC Documents Bucket (`kyc-documents`)
* **Purpose**: Houses private scans of client PAN cards, Aadhaar cards, and photo verifications.
* **Access Mode**: Private. Requires generating transient signed URLs (valid for 300 seconds / 5 minutes) via `SupabaseClientRepository.getKycSignedUrl`.
* **Path Architecture**:
  ```
  kyc-documents/
  └── client_<client_uuid>/
      ├── pan_card_<timestamp>.jpg
      └── aadhaar_card_<timestamp>.jpg
  ```

### B. Policy PDFs Bucket (`policy-pdfs`)
* **Purpose**: Storage vault for raw official policy certificates.
* **Access Mode**: Private. Requires generating temporary signed links (valid for 5 minutes) via `SupabasePolicyRepository.getPolicySignedUrl`.
* **Path Architecture**:
  ```
  policy-pdfs/
  └── client_<client_uuid>/
      └── policy_<timestamp>.pdf
  ```

---

## 4. Query Performance Optimization (Indexes)

We have created targeted B-tree indexes to handle critical access paths efficiently, avoiding expensive sequential scans as data scales.

1. **Client Name Searching**:
   ```sql
   CREATE INDEX IF NOT EXISTS idx_clients_name ON public.clients (name);
   CREATE INDEX IF NOT EXISTS idx_clients_nickname ON public.clients (nickname);
   ```
   *Optimizes text matches when typing in the Clients tab.*

2. **Policy Ledger Sorting & Filtering**:
   ```sql
   CREATE INDEX IF NOT EXISTS idx_policies_client_expiry ON public.policies (client_id, expiry_date DESC);
   ```
   *Ensures the policies list in Client Details displays instantly, sorted newest-first.*

3. **Dashboard Feeds (Partial Indexing)**:
   ```sql
   CREATE INDEX IF NOT EXISTS idx_policies_active_expiring 
   ON public.policies (expiry_date ASC) 
   WHERE status IN ('ACTIVE', 'EXPIRING');
   ```
   *Optimizes alert lookups and active counting metrics by excluding discontinued, renewed, or expired records.*

---

## 5. Security Architecture (RLS)

All client-facing tables have **Row Level Security (RLS)** active. In production, this prevents unauthorized database direct reads/writes. For this agency-wide broker portal, the security model permits full access to any client running an **authenticated session** (`TO authenticated` in Supabase Auth):

```sql
ALTER TABLE public.brokers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.insurance_providers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kyc_documents ENABLE ROW LEVEL SECURITY;

-- Dynamic access policy example
CREATE POLICY "Allow authenticated users full access" 
ON public.policies FOR ALL TO authenticated USING (true) WITH CHECK (true);
```

---

## 6. Stored Procedures (Postgres RPC Functions)

### A. Atomic Policy Renewal Transaction (`renew_policy_transaction`)
Handles policy rollover atomically in a database transaction to ensure there is no state mismatch between old and renewed versions.
* **Triggered by**: Dart `SupabasePolicyRepository.renewPolicy`
* **Behavior**:
  1. Updates the status of the expired policy (`old_policy_id`) to `'RENEWED'`.
  2. Inserts a new policy row pointing back to the predecessor (`parent_policy_id`), setting status to `'ACTIVE'`.

```sql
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
    -- 1. Update old policy status to 'RENEWED'
    UPDATE public.policies
    SET status = 'RENEWED',
        updated_at = NOW()
    WHERE id = old_policy_id;

    -- 2. Insert the new active policy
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
```

### B. Automated Expiry Status Evaluator (`sync_expiry_statuses`)
A utility routine meant to run as a daily cron scheduler (using Supabase `pg_cron` or Edge Functions). It automatically changes active policy statuses as they approach or pass their expiration limits.

```sql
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
```

---

## 7. How to Deploy the Schema in Supabase

1. Open your **Supabase Dashboard** (https://supabase.com).
2. Select your project **broker-policy-app**.
3. In the left-hand sidebar, click on the **SQL Editor** tab (symbol `SQL`).
4. Click **New Query** to open an empty SQL editor worksheet.
5. Copy the entire contents of `supabase_schema.sql` from your project root.
6. Paste the SQL code into the editor worksheet.
7. Click **Run** in the bottom-right corner.
8. Validate that all tables, indexes, triggers, policies, and functions successfully compiled in green.
