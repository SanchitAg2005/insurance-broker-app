import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/provider.dart';
import '../repositories/provider_repository.dart';
import '../core/supabase/supabase_config.dart';

final providerRepositoryProvider = Provider<ProviderRepository>((ref) {
  return SupabaseProviderRepository(SupabaseConfig.client);
});

class ProviderListNotifier extends StateNotifier<AsyncValue<List<InsuranceProvider>>> {
  final ProviderRepository _repository;

  ProviderListNotifier(this._repository) : super(const AsyncValue.loading()) {
    fetchProviders();
  }

  Future<void> fetchProviders() async {
    state = const AsyncValue.loading();
    try {
      final providers = await _repository.getProviders();
      state = AsyncValue.data(providers);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> createProvider(String name) async {
    try {
      final newProvider = await _repository.createProvider(name);
      state.whenData((list) {
        state = AsyncValue.data([...list, newProvider]..sort((a, b) => a.name.compareTo(b.name)));
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<void> updateProvider(String id, String name) async {
    try {
      final updatedProvider = await _repository.updateProvider(id, name);
      state.whenData((list) {
        final updatedList = list.map((p) => p.id == id ? updatedProvider : p).toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        state = AsyncValue.data(updatedList);
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteProvider(String id) async {
    try {
      await _repository.deleteProvider(id);
      state.whenData((list) {
        state = AsyncValue.data(list.where((p) => p.id != id).toList());
      });
    } catch (e) {
      rethrow;
    }
  }
}

final providerListProvider = StateNotifierProvider<ProviderListNotifier, AsyncValue<List<InsuranceProvider>>>((ref) {
  return ProviderListNotifier(ref.watch(providerRepositoryProvider));
});
