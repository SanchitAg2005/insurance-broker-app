import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  // Access the singleton Supabase client
  static SupabaseClient get client => Supabase.instance.client;

  // Supabase API connection parameters
  // IMPORTANT: For open-source developers, generate your own Supabase project and insert your credentials below:
  static const String supabaseUrl = 'YOUR_SUPABASE_URL';
  static const String supabaseAnonKey = 'YOUR_SUPABASE_ANON_KEY';

  // Secure bucket configurations
  // Ensure these buckets are created as 'Private' in your Supabase Storage console.
  static const String bucketKyc = 'kyc-documents';
  static const String bucketPolicies = 'policy-pdfs';
}
