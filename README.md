# 🚀 Broker Ledger - Open Source Boilerplate

Welcome to the **Broker Ledger** open-source boilerplate! This repository is a clean, dependency-ready, and production-hardened Flutter application designed for insurance brokers to manage clients, policies (Vehicle, Health, Office), KYC dossiers, alerts, and automatic expiry rollovers.

This template is **100% credential-free** and configured to let you plug in your own **Supabase** backend and start coding or customizing instantly.

---

## 🛠️ Features Included

- **Client Directory**: Track clients, contact info, nicknames, PAN, and Aadhaar identifiers.
- **Policies Ledger**: Manage active, expiring, renewed, and discontinued policies across multiple categories (Vehicle, Health, Office).
- **KYC & Document Vault**: Safe upload and retrieval of private document scans with transient signed URLs.
- **Automated Expiry Calculations**: Calculated column metrics, automated database alerts, and status triggers.
- **Atomic Rollover Transaction**: Postgres-native stored procedures (RPC) to handle policy renewals securely in a single transaction.
- **Premium Dark Aesthetics**: Harmonious dark layout built with customized color palettes, modern typography, glassmorphic cards, and high-performance widgets.

---

## 🏗️ Quick Setup Guide

Follow these simple steps to deploy your backend and connect your Flutter app:

### 1. Set Up Your Supabase Backend
1. Go to [Supabase](https://supabase.com) and create a free project.
2. Once your project is ready, click on the **SQL Editor** tab in the Supabase Sidebar.
3. Click **New Query** to create an empty worksheet.
4. Copy the entire contents of [**`supabase_schema.sql`**](./supabase_schema.sql) from this project root, paste it into the editor, and click **Run**.
   *This will automatically generate all tables, relations, triggers, indexes, security policies, and stored procedures.*

### 2. Configure Private Storage Buckets
The application stores private PDFs and KYC documents in highly-secure, non-public vaults.
1. In the Supabase Sidebar, click on **Storage**.
2. Click **New Bucket** and create a bucket named:
   *   `kyc-documents`
3. Click **New Bucket** and create another bucket named:
   *   `policy-pdfs`
4. **IMPORTANT**: Ensure both buckets are set to **Private** so that files cannot be accessed via direct public links. *The application handles access by automatically requesting secure, temporary signed URLs.*

### 3. Connect the Flutter Application
Open the boilerplate code in your favorite editor (VS Code, Android Studio, etc.):
1. Navigate to [`lib/core/supabase/supabase_config.dart`](./lib/core/supabase/supabase_config.dart).
2. Locate the `supabaseUrl` and `supabaseAnonKey` parameters:
   ```dart
   // Supabase API connection parameters
   static const String supabaseUrl = 'YOUR_SUPABASE_URL';
   static const String supabaseAnonKey = 'YOUR_SUPABASE_ANON_KEY';
   ```
3. Replace `'YOUR_SUPABASE_URL'` and `'YOUR_SUPABASE_ANON_KEY'` with the actual values from your **Supabase Dashboard** (found under *Project Settings -> API*).

---

## 🚀 Running the App

Once your credentials are in place:

1. Fetch dependencies:
   ```bash
   flutter pub get
   ```
2. Build and run:
   ```bash
   flutter run
   ```

---

## 📈 Database Schema Diagram

For a full reference of tables, datatypes, and indexing structures, refer to [**`DATABASE_SCHEMA.md`**](./DATABASE_SCHEMA.md).

```mermaid
erDiagram
    brokers ||--o{ policies : "manages"
    clients ||--o{ policies : "registers policies"
    clients ||--o{ kyc_documents : "owns uploads"
    insurance_providers ||--o{ policies : "underwrites"
    policies ||--o{ policies : "renews (parent/child)"
```

---

## 🤝 Contributing

Contributions are welcome! Please feel free to open a Pull Request or report bugs in the repository issue tracker.
