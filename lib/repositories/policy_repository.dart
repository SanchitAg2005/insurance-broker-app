import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/policy.dart';
import '../core/supabase/supabase_config.dart';

abstract class PolicyRepository {
  Future<List<Policy>> getClientPolicies(String clientId);
  Future<Policy> getPolicyById(String policyId);
  Future<Policy> createPolicy(Policy policy, String? localPdfPath);
  Future<Policy> updatePolicy(Policy policy, String? newPdfPath);
  Future<void> deletePolicy(String id, String? pdfPath);
  
  // Custom workflows
  Future<List<Policy>> getExpiryAlerts();
  Future<int> getActivePoliciesCount();
  Future<void> renewPolicy({
    required String oldPolicyId,
    required Policy newPolicy,
    String? localPdfPath,
  });
  Future<void> discontinuePolicy(String id);
  Future<String> getPolicySignedUrl(String storagePath);
}

class SupabasePolicyRepository implements PolicyRepository {
  final SupabaseClient _supabase;

  SupabasePolicyRepository(this._supabase);

  @override
  Future<List<Policy>> getClientPolicies(String clientId) async {
    final response = await _supabase
        .from('policies')
        .select()
        .eq('client_id', clientId)
        .order('expiry_date', ascending: false);
        
    return (response as List).map((json) => Policy.fromJson(json as Map<String, dynamic>)).toList();
  }

  @override
  Future<Policy> getPolicyById(String policyId) async {
    final response = await _supabase
        .from('policies')
        .select()
        .eq('id', policyId)
        .single();
        
    return Policy.fromJson(response);
  }

  @override
  Future<Policy> createPolicy(Policy policy, String? localPdfPath) async {
    String? uploadedPath;
    
    // 1. Upload PDF if selected
    if (localPdfPath != null) {
      final file = File(localPdfPath);
      final uniqueName = 'policy_${DateTime.now().millisecondsSinceEpoch}.pdf';
      uploadedPath = 'client_${policy.clientId}/$uniqueName';
      
      await _supabase.storage.from(SupabaseConfig.bucketPolicies).upload(
        uploadedPath,
        file,
        fileOptions: const FileOptions(contentType: 'application/pdf', upsert: true),
      );
    }
    
    // 2. Write Policy row
    final data = {
      'client_id': policy.clientId,
      'provider_id': policy.providerId,
      'broker_id': policy.brokerId,
      'category': policy.category,
      'policy_number': policy.policyNumber,
      'pdf_path': uploadedPath ?? policy.pdfPath,
      'expiry_date': policy.expiryDate.toIso8601String().substring(0, 10),
      'broker_cost': policy.brokerCost,
      'selling_premium': policy.sellingPremium,
      'status': policy.status,
      'additional_fields': policy.additionalFields,
      'parent_policy_id': policy.parentPolicyId,
    };
    
    final response = await _supabase
        .from('policies')
        .insert(data)
        .select()
        .single();
        
    return Policy.fromJson(response);
  }

  @override
  Future<Policy> updatePolicy(Policy policy, String? newPdfPath) async {
    String? uploadedPath = policy.pdfPath;
    
    // Upload new PDF if selected
    if (newPdfPath != null) {
      final file = File(newPdfPath);
      final uniqueName = 'policy_${DateTime.now().millisecondsSinceEpoch}.pdf';
      uploadedPath = 'client_${policy.clientId}/$uniqueName';
      
      await _supabase.storage.from(SupabaseConfig.bucketPolicies).upload(
        uploadedPath,
        file,
        fileOptions: const FileOptions(contentType: 'application/pdf', upsert: true),
      );
      
      // Delete old PDF if it exists
      if (policy.pdfPath != null) {
        try {
          await _supabase.storage.from(SupabaseConfig.bucketPolicies).remove([policy.pdfPath!]);
        } catch (_) {}
      }
    }
    
    final data = {
      'provider_id': policy.providerId,
      'broker_id': policy.brokerId,
      'category': policy.category,
      'policy_number': policy.policyNumber,
      'pdf_path': uploadedPath,
      'expiry_date': policy.expiryDate.toIso8601String().substring(0, 10),
      'broker_cost': policy.brokerCost,
      'selling_premium': policy.sellingPremium,
      'status': policy.status,
      'additional_fields': policy.additionalFields,
    };
    
    final response = await _supabase
        .from('policies')
        .update(data)
        .eq('id', policy.id)
        .select()
        .single();
        
    return Policy.fromJson(response);
  }

  @override
  Future<void> deletePolicy(String id, String? pdfPath) async {
    // 1. Remove DB entry
    await _supabase.from('policies').delete().eq('id', id);
    
    // 2. Remove PDF from storage
    if (pdfPath != null) {
      try {
        await _supabase.storage.from(SupabaseConfig.bucketPolicies).remove([pdfPath]);
      } catch (_) {}
    }
  }

  // --- CUSTOM WORKFLOWS ---

  @override
  Future<List<Policy>> getExpiryAlerts() async {
    // Fetch policies expiring in <= 30 days that are still ACTIVE or EXPIRING
    final response = await _supabase
        .from('policies')
        .select()
        .or('status.eq.ACTIVE,status.eq.EXPIRING')
        .lte('expiry_date', DateTime.now().add(const Duration(days: 30)).toIso8601String().substring(0, 10))
        .order('expiry_date', ascending: true);
        
    return (response as List).map((json) => Policy.fromJson(json as Map<String, dynamic>)).toList();
  }

  @override
  Future<int> getActivePoliciesCount() async {
    final response = await _supabase
        .from('policies')
        .select('id')
        .or('status.eq.ACTIVE,status.eq.EXPIRING');
    return (response as List).length;
  }

  @override
  Future<void> renewPolicy({
    required String oldPolicyId,
    required Policy newPolicy,
    String? localPdfPath,
  }) async {
    String? uploadedPath;
    String? oldPdfPath;

    // 1. Fetch old policy's PDF path before execution
    try {
      final oldPolicyResponse = await _supabase
          .from('policies')
          .select('pdf_path')
          .eq('id', oldPolicyId)
          .single();
      oldPdfPath = oldPolicyResponse['pdf_path'] as String?;
    } catch (_) {}
    
    // 2. Upload new PDF if selected
    if (localPdfPath != null) {
      final file = File(localPdfPath);
      final uniqueName = 'policy_${DateTime.now().millisecondsSinceEpoch}.pdf';
      uploadedPath = 'client_${newPolicy.clientId}/$uniqueName';
      
      await _supabase.storage.from(SupabaseConfig.bucketPolicies).upload(
        uploadedPath,
        file,
        fileOptions: const FileOptions(contentType: 'application/pdf', upsert: true),
      );
    }
    
    try {
      // 3. Execute database-level Postgres atomic transaction via RPC
      await _supabase.rpc('renew_policy_transaction', params: {
        'old_policy_id': oldPolicyId,
        'new_client_id': newPolicy.clientId,
        'new_provider_id': newPolicy.providerId,
        'new_category': newPolicy.category,
        'new_policy_number': newPolicy.policyNumber,
        'new_pdf_path': uploadedPath ?? newPolicy.pdfPath,
        'new_expiry_date': newPolicy.expiryDate.toIso8601String().substring(0, 10),
        'new_broker_cost': newPolicy.brokerCost,
        'new_selling_premium': newPolicy.sellingPremium,
        'new_additional_fields': newPolicy.additionalFields,
      });

      // 4. Update the newly created policy to set its broker_id
      if (newPolicy.brokerId != null) {
        try {
          await _supabase
              .from('policies')
              .update({'broker_id': newPolicy.brokerId})
              .eq('parent_policy_id', oldPolicyId);
        } catch (_) {}
      }

      // 5. Update database: Set old policy's pdf_path to NULL
      await _supabase
          .from('policies')
          .update({'pdf_path': null})
          .eq('id', oldPolicyId);

      // 5. Delete old PDF from physical storage bucket
      if (oldPdfPath != null) {
        try {
          await _supabase.storage
              .from(SupabaseConfig.bucketPolicies)
              .remove([oldPdfPath]);
        } catch (_) {}
      }
    } catch (e) {
      // 3. Storage Rollback: Auto-delete the uploaded PDF if DB insert fails
      if (uploadedPath != null) {
        try {
          await _supabase.storage.from(SupabaseConfig.bucketPolicies).remove([uploadedPath]);
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<void> discontinuePolicy(String id) async {
    await _supabase
        .from('policies')
        .update({'status': 'DISCONTINUED'})
        .eq('id', id);
  }

  @override
  Future<String> getPolicySignedUrl(String storagePath) async {
    return await _supabase.storage
        .from(SupabaseConfig.bucketPolicies)
        .createSignedUrl(storagePath, 300);
  }
}
