import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/constants/constants.dart';
import '../../core/utils/error_handler.dart';
import '../../models/policy.dart';
import '../../providers/provider_providers.dart';
import '../../providers/policy_providers.dart';
import '../../providers/broker_providers.dart';

class PolicyFormScreen extends ConsumerStatefulWidget {
  final String? clientId; // Used when creating a new policy
  final String? policyId; // Used when editing an existing policy

  const PolicyFormScreen({super.key, this.clientId, this.policyId});

  @override
  ConsumerState<PolicyFormScreen> createState() => _PolicyFormScreenState();
}

class _PolicyFormScreenState extends ConsumerState<PolicyFormScreen> {
  final _formKey = GlobalKey<FormState>();
  
  // Basic policy info controllers
  final _policyNumberCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _premiumCtrl = TextEditingController();
  
  // Dynamic fields controllers
  final _vehicleCtrl = TextEditingController();
  final _membersCtrl = TextEditingController();
  final _officeCtrl = TextEditingController();
  
  String? _selectedProviderId;
  String? _selectedBrokerId;
  String _selectedCategory = 'VEHICLE'; // DEFAULT
  DateTime? _selectedExpiryDate;
  String? _selectedPdfPath;
  String? _selectedPdfName;
  
  bool _isLoading = false;
  String? _errorMessage;
  Policy? _existingPolicy;

  @override
  void initState() {
    super.initState();
    if (widget.policyId != null) {
      _loadExistingPolicy();
    }
  }

  void _loadExistingPolicy() {
    ref.read(policyRepositoryProvider).getPolicyById(widget.policyId!).then((policy) {
      if (mounted) {
        setState(() {
          _existingPolicy = policy;
          _policyNumberCtrl.text = policy.policyNumber;
          _costCtrl.text = policy.brokerCost.toString();
          _premiumCtrl.text = policy.sellingPremium.toString();
          _selectedProviderId = policy.providerId;
          _selectedBrokerId = policy.brokerId;
          _selectedCategory = policy.category;
          _selectedExpiryDate = policy.expiryDate;
          _selectedPdfName = policy.pdfPath != null ? 'Existing PDF Attachment' : null;
          
          // Seed dynamic controllers based on stored values in JSONB map
          if (policy.category == 'VEHICLE') {
            _vehicleCtrl.text = policy.additionalFields['vehicle_number']?.toString() ?? '';
          } else if (policy.category == 'HEALTH') {
            _membersCtrl.text = policy.additionalFields['member_count']?.toString() ?? '';
          } else if (policy.category == 'OFFICE') {
            _officeCtrl.text = policy.additionalFields['office_name']?.toString() ?? '';
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _policyNumberCtrl.dispose();
    _costCtrl.dispose();
    _premiumCtrl.dispose();
    _vehicleCtrl.dispose();
    _membersCtrl.dispose();
    _officeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPdfFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result != null && result.files.single.path != null) {
      setState(() {
        _selectedPdfPath = result.files.single.path;
        _selectedPdfName = result.files.single.name;
      });
    }
  }

  Future<void> _selectExpiryDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedExpiryDate ?? DateTime.now().add(const Duration(days: 365)),
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked != null) {
      setState(() => _selectedExpiryDate = picked);
    }
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedBrokerId == null) {
      setState(() => _errorMessage = 'Please select a broker.');
      return;
    }
    if (_selectedProviderId == null) {
      setState(() => _errorMessage = 'Please select an insurance company provider.');
      return;
    }
    if (_selectedExpiryDate == null) {
      setState(() => _errorMessage = 'Please select a policy expiration date.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final double cost = double.parse(_costCtrl.text);
      final double premium = double.parse(_premiumCtrl.text);
      
      // Pack dynamic fields into additionalFields Map based on selected category (Postgres JSONB)
      final Map<String, dynamic> dynamicFields = {};
      if (_selectedCategory == 'VEHICLE') {
        dynamicFields['vehicle_number'] = _vehicleCtrl.text.trim();
      } else if (_selectedCategory == 'HEALTH') {
        dynamicFields['member_count'] = int.tryParse(_membersCtrl.text) ?? 1;
      } else if (_selectedCategory == 'OFFICE') {
        dynamicFields['office_name'] = _officeCtrl.text.trim();
      }

      final policy = Policy(
        id: _existingPolicy?.id ?? '',
        clientId: widget.clientId ?? _existingPolicy!.clientId,
        providerId: _selectedProviderId!,
        brokerId: _selectedBrokerId,
        category: _selectedCategory,
        policyNumber: _policyNumberCtrl.text.trim(),
        pdfPath: _existingPolicy?.pdfPath,
        expiryDate: _selectedExpiryDate!,
        brokerCost: cost,
        sellingPremium: premium,
        profit: premium - cost,
        status: _existingPolicy?.status ?? 'ACTIVE',
        additionalFields: dynamicFields,
        parentPolicyId: _existingPolicy?.parentPolicyId,
        createdAt: _existingPolicy?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );

      if (_existingPolicy == null) {
        await ref.read(policyCrudProvider.notifier).createPolicy(policy, _selectedPdfPath);
      } else {
        await ref.read(policyCrudProvider.notifier).updatePolicy(policy, _selectedPdfPath);
      }

      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/');
        }
      }
    } catch (e) {
      setState(() {
        _errorMessage = ErrorHandler.getErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final providersAsync = ref.watch(providerListProvider);
    final brokersAsync = ref.watch(brokerListProvider);
    final isEdit = widget.policyId != null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(isEdit ? 'Update Policy Record' : 'Record New Policy'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: providersAsync.when(
        data: (providersList) {
          if (providersList.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppPadding.lg),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.warning_amber_outlined, size: 48, color: AppColors.statusExpiring),
                    const SizedBox(height: AppPadding.md),
                    const Text(
                      'No insurance companies registered. Please configure providers in Settings first.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppPadding.lg),
                    ElevatedButton(
                      onPressed: () => context.go('/'),
                      child: const Text('Back to Settings'),
                    ),
                  ],
                ),
              ),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppPadding.md),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 0. Broker Dropdown
                  brokersAsync.when(
                    data: (brokersList) => DropdownButtonFormField<String>(
                      value: _selectedBrokerId,
                      decoration: const InputDecoration(
                        labelText: 'Broker / Agent',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      items: brokersList.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))).toList(),
                      onChanged: (val) => setState(() => _selectedBrokerId = val),
                    ),
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Text('Error loading brokers: $e'),
                  ),
                  const SizedBox(height: AppPadding.md),

                  // 1. Insurance Provider Dropdown
                  DropdownButtonFormField<String>(
                    value: _selectedProviderId,
                    decoration: const InputDecoration(
                      labelText: 'Insurance Provider / Company',
                      prefixIcon: Icon(Icons.business_outlined),
                    ),
                    items: providersList.map((p) => DropdownMenuItem(value: p.id, child: Text(p.name))).toList(),
                    onChanged: (val) => setState(() => _selectedProviderId = val),
                  ),
                  const SizedBox(height: AppPadding.md),

                  // 2. Policy Category Dropdown
                  DropdownButtonFormField<String>(
                    value: _selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Policy Category / Type',
                      prefixIcon: Icon(Icons.category_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'VEHICLE', child: Text('Vehicle Insurance')),
                      DropdownMenuItem(value: 'HEALTH', child: Text('Health Insurance')),
                      DropdownMenuItem(value: 'OFFICE', child: Text('Office Insurance')),
                      DropdownMenuItem(value: 'OTHER', child: Text('Generic Policy')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedCategory = val);
                      }
                    },
                  ),
                  const SizedBox(height: AppPadding.md),

                  // 3. Dynamic input rendering ( Postgres JSONB column fields)
                  if (_selectedCategory == 'VEHICLE') ...[
                    TextFormField(
                      controller: _vehicleCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Vehicle Number',
                        prefixIcon: Icon(Icons.directions_car_outlined),
                        hintText: 'e.g. MH-12-AB-1234',
                      ),
                      validator: (val) => _selectedCategory == 'VEHICLE' && (val == null || val.trim().isEmpty) ? 'Please enter the vehicle number' : null,
                    ),
                    const SizedBox(height: AppPadding.md),
                  ] else if (_selectedCategory == 'HEALTH') ...[
                    TextFormField(
                      controller: _membersCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Member Count',
                        prefixIcon: Icon(Icons.people_outline),
                        hintText: 'e.g. 4',
                      ),
                      validator: (val) => _selectedCategory == 'HEALTH' && (val == null || val.trim().isEmpty) ? 'Please specify member count' : null,
                    ),
                    const SizedBox(height: AppPadding.md),
                  ] else if (_selectedCategory == 'OFFICE') ...[
                    TextFormField(
                      controller: _officeCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Office Name / Establishment',
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      validator: (val) => _selectedCategory == 'OFFICE' && (val == null || val.trim().isEmpty) ? 'Please enter office name' : null,
                    ),
                    const SizedBox(height: AppPadding.md),
                  ],

                  // 4. Policy Number
                  TextFormField(
                    controller: _policyNumberCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Policy Identification Number',
                      prefixIcon: Icon(Icons.tag),
                    ),
                    validator: (val) => val == null || val.trim().isEmpty ? 'Please enter the policy number' : null,
                  ),
                  const SizedBox(height: AppPadding.md),

                  // 5. Expiry Date Picker Trigger
                  ListTile(
                    title: const Text('Policy Expiration Date', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                    subtitle: Text(
                      _selectedExpiryDate == null 
                          ? 'Select Date' 
                          : '${_selectedExpiryDate!.day.toString().padLeft(2, '0')}-${_selectedExpiryDate!.month.toString().padLeft(2, '0')}-${_selectedExpiryDate!.year}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                    ),
                    trailing: const Icon(Icons.calendar_today_outlined, color: AppColors.primary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      side: const BorderSide(color: AppColors.border),
                    ),
                    onTap: () => _selectExpiryDate(context),
                  ),
                  const SizedBox(height: AppPadding.lg),

                  // 6. Costs Financial inputs
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _costCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'MRP',
                            hintText: 'MRP',
                            prefixIcon: Icon(Icons.shopping_cart_outlined),
                          ),
                          validator: (val) => val == null || double.tryParse(val) == null ? 'Invalid MRP' : null,
                        ),
                      ),
                      const SizedBox(width: AppPadding.md),
                      Expanded(
                        child: TextFormField(
                          controller: _premiumCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Client Premium',
                            hintText: 'Sell Price',
                            prefixIcon: Icon(Icons.sell_outlined),
                          ),
                          validator: (val) => val == null || double.tryParse(val) == null ? 'Invalid premium' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppPadding.lg),

                  // 7. Policy PDF uploader picker card
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.border),
                    ),
                    padding: const EdgeInsets.all(AppPadding.md),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: const [
                                Icon(Icons.picture_as_pdf_outlined, color: AppColors.statusDiscontinued),
                                SizedBox(width: AppPadding.sm),
                                Text('Policy PDF File', style: TextStyle(fontWeight: FontWeight.bold)),
                              ],
                            ),
                            OutlinedButton(
                              onPressed: _pickPdfFile,
                              child: const Text('Browse File', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                        if (_selectedPdfName != null) ...[
                          const Divider(color: AppColors.border, height: AppPadding.md),
                          Row(
                            children: [
                              const Icon(Icons.check_circle, color: AppColors.statusActive, size: 18),
                              const SizedBox(width: AppPadding.sm),
                              Expanded(
                                child: Text(
                                  _selectedPdfName!,
                                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: AppPadding.md),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.statusDiscontinued, fontSize: 13),
                    ),
                  ],

                  const SizedBox(height: AppPadding.xl),

                  ElevatedButton(
                    onPressed: _isLoading ? null : _handleSave,
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)),
                          )
                        : Text(isEdit ? 'Save Updates' : 'Add Policy Record'),
                  ),
                ],
              ),
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}
