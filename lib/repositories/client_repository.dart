import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/client.dart';
import '../models/kyc_document.dart';
import '../core/supabase/supabase_config.dart';

abstract class ClientRepository {
  Future<List<Client>> getClients();
  Future<List<Client>> searchClients(String query);
  Future<Client> createClient(Client client);
  Future<Client> updateClient(Client client);
  Future<void> deleteClient(String id);
  
  // KYC Operations
  Future<List<KycDocument>> getKycDocuments(String clientId);
  Future<KycDocument> uploadKycDocument({
    required String clientId,
    required String documentType,
    required String localPath,
    required String fileName,
  });
  Future<String> getKycSignedUrl(String storagePath);
  Future<void> deleteKycDocument(String id, String storagePath);
}

class SupabaseClientRepository implements ClientRepository {
  final SupabaseClient _supabase;

  SupabaseClientRepository(this._supabase);

  @override
  Future<List<Client>> getClients() async {
    final response = await _supabase
        .from('clients')
        .select()
        .order('name', ascending: true);
    
    return (response as List).map((json) => Client.fromJson(json as Map<String, dynamic>)).toList();
  }

  @override
  Future<List<Client>> searchClients(String query) async {
    if (query.isEmpty) return getClients();
    
    final response = await _supabase
        .from('clients')
        .select()
        .or('name.ilike.%$query%,nickname.ilike.%$query%')
        .order('name', ascending: true);
        
    return (response as List).map((json) => Client.fromJson(json as Map<String, dynamic>)).toList();
  }

  @override
  Future<Client> createClient(Client client) async {
    // Exclude id from insert to let PostgreSQL generate a random UUID
    final data = {
      'name': client.name,
      'phone': client.phone,
      'nickname': client.nickname,
      'pan_card': client.panCard,
      'aadhaar_card': client.aadhaarCard,
    };
    
    final response = await _supabase
        .from('clients')
        .insert(data)
        .select()
        .single();
        
    return Client.fromJson(response);
  }

  @override
  Future<Client> updateClient(Client client) async {
    final data = {
      'name': client.name,
      'phone': client.phone,
      'nickname': client.nickname,
      'pan_card': client.panCard,
      'aadhaar_card': client.aadhaarCard,
    };
    
    final response = await _supabase
        .from('clients')
        .update(data)
        .eq('id', client.id)
        .select()
        .single();
        
    return Client.fromJson(response);
  }

  @override
  Future<void> deleteClient(String id) async {
    await _supabase.from('clients').delete().eq('id', id);
  }

  // --- KYC OPERATIONS ---
  
  @override
  Future<List<KycDocument>> getKycDocuments(String clientId) async {
    final response = await _supabase
        .from('kyc_documents')
        .select()
        .eq('client_id', clientId)
        .order('created_at', ascending: false);
        
    return (response as List).map((json) => KycDocument.fromJson(json as Map<String, dynamic>)).toList();
  }

  @override
  Future<KycDocument> uploadKycDocument({
    required String clientId,
    required String documentType,
    required String localPath,
    required String fileName,
  }) async {
    final file = File(localPath);
    final storagePath = 'client_$clientId/$fileName';
    
    // 1. Upload file binary to private storage bucket
    await _supabase.storage.from(SupabaseConfig.bucketKyc).upload(
      storagePath,
      file,
      fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
    );
    
    // 2. Insert metadata record in DB
    final response = await _supabase
        .from('kyc_documents')
        .insert({
          'client_id': clientId,
          'document_type': documentType,
          'storage_path': storagePath,
        })
        .select()
        .single();
        
    return KycDocument.fromJson(response);
  }

  @override
  Future<String> getKycSignedUrl(String storagePath) async {
    // Generate temporary link valid for 5 minutes (300 seconds)
    return await _supabase.storage
        .from(SupabaseConfig.bucketKyc)
        .createSignedUrl(storagePath, 300);
  }

  @override
  Future<void> deleteKycDocument(String id, String storagePath) async {
    // 1. Remove DB metadata entry
    await _supabase.from('kyc_documents').delete().eq('id', id);
    
    // 2. Delete file binary from storage bucket
    try {
      await _supabase.storage.from(SupabaseConfig.bucketKyc).remove([storagePath]);
    } catch (_) {
      // Gracefully continue if the file is already missing from storage
    }
  }
}
