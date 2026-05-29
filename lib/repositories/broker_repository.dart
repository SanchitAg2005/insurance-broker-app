import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/broker.dart';

abstract class BrokerRepository {
  Future<List<Broker>> getBrokers();
  Future<Broker> createBroker(String name);
  Future<Broker> updateBroker(String id, String name);
  Future<void> deleteBroker(String id);
}

class SupabaseBrokerRepository implements BrokerRepository {
  final SupabaseClient _supabase;

  SupabaseBrokerRepository(this._supabase);

  @override
  Future<List<Broker>> getBrokers() async {
    final response = await _supabase
        .from('brokers')
        .select()
        .order('name', ascending: true);
        
    return (response as List).map((json) => Broker.fromJson(json as Map<String, dynamic>)).toList();
  }

  @override
  Future<Broker> createBroker(String name) async {
    final response = await _supabase
        .from('brokers')
        .insert({'name': name})
        .select()
        .single();
        
    return Broker.fromJson(response);
  }

  @override
  Future<Broker> updateBroker(String id, String name) async {
    final response = await _supabase
        .from('brokers')
        .update({'name': name})
        .eq('id', id)
        .select()
        .single();
        
    return Broker.fromJson(response);
  }

  @override
  Future<void> deleteBroker(String id) async {
    await _supabase
        .from('brokers')
        .delete()
        .eq('id', id);
  }
}
