import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/policy.dart';
import '../repositories/policy_repository.dart';
import '../core/supabase/supabase_config.dart';

final policyRepositoryProvider = Provider<PolicyRepository>((ref) {
  return SupabasePolicyRepository(SupabaseConfig.client);
});

final clientPoliciesProvider = FutureProvider.family<List<Policy>, String>((ref, clientId) {
  return ref.watch(policyRepositoryProvider).getClientPolicies(clientId);
});

final policyDetailProvider = FutureProvider.family<Policy, String>((ref, policyId) {
  return ref.watch(policyRepositoryProvider).getPolicyById(policyId);
});

final expiryAlertsProvider = FutureProvider<List<Policy>>((ref) {
  return ref.watch(policyRepositoryProvider).getExpiryAlerts();
});

final activePoliciesCountProvider = FutureProvider<int>((ref) {
  return ref.watch(policyRepositoryProvider).getActivePoliciesCount();
});

class PolicyCrudNotifier extends StateNotifier<AsyncValue<void>> {
  final PolicyRepository _repository;
  final Ref _ref;

  PolicyCrudNotifier(this._repository, this._ref) : super(const AsyncValue.data(null));

  Future<void> createPolicy(Policy policy, String? localPdfPath) async {
    state = const AsyncValue.loading();
    try {
      await _repository.createPolicy(policy, localPdfPath);
      _invalidateCaches(policy.clientId);
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> updatePolicy(Policy policy, String? newPdfPath) async {
    state = const AsyncValue.loading();
    try {
      await _repository.updatePolicy(policy, newPdfPath);
      _invalidateCaches(policy.clientId);
      // Invalidate detail cache for this specific policy
      _ref.invalidate(policyDetailProvider(policy.id));
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> deletePolicy(String policyId, String clientId, String? pdfPath) async {
    state = const AsyncValue.loading();
    try {
      await _repository.deletePolicy(policyId, pdfPath);
      _invalidateCaches(clientId);
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> renewPolicy({
    required String oldPolicyId,
    required Policy newPolicy,
    String? localPdfPath,
  }) async {
    state = const AsyncValue.loading();
    try {
      await _repository.renewPolicy(
        oldPolicyId: oldPolicyId,
        newPolicy: newPolicy,
        localPdfPath: localPdfPath,
      );
      _invalidateCaches(newPolicy.clientId);
      _ref.invalidate(policyDetailProvider(oldPolicyId));
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> discontinuePolicy(String policyId, String clientId) async {
    state = const AsyncValue.loading();
    try {
      await _repository.discontinuePolicy(policyId);
      _invalidateCaches(clientId);
      _ref.invalidate(policyDetailProvider(policyId));
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  void _invalidateCaches(String clientId) {
    _ref.invalidate(clientPoliciesProvider(clientId));
    _ref.invalidate(expiryAlertsProvider);
    _ref.invalidate(activePoliciesCountProvider);
  }
}

final policyCrudProvider = StateNotifierProvider<PolicyCrudNotifier, AsyncValue<void>>((ref) {
  return PolicyCrudNotifier(ref.watch(policyRepositoryProvider), ref);
});
