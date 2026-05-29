import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/constants.dart';
import '../../models/client.dart';
import '../../providers/client_providers.dart';

class ClientFormScreen extends ConsumerStatefulWidget {
  final String? clientId;

  const ClientFormScreen({super.key, this.clientId});

  @override
  ConsumerState<ClientFormScreen> createState() => _ClientFormScreenState();
}

class _ClientFormScreenState extends ConsumerState<ClientFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _nicknameController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;
  Client? _existingClient;

  @override
  void initState() {
    super.initState();
    if (widget.clientId != null) {
      _loadExistingClient();
    }
  }

  void _loadExistingClient() {
    ref.read(clientListProvider).whenData((list) {
      final client = list.firstWhere((c) => c.id == widget.clientId);
      _existingClient = client;
      _nameController.text = client.name;
      _phoneController.text = client.phone;
      _nicknameController.text = client.nickname ?? '';
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final client = Client(
        id: _existingClient?.id ?? '',
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        nickname: _nicknameController.text.trim().isEmpty ? null : _nicknameController.text.trim(),
        panCard: _existingClient?.panCard,
        aadhaarCard: _existingClient?.aadhaarCard,
        createdAt: _existingClient?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );

      if (_existingClient == null) {
        await ref.read(clientListProvider.notifier).createClient(client);
      } else {
        await ref.read(clientListProvider.notifier).updateClient(client);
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
        _errorMessage = e.toString().replaceAll('Exception: ', '');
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
    final isEdit = widget.clientId != null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Client Record' : 'Register New Client'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppPadding.md),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Info Card
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.border),
                ),
                padding: const EdgeInsets.all(AppPadding.md),
                child: Row(
                  children: const [
                    Icon(Icons.info_outline, color: AppColors.primary),
                    SizedBox(width: AppPadding.sm),
                    Expanded(
                      child: Text(
                        'Ensure the name, phone number, and nickname are accurate. KYC documents can be uploaded as files after creation.',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppPadding.md),

              // Inputs
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Client Full Name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (val) => val == null || val.trim().isEmpty ? 'Please enter the client name' : null,
              ),
              const SizedBox(height: AppPadding.md),

              TextFormField(
                controller: _nicknameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nickname (Optional)',
                  prefixIcon: Icon(Icons.face_outlined),
                  hintText: 'e.g. Pappu',
                ),
              ),
              const SizedBox(height: AppPadding.md),

              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (val) => val == null || val.trim().isEmpty ? 'Please enter the phone number' : null,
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
                    : Text(isEdit ? 'Save Changes' : 'Register Client'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
