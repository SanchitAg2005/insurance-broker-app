import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/provider.dart';

abstract class ProviderRepository {
  Future<List<InsuranceProvider>> getProviders();
  Future<InsuranceProvider> createProvider(String name);
  Future<InsuranceProvider> updateProvider(String id, String name);
  Future<void> deleteProvider(String id);
}

class SupabaseProviderRepository implements ProviderRepository {
  final SupabaseClient _supabase;

  SupabaseProviderRepository(this._supabase);

  @override
  Future<List<InsuranceProvider>> getProviders() async {
    final response = await _supabase
        .from('insurance_providers')
        .select()
        .order('name', ascending: true);
        
    return (response as List).map((json) => InsuranceProvider.fromJson(json as Map<String, dynamic>)).toList();
  }

  @override
  Future<InsuranceProvider> createProvider(String name) async {
    final response = await _supabase
        .from('insurance_providers')
        .insert({'name': name})
        .select()
        .single();
        
    return InsuranceProvider.fromJson(response);
  }

  @override
  Future<InsuranceProvider> updateProvider(String id, String name) async {
    final response = await _supabase
        .from('insurance_providers')
        .update({'name': name})
        .eq('id', id)
        .select()
        .single();
        
    return InsuranceProvider.fromJson(response);
  }

  @override
  Future<void> deleteProvider(String id) async {
    await _supabase
        .from('insurance_providers')
        .delete()
        .eq('id', id);
  }
}
