import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/client.dart';
import '../models/kyc_document.dart';
import '../repositories/client_repository.dart';
import '../core/supabase/supabase_config.dart';

final clientRepositoryProvider = Provider<ClientRepository>((ref) {
  return SupabaseClientRepository(SupabaseConfig.client);
});

class ClientListNotifier extends StateNotifier<AsyncValue<List<Client>>> {
  final ClientRepository _repository;

  ClientListNotifier(this._repository) : super(const AsyncValue.loading()) {
    fetchClients();
  }

  Future<void> fetchClients() async {
    state = const AsyncValue.loading();
    try {
      final clients = await _repository.getClients();
      state = AsyncValue.data(clients);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> createClient(Client client) async {
    try {
      final newClient = await _repository.createClient(client);
      state.whenData((list) {
        state = AsyncValue.data([...list, newClient]..sort((a, b) => a.name.compareTo(b.name)));
      });
    } catch (e) {
      // Allow screen level handlers to capture exceptions
      rethrow;
    }
  }

  Future<void> updateClient(Client client) async {
    try {
      final updated = await _repository.updateClient(client);
      state.whenData((list) {
        state = AsyncValue.data(
          list.map((c) => c.id == client.id ? updated : c).toList()..sort((a, b) => a.name.compareTo(b.name)),
        );
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteClient(String id) async {
    try {
      await _repository.deleteClient(id);
      state.whenData((list) {
        state = AsyncValue.data(list.where((c) => c.id != id).toList());
      });
    } catch (e) {
      rethrow;
    }
  }
}

final clientListProvider = StateNotifierProvider<ClientListNotifier, AsyncValue<List<Client>>>((ref) {
  return ClientListNotifier(ref.watch(clientRepositoryProvider));
});

final clientSearchQueryProvider = StateProvider<String>((ref) => '');

final filteredClientsProvider = Provider<AsyncValue<List<Client>>>((ref) {
  final clientsState = ref.watch(clientListProvider);
  final searchQuery = ref.watch(clientSearchQueryProvider).toLowerCase();

  return clientsState.whenData((list) {
    if (searchQuery.isEmpty) return list;
    return list.where((client) {
      return client.name.toLowerCase().contains(searchQuery) ||
             (client.nickname?.toLowerCase().contains(searchQuery) ?? false);
    }).toList();
  });
});

final clientKycProvider = FutureProvider.family<List<KycDocument>, String>((ref, clientId) {
  return ref.watch(clientRepositoryProvider).getKycDocuments(clientId);
});
