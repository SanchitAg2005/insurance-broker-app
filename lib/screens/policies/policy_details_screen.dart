import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';

import '../../core/constants/constants.dart';
import '../../core/utils/error_handler.dart';
import '../../core/widgets/error_display.dart';
import '../../models/policy.dart';
import '../../models/client.dart';
import '../../models/provider.dart';
import '../../providers/client_providers.dart';
import '../../providers/policy_providers.dart';
import '../../providers/provider_providers.dart';
import '../../providers/broker_providers.dart';
import '../../models/broker.dart';

class PolicyDetailsScreen extends ConsumerStatefulWidget {
  final String policyId;

  const PolicyDetailsScreen({super.key, required this.policyId});

  @override
  ConsumerState<PolicyDetailsScreen> createState() => _PolicyDetailsScreenState();
}

class _PolicyDetailsScreenState extends ConsumerState<PolicyDetailsScreen> {
  bool _isProcessing = false;
  bool _isUploadingPdf = false;
  Policy? _parentPolicy;

  @override
  void initState() {
    super.initState();
    _loadParentPolicy();
  }

  void _loadParentPolicy() {
    ref.read(policyRepositoryProvider).getPolicyById(widget.policyId).then((policy) {
      if (policy.parentPolicyId != null) {
        ref.read(policyRepositoryProvider).getPolicyById(policy.parentPolicyId!).then((parent) {
          if (mounted) setState(() => _parentPolicy = parent);
        });
      }
    });
  }

  Future<void> _attachPdfDirectly(Policy policy) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result == null || result.files.single.path == null) return;

    setState(() => _isUploadingPdf = true);
    final outerContext = context;

    try {
      final localPath = result.files.single.path!;
      
      await ref.read(policyCrudProvider.notifier).updatePolicy(
        policy.copyWith(pdfPath: null),
        localPath,
      );

      if (outerContext.mounted) {
        ScaffoldMessenger.of(outerContext).showSnackBar(
          const SnackBar(content: Text('Successfully uploaded policy PDF!')),
        );
      }
    } catch (e) {
      if (outerContext.mounted) {
        ScaffoldMessenger.of(outerContext).showSnackBar(
          SnackBar(content: Text('Upload failed: ${ErrorHandler.getErrorMessage(e)}'), backgroundColor: AppColors.statusDiscontinued),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingPdf = false);
      }
    }
  }

  Future<void> _viewPdf(String storagePath) async {
    try {
      final signedUrl = await ref.read(policyRepositoryProvider).getPolicySignedUrl(storagePath);
      final uri = Uri.parse(signedUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cannot view PDF: $e')));
      }
    }
  }

  Future<void> _sharePdf(String storagePath, String filename) async {
    setState(() => _isProcessing = true);
    try {
      final signedUrl = await ref.read(policyRepositoryProvider).getPolicySignedUrl(storagePath);
      
      // Download binary to secure temp folder and call Android sharesheet
      final tempDir = await getTemporaryDirectory();
      final localPath = '${tempDir.path}/$filename';
      final file = File(localPath);
      
      final response = await http.get(Uri.parse(signedUrl));
      await file.writeAsBytes(response.bodyBytes);
      
      await Share.shareXFiles([XFile(localPath)], text: 'Policy Document PDF: $filename');
      // Hardening: Immediate local storage release
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Share failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _discontinuePolicy(String clientId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discontinue Policy?'),
        content: const Text('Mark this policy as DISCONTINUED? It will be archived and removed from upcoming Expiry alerts.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.statusDiscontinued),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isProcessing = true);
      try {
        await ref.read(policyCrudProvider.notifier).discontinuePolicy(widget.policyId, clientId);
        _loadParentPolicy();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Action failed: $e')));
        }
      } finally {
        if (mounted) setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _deletePolicy(String clientId, String? pdfPath) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Policy?'),
        content: const Text('This will delete this policy record and its associated PDF permanently. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.statusDiscontinued),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isProcessing = true);
      try {
        await ref.read(policyCrudProvider.notifier).deletePolicy(widget.policyId, clientId, pdfPath);
        if (mounted) {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/clients/$clientId');
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
        }
      } finally {
        if (mounted) setState(() => _isProcessing = false);
      }
    }
  }

  // --- RENEWAL QUICK PROCESSOR DIALOG ---
  void _triggerRenewalSheet(Policy policy) {
    final outerContext = context;
    final newCostCtrl = TextEditingController(text: policy.brokerCost.toString());
    final newPremiumCtrl = TextEditingController(text: policy.sellingPremium.toString());
    DateTime newExpiryDate = policy.expiryDate.add(const Duration(days: 365));
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            top: AppPadding.md,
            left: AppPadding.md,
            right: AppPadding.md,
            bottom: MediaQuery.of(context).viewInsets.bottom + AppPadding.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Renew Policy - New Term Setup',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: AppPadding.sm),
              Text(
                'Creates active policy linked to previous metadata. Premium compared side-by-side.',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const Divider(color: AppColors.border, height: AppPadding.lg),

              // Expiry selector
              ListTile(
                title: const Text('New Expiration Date', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                subtitle: Text(
                  '${newExpiryDate.day.toString().padLeft(2, '0')}-${newExpiryDate.month.toString().padLeft(2, '0')}-${newExpiryDate.year}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                ),
                trailing: const Icon(Icons.calendar_today, color: AppColors.primary),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: newExpiryDate,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (picked != null) {
                    setModalState(() => newExpiryDate = picked);
                  }
                },
              ),
              const SizedBox(height: AppPadding.md),

              // Dynamic costing inputs
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: newCostCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'New MRP'),
                    ),
                  ),
                  const SizedBox(width: AppPadding.md),
                  Expanded(
                    child: TextFormField(
                      controller: newPremiumCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'New Client Premium'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppPadding.lg),

              ElevatedButton(
                onPressed: _isProcessing ? null : () async {
                  final cost = double.tryParse(newCostCtrl.text) ?? policy.brokerCost;
                  final premium = double.tryParse(newPremiumCtrl.text) ?? policy.sellingPremium;
                  
                  final newPolicyDraft = policy.copyWith(
                    id: '',
                    brokerCost: cost,
                    sellingPremium: premium,
                    profit: premium - cost,
                    expiryDate: newExpiryDate,
                    pdfPath: null, // Forces uploading a new PDF for this year later
                  );

                  setModalState(() => _isProcessing = true);
                  setState(() => _isProcessing = true);
                  
                  try {
                    await ref.read(policyCrudProvider.notifier).renewPolicy(
                      oldPolicyId: policy.id,
                      newPolicy: newPolicyDraft,
                    );
                    _loadParentPolicy();
                    if (outerContext.mounted) {
                      Navigator.pop(outerContext);
                      ScaffoldMessenger.of(outerContext).showSnackBar(const SnackBar(content: Text('Policy successfully renewed!')));
                    }
                  } catch (e) {
                    if (outerContext.mounted) {
                      Navigator.pop(outerContext);
                      ScaffoldMessenger.of(outerContext).showSnackBar(
                        SnackBar(content: Text('Renewal failed: ${ErrorHandler.getErrorMessage(e)}'), backgroundColor: AppColors.statusDiscontinued),
                      );
                    }
                  } finally {
                    if (mounted) {
                      setState(() => _isProcessing = false);
                    }
                  }
                },
                child: _isProcessing
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)),
                      )
                    : const Text('Issue Renewed Policy'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final policyAsync = ref.watch(policyDetailProvider(widget.policyId));
    final clientsState = ref.watch(clientListProvider);
    final providersState = ref.watch(providerListProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Policy Ledger Details'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          policyAsync.when(
            data: (p) => IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/policies/${widget.policyId}/edit'),
            ),
            loading: () => const SizedBox(),
            error: (_, __) => const SizedBox(),
          ),
        ],
      ),
      body: policyAsync.when(
        data: (policy) {
          // Resolve client name
          final client = clientsState.when(
            data: (list) => list.firstWhere((c) => c.id == policy.clientId, orElse: () => Client(id: '', name: 'Unknown Client', phone: '', createdAt: DateTime.now(), updatedAt: DateTime.now())),
            loading: () => Client(id: '', name: 'Unknown Client', phone: '', createdAt: DateTime.now(), updatedAt: DateTime.now()),
            error: (_, __) => Client(id: '', name: 'Unknown Client', phone: '', createdAt: DateTime.now(), updatedAt: DateTime.now()),
          );

          // Resolve provider name
          final providerName = providersState.when(
            data: (list) => list.firstWhere((p) => p.id == policy.providerId, orElse: () => InsuranceProvider(id: '', name: 'Insurance Provider', createdAt: DateTime.now())).name,
            loading: () => 'Loading...',
            error: (_, __) => 'Insurance Provider',
          );

          // Resolve broker name
          final brokerName = ref.watch(brokerListProvider).when(
            data: (list) => list.firstWhere((b) => b.id == policy.brokerId, orElse: () => Broker(id: '', name: 'N/A', createdAt: DateTime.now())).name,
            loading: () => 'Loading...',
            error: (_, __) => 'N/A',
          );

          // Urgency badges
          final Color badgeColor = policy.status == 'ACTIVE'
              ? AppColors.statusActive
              : (policy.status == 'EXPIRING' 
                  ? AppColors.statusExpiring 
                  : (policy.status == 'RENEWED' ? AppColors.statusRenewed : AppColors.textMuted));

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(policyDetailProvider(widget.policyId));
              try {
                await Future.wait([
                  ref.read(policyDetailProvider(widget.policyId).future),
                  ref.read(clientListProvider.notifier).fetchClients(),
                ]);
              } catch (_) {}
            },
            color: AppColors.primary,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppPadding.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isProcessing)
                    const Padding(
                      padding: EdgeInsets.only(bottom: AppPadding.md),
                      child: LinearProgressIndicator(color: AppColors.primary),
                    ),
  
                  // 1. Client Card Info
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.border),
                    ),
                    padding: const EdgeInsets.all(AppPadding.md),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: AppColors.primary.withOpacity(0.1),
                          child: const Icon(Icons.person, color: AppColors.primary),
                        ),
                        const SizedBox(width: AppPadding.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('POLICY HOLDER', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                              Text(
                                client.name.isEmpty ? 'Loading Name...' : client.name,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right, color: AppColors.textMuted),
                          onPressed: () {
                            if (client.id.isNotEmpty) {
                              context.go('/clients/${client.id}');
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppPadding.md),
  
                  // 2. Main Policy Ledger Card
                  Container(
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
                            Text(
                              '${policy.category} Policy',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: badgeColor.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                              ),
                              child: Text(
                                policy.status,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeColor),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppPadding.md),
                        
                        _InfoRow(label: 'INSURANCE COMPANY', value: providerName),
                        _InfoRow(label: 'BROKER / AGENT', value: brokerName),
                        _InfoRow(label: 'POLICY NUMBER', value: policy.policyNumber),
                        _InfoRow(label: 'EXPIRATION DATE', value: '${policy.expiryDate.day.toString().padLeft(2, '0')}-${policy.expiryDate.month.toString().padLeft(2, '0')}-${policy.expiryDate.year}'),
                        
                        // Render Dynamic Category-Specific fields (Postgres JSONB)
                        if (policy.category == 'VEHICLE')
                          _InfoRow(label: 'VEHICLE NUMBER', value: policy.additionalFields['vehicle_number']?.toString() ?? 'N/A')
                        else if (policy.category == 'HEALTH')
                          _InfoRow(label: 'MEMBER COUNT', value: policy.additionalFields['member_count']?.toString() ?? 'N/A')
                        else if (policy.category == 'OFFICE')
                          _InfoRow(label: 'OFFICE NAME', value: policy.additionalFields['office_name']?.toString() ?? 'N/A'),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppPadding.md),
  
                  // 3. side-by-side Renewal History Pricing Card (If parent policy exists)
                  if (_parentPolicy != null) ...[
                    Container(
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
                            children: const [
                              Icon(Icons.history, color: AppColors.statusRenewed, size: 20),
                              SizedBox(width: AppPadding.sm),
                              Text(
                                'Premium Pricing Comparison (History)',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                              ),
                            ],
                          ),
                          const Divider(color: AppColors.border, height: AppPadding.md),
                          
                          Table(
                            border: TableBorder.all(color: AppColors.border, width: 0.5),
                            children: [
                              TableRow(
                                decoration: const BoxDecoration(color: AppColors.background),
                                children: const [
                                  Padding(padding: EdgeInsets.all(6), child: Text('Financial Metric', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                                  Padding(padding: EdgeInsets.all(6), child: Text('Last Year', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                                  Padding(padding: EdgeInsets.all(6), child: Text('Current Year', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                                ],
                              ),
                              TableRow(
                                children: [
                                  const Padding(padding: EdgeInsets.all(6), child: Text('MRP', style: TextStyle(fontSize: 12))),
                                  Padding(padding: const EdgeInsets.all(6), child: Text('₹${_parentPolicy!.brokerCost}', style: const TextStyle(fontSize: 12))),
                                  Padding(padding: const EdgeInsets.all(6), child: Text('₹${policy.brokerCost}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                                ],
                              ),
                              TableRow(
                                children: [
                                  const Padding(padding: EdgeInsets.all(6), child: Text('Client Premium', style: TextStyle(fontSize: 12))),
                                  Padding(padding: const EdgeInsets.all(6), child: Text('₹${_parentPolicy!.sellingPremium}', style: const TextStyle(fontSize: 12))),
                                  Padding(padding: const EdgeInsets.all(6), child: Text('₹${policy.sellingPremium}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary))),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppPadding.md),
                  ],
  
                  // 4. Financial Cost Earnings Card
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.border),
                    ),
                    padding: const EdgeInsets.all(AppPadding.md),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('MRP', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                            const SizedBox(height: 2),
                            Text('₹${policy.brokerCost}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('CLIENT PREMIUM (SELL)', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                            const SizedBox(height: 2),
                            Text('₹${policy.sellingPremium}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppPadding.md),
  
                  // 5. Document Folder Panel
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.border),
                    ),
                    padding: const EdgeInsets.all(AppPadding.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: const [
                            Icon(Icons.picture_as_pdf, color: AppColors.statusDiscontinued),
                            SizedBox(width: AppPadding.sm),
                            Text('Policy PDF Attachment', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                          ],
                        ),
                        const Divider(color: AppColors.border, height: AppPadding.lg),
                        
                        if (policy.pdfPath == null) ...[
                          const Text(
                            'No digital PDF stored in cloud vault.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                          const SizedBox(height: AppPadding.sm),
                          _isUploadingPdf
                              ? const Center(
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                                  ),
                                )
                              : OutlinedButton.icon(
                                  icon: const Icon(Icons.upload_file, size: 16),
                                  label: const Text('Attach Policy PDF', style: TextStyle(fontSize: 12)),
                                  onPressed: () => _attachPdfDirectly(policy),
                                ),
                        ] else ...[
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon: const Icon(Icons.visibility_outlined, size: 16),
                                  label: const Text('View PDF', style: TextStyle(fontSize: 12)),
                                  onPressed: () => _viewPdf(policy.pdfPath!),
                                ),
                              ),
                              const SizedBox(width: AppPadding.sm),
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon: const Icon(Icons.share_outlined, size: 16),
                                  label: const Text('Share PDF', style: TextStyle(fontSize: 12)),
                                  onPressed: () => _sharePdf(policy.pdfPath!, 'policy_${policy.policyNumber}.pdf'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppPadding.xl),
  
                  // 6. Action Triggers
                  if (policy.status == 'ACTIVE' || policy.status == 'EXPIRING') ...[
                    ElevatedButton.icon(
                      icon: const Icon(Icons.autorenew),
                      label: const Text('Renew Policy (Issue New Term)'),
                      onPressed: () => _triggerRenewalSheet(policy),
                    ),
                    const SizedBox(height: AppPadding.md),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.cancel_outlined, color: AppColors.statusDiscontinued),
                      label: const Text('Mark Client Discontinued', style: TextStyle(color: AppColors.statusDiscontinued)),
                      onPressed: () => _discontinuePolicy(policy.clientId),
                    ),
                    const SizedBox(height: AppPadding.md),
                  ],
                  
                  OutlinedButton.icon(
                    icon: const Icon(Icons.delete_forever, color: AppColors.statusDiscontinued),
                    label: const Text('Remove Policy Record', style: TextStyle(color: AppColors.statusDiscontinued)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.statusDiscontinued, width: 0.5),
                    ),
                    onPressed: () => _deletePolicy(policy.clientId, policy.pdfPath),
                  ),
                ],
              ),
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator(color: AppColors.primary)),
        error: (e, _) => ErrorDisplay(
          message: ErrorHandler.getErrorMessage(e),
          onRetry: () => ref.invalidate(policyDetailProvider(widget.policyId)),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        ],
      ),
    );
  }
}


