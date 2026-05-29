import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/broker.dart';
import '../repositories/broker_repository.dart';
import '../core/supabase/supabase_config.dart';

final brokerRepositoryProvider = Provider<BrokerRepository>((ref) {
  return SupabaseBrokerRepository(SupabaseConfig.client);
});

class BrokerListNotifier extends StateNotifier<AsyncValue<List<Broker>>> {
  final BrokerRepository _repository;

  BrokerListNotifier(this._repository) : super(const AsyncValue.loading()) {
    fetchBrokers();
  }

  Future<void> fetchBrokers() async {
    state = const AsyncValue.loading();
    try {
      final brokers = await _repository.getBrokers();
      state = AsyncValue.data(brokers);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> createBroker(String name) async {
    try {
      final newBroker = await _repository.createBroker(name);
      state.whenData((list) {
        state = AsyncValue.data([...list, newBroker]..sort((a, b) => a.name.compareTo(b.name)));
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<void> updateBroker(String id, String name) async {
    try {
      final updatedBroker = await _repository.updateBroker(id, name);
      state.whenData((list) {
        final updatedList = list.map((b) => b.id == id ? updatedBroker : b).toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        state = AsyncValue.data(updatedList);
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteBroker(String id) async {
    try {
      await _repository.deleteBroker(id);
      state.whenData((list) {
        state = AsyncValue.data(list.where((b) => b.id != id).toList());
      });
    } catch (e) {
      rethrow;
    }
  }
}

final brokerListProvider = StateNotifierProvider<BrokerListNotifier, AsyncValue<List<Broker>>>((ref) {
  return BrokerListNotifier(ref.watch(brokerRepositoryProvider));
});
