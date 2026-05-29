import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/constants.dart';
import '../../core/utils/error_handler.dart';
import '../../core/widgets/error_display.dart';
import '../../providers/auth_providers.dart';
import '../../providers/policy_providers.dart';
import '../../providers/client_providers.dart';
import '../../providers/provider_providers.dart';
import '../../models/policy.dart';
import '../../models/client.dart';
import '../../models/provider.dart';
import '../../providers/broker_providers.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      const _DashboardHomeView(),
      const _ClientsDirectoryView(),
      const _SettingsView(),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: pages[_currentIndex],
      ),
      floatingActionButton: _currentIndex == 1
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/clients/new'),
              icon: const Icon(Icons.person_add),
              label: const Text('Add Client'),
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_outlined),
            activeIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_outline),
            activeIcon: Icon(Icons.people),
            label: 'Clients',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_outlined),
            activeIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

// --- VIEW A: DASHBOARD HOME (ALERTS FEED & METRICS) ---
class _DashboardHomeView extends ConsumerWidget {
  const _DashboardHomeView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alertsAsync = ref.watch(expiryAlertsProvider);
    final clientsAsync = ref.watch(clientListProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(expiryAlertsProvider);
        ref.invalidate(activePoliciesCountProvider);
        try {
          await Future.wait([
            ref.read(expiryAlertsProvider.future),
            ref.read(clientListProvider.notifier).fetchClients(),
            ref.read(activePoliciesCountProvider.future),
          ]);
        } catch (_) {}
      },
      color: AppColors.primary,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // App header with Sign out button
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppPadding.md, vertical: AppPadding.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Broker Ledger',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                      Text(
                        'Operational Overview',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.logout, color: AppColors.textSecondary),
                    tooltip: 'Sign Out',
                    onPressed: () => ref.read(authRepositoryProvider).signOut(),
                  ),
                ],
              ),
            ),
          ),

          // Financial & operational Metrics Card Grid
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppPadding.md),
              child: Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      title: 'Active Clients',
                      value: clientsAsync.when(
                        data: (list) => list.length.toString(),
                        loading: () => '...',
                        error: (_, __) => '0',
                      ),
                      icon: Icons.people_outline,
                      iconColor: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: AppPadding.sm),
                  Expanded(
                    child: _MetricCard(
                      title: 'Active Policies',
                      value: ref.watch(activePoliciesCountProvider).when(
                        data: (count) => count.toString(),
                        loading: () => '...',
                        error: (_, __) => '0',
                      ),
                      icon: Icons.shield_outlined,
                      iconColor: AppColors.statusActive,
                    ),
                  ),
                  const SizedBox(width: AppPadding.sm),
                  Expanded(
                    child: _MetricCard(
                      title: 'Upcoming',
                      value: alertsAsync.when(
                        data: (list) => list.length.toString(),
                        loading: () => '...',
                        error: (_, __) => '0',
                      ),
                      icon: Icons.history_outlined,
                      iconColor: AppColors.statusExpiring,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Section Title: Expiry Alerts Dashboard
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppPadding.md, vertical: AppPadding.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Critical Expiry Alerts',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  alertsAsync.when(
                    data: (list) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: list.isEmpty ? AppColors.border : AppColors.statusExpiring.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        '${list.length} Alerts',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: list.isEmpty ? AppColors.textSecondary : AppColors.statusExpiring,
                        ),
                      ),
                    ),
                    loading: () => const SizedBox(),
                    error: (_, __) => const SizedBox(),
                  ),
                ],
              ),
            ),
          ),

          // Dynamic Expiry Alerts List
          alertsAsync.when(
            data: (list) {
              if (list.isEmpty) {
                return const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(AppPadding.xl),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_outline, size: 48, color: AppColors.textMuted),
                          SizedBox(height: AppPadding.sm),
                          Text(
                            'No expiring policies in the next 30 days.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: AppPadding.md),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final policy = list[index];
                      return _AlertCard(policy: policy);
                    },
                    childCount: list.length,
                  ),
                ),
              );
            },
            loading: () => const SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            ),
            error: (err, _) => SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorDisplay(
                message: ErrorHandler.getErrorMessage(err),
                onRetry: () {
                  ref.invalidate(expiryAlertsProvider);
                  ref.invalidate(clientListProvider);
                  ref.invalidate(activePoliciesCountProvider);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// --- CARD UI HELPERS ---
class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color iconColor;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(AppPadding.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary, height: 1.1),
                  maxLines: 2,
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, color: iconColor, size: 16),
            ],
          ),
          const SizedBox(height: AppPadding.sm),
          Text(
            value,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
          ),
        ],
      ),
    );
  }
}

class _AlertCard extends ConsumerWidget {
  final Policy policy;

  const _AlertCard({required this.policy});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Determine days remaining to expiry
    final difference = policy.expiryDate.difference(DateTime.now()).inDays;
    final isOverdue = difference < 0;
    
    // Curated card borders based on remaining urgency
    final Color alertColor = isOverdue 
        ? AppColors.statusDiscontinued 
        : (difference <= 7 ? AppColors.statusDiscontinued : AppColors.statusExpiring);

    // Fetch the client's name from list cache, avoiding redundant DB queries
    final clientName = ref.watch(clientListProvider).when(
      data: (list) => list.firstWhere((c) => c.id == policy.clientId, orElse: () => Client(id: '', name: 'Client Record', phone: '', createdAt: DateTime.now(), updatedAt: DateTime.now())).name,
      loading: () => 'Loading...',
      error: (_, __) => 'Client Record',
    );

    // Fetch provider name
    final providerName = ref.watch(providerListProvider).when(
      data: (list) => list.firstWhere((p) => p.id == policy.providerId, orElse: () => InsuranceProvider(id: '', name: 'Insurance Provider', createdAt: DateTime.now())).name,
      loading: () => 'Loading...',
      error: (_, __) => 'Insurance Provider',
    );

    return InkWell(
      onTap: () => context.push('/policies/${policy.id}'),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            // Left color accent bar showing urgency
            Container(
              width: 5,
              height: 76,
              decoration: BoxDecoration(
                color: alertColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(AppRadius.sm),
                  bottomLeft: Radius.circular(AppRadius.sm),
                ),
              ),
            ),
            
            // Text values (Strictly Action focused, NO costs, NO PDFs)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppPadding.md),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          clientName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${policy.category} Policy • $providerName',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          isOverdue ? 'EXPIRED' : 'Expiring in',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: alertColor,
                          ),
                        ),
                        Text(
                          isOverdue ? '${difference.abs()} days ago' : '$difference days',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: alertColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- VIEW B: CLIENTS DIRECTORY VIEW ---
class _ClientsDirectoryView extends ConsumerWidget {
  const _ClientsDirectoryView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clientsState = ref.watch(filteredClientsProvider);
    final rawClientsState = ref.watch(clientListProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Clients Directory'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add Client',
            onPressed: () => context.push('/clients/new'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          try {
            await ref.read(clientListProvider.notifier).fetchClients();
          } catch (_) {}
        },
        color: AppColors.primary,
        child: rawClientsState.when(
          data: (rawList) {
            if (rawList.isEmpty) {
              // Render premium onboarding welcome layout inside clients tab (Google Contacts empty style)
              return LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppPadding.xl),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(AppPadding.lg),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withOpacity(0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.people_outline, size: 64, color: AppColors.primary),
                            ),
                            const SizedBox(height: AppPadding.lg),
                            const Text(
                              'No Clients Added Yet',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(height: AppPadding.xs),
                            const Text(
                              'All of your client contacts will be recorded here. Start now by creating your first client profile!',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                            ),
                            const SizedBox(height: AppPadding.xl),
                            ElevatedButton.icon(
                              onPressed: () => context.push('/clients/new'),
                              icon: const Icon(Icons.person_add),
                              label: const Text('Add First Client'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            // Otherwise render search box and list
            return Column(
              children: [
                // Elegant real-time search box
                Padding(
                  padding: const EdgeInsets.all(AppPadding.md),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search client name or nickname...',
                      prefixIcon: Icon(Icons.search, color: AppColors.textSecondary),
                    ),
                    onChanged: (val) {
                      ref.read(clientSearchQueryProvider.notifier).state = val;
                    },
                  ),
                ),
                
                Expanded(
                  child: clientsState.when(
                    data: (list) {
                      if (list.isEmpty) {
                        return LayoutBuilder(
                          builder: (context, constraints) => SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: constraints.maxHeight),
                              child: const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(AppPadding.lg),
                                  child: Text('No clients found matching query', style: TextStyle(color: AppColors.textSecondary)),
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      return ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: AppPadding.md),
                        itemCount: list.length,
                        itemBuilder: (context, index) {
                          final client = list[index];
                          return _ClientCard(client: client);
                        },
                      );
                    },
                    loading: () => const Center(child: CircularProgressIndicator(color: AppColors.primary)),
                    error: (err, _) => ErrorDisplay(
                      message: ErrorHandler.getErrorMessage(err),
                      onRetry: () => ref.invalidate(clientListProvider),
                    ),
                  ),
                ),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator(color: AppColors.primary)),
          error: (err, _) => ErrorDisplay(
            message: ErrorHandler.getErrorMessage(err),
            onRetry: () => ref.invalidate(clientListProvider),
          ),
        ),
      ),
    );
  }
}

// --- CARD WIDGET FOR SEARCH DIRECTORY ---
class _ClientCard extends ConsumerWidget {
  final Client client;
  const _ClientCard({required this.client});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policiesAsync = ref.watch(clientPoliciesProvider(client.id));

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        title: Text(client.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(client.phone, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            policiesAsync.when(
              data: (list) {
                final activeCount = list.where((p) => p.status == 'ACTIVE' || p.status == 'EXPIRING').length;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: activeCount > 0 ? AppColors.primary.withOpacity(0.1) : AppColors.border,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(
                    '$activeCount ${activeCount == 1 ? "Policy" : "Policies"}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: activeCount > 0 ? AppColors.primary : AppColors.textSecondary,
                    ),
                  ),
                );
              },
              loading: () => const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.5, color: AppColors.primary),
              ),
              error: (_, __) => const SizedBox(),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
        onTap: () => context.push('/clients/${client.id}'),
      ),
    );
  }
}

// --- VIEW C: SETTINGS VIEW (MANAGE PROVIDERS & BROKERS) ---
class _SettingsView extends ConsumerStatefulWidget {
  const _SettingsView();

  @override
  ConsumerState<_SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<_SettingsView> {
  final _controller = TextEditingController();
  bool _isBrokersTab = false; // Toggle state

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _addItem() async {
    final name = _controller.text.trim();
    if (name.isEmpty) return;

    try {
      if (_isBrokersTab) {
        await ref.read(brokerListProvider.notifier).createBroker(name);
      } else {
        await ref.read(providerListProvider.notifier).createProvider(name);
      }
      _controller.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Successfully added: $name')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: ${ErrorHandler.getErrorMessage(e)}'), backgroundColor: AppColors.statusDiscontinued),
        );
      }
    }
  }

  void _renameItem(String id, String currentName) async {
    final renameCtrl = TextEditingController(text: currentName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.border),
        ),
        title: Text(
          _isBrokersTab ? 'Rename Broker' : 'Rename Insurance Company',
          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: renameCtrl,
          decoration: const InputDecoration(hintText: 'Enter new name'),
          autofocus: true,
          style: const TextStyle(color: AppColors.textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: AppPadding.md),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final newName = renameCtrl.text.trim();
      if (newName.isEmpty) return;
      try {
        if (_isBrokersTab) {
          await ref.read(brokerListProvider.notifier).updateBroker(id, newName);
        } else {
          await ref.read(providerListProvider.notifier).updateProvider(id, newName);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Successfully renamed!')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed: ${ErrorHandler.getErrorMessage(e)}'), backgroundColor: AppColors.statusDiscontinued),
          );
        }
      }
    }
  }

  void _deleteItem(String id, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.border),
        ),
        title: Text(
          _isBrokersTab ? 'Delete Broker?' : 'Delete Company?',
          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Are you sure you want to delete "$name"? This might affect existing policies linked to it.',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.statusDiscontinued,
              padding: const EdgeInsets.symmetric(horizontal: AppPadding.md),
            ),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        if (_isBrokersTab) {
          await ref.read(brokerListProvider.notifier).deleteBroker(id);
        } else {
          await ref.read(providerListProvider.notifier).deleteProvider(id);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Successfully deleted: $name')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete: ${ErrorHandler.getErrorMessage(e)}'), backgroundColor: AppColors.statusDiscontinued),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final providersAsync = ref.watch(providerListProvider);
    final brokersAsync = ref.watch(brokerListProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Settings & Configuration'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(AppPadding.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Segmented slide tabs
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _isBrokersTab = false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: !_isBrokersTab ? AppColors.primary.withOpacity(0.15) : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(color: !_isBrokersTab ? AppColors.primary : AppColors.border),
                      ),
                      child: Center(
                        child: Text(
                          'Insurance Companies',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: !_isBrokersTab ? AppColors.primary : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppPadding.sm),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _isBrokersTab = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _isBrokersTab ? AppColors.primary.withOpacity(0.15) : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(color: _isBrokersTab ? AppColors.primary : AppColors.border),
                      ),
                      child: Center(
                        child: Text(
                          'Brokers / Agents',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: _isBrokersTab ? AppColors.primary : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppPadding.lg),

            Text(
              _isBrokersTab ? 'Manage Dynamic Brokers' : 'Manage Dynamic Providers',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
            const SizedBox(height: AppPadding.sm),
            Text(
              _isBrokersTab
                  ? 'Add, rename, or delete brokers. They will immediately become available in your policy record forms.'
                  : 'Add, rename, or delete insurance companies. They will immediately update in your policy forms.',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppPadding.md),

            // Form Input field
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: InputDecoration(
                      hintText: _isBrokersTab ? 'Enter broker name (e.g. Rahul Sharma)' : 'Enter provider name (e.g. Star Health)',
                    ),
                  ),
                ),
                const SizedBox(width: AppPadding.sm),
                IconButton(
                  icon: const Icon(Icons.add_circle, color: AppColors.primary, size: 36),
                  onPressed: _addItem,
                ),
              ],
            ),
            const SizedBox(height: AppPadding.lg),

            Expanded(
              child: _isBrokersTab
                  ? brokersAsync.when(
                      data: (list) => ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (context, index) {
                          final broker = list[index];
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(horizontal: AppPadding.md, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    broker.name,
                                    style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                                  ),
                                ),
                                Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, color: AppColors.primary, size: 20),
                                      onPressed: () => _renameItem(broker.id, broker.name),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: AppColors.statusDiscontinued, size: 20),
                                      onPressed: () => _deleteItem(broker.id, broker.name),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (e, _) => Text('Error loading brokers: $e'),
                    )
                  : providersAsync.when(
                      data: (list) => ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (context, index) {
                          final provider = list[index];
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(horizontal: AppPadding.md, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    provider.name,
                                    style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                                  ),
                                ),
                                Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, color: AppColors.primary, size: 20),
                                      onPressed: () => _renameItem(provider.id, provider.name),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: AppColors.statusDiscontinued, size: 20),
                                      onPressed: () => _deleteItem(provider.id, provider.name),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (e, _) => Text('Error loading companies: $e'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
