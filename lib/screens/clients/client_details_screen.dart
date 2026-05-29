import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';

import '../../core/constants/constants.dart';
import '../../core/utils/error_handler.dart';
import '../../core/widgets/error_display.dart';
import '../../models/client.dart';
import '../../models/policy.dart';
import '../../models/kyc_document.dart';
import '../../models/provider.dart';
import '../../providers/client_providers.dart';
import '../../providers/policy_providers.dart';
import '../../providers/provider_providers.dart';

class ClientDetailsScreen extends ConsumerStatefulWidget {
  final String clientId;

  const ClientDetailsScreen({super.key, required this.clientId});

  @override
  ConsumerState<ClientDetailsScreen> createState() => _ClientDetailsScreenState();
}

class _ClientDetailsScreenState extends ConsumerState<ClientDetailsScreen> {
  bool _isUploadingKyc = false;

  Future<void> _deleteClient() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Client?'),
        content: const Text('This will delete this client and ALL their associated policies and documents. This cannot be undone.'),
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
      try {
        await ref.read(clientListProvider.notifier).deleteClient(widget.clientId);
        if (mounted) {
          context.go('/');
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed: $e'), backgroundColor: AppColors.statusDiscontinued),
          );
        }
      }
    }
  }

  // Pick camera snap/photo and compress
  Future<String?> _promptDocumentName() async {
    final ctrl = TextEditingController();
    return await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.border),
        ),
        title: const Text('Other KYC Document', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter a descriptive name for this document:', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: AppPadding.sm),
            TextField(
              controller: ctrl,
              autofocus: true,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                hintText: 'e.g. Driving License, Voter ID',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              final name = ctrl.text.trim();
              Navigator.pop(context, name.isEmpty ? 'Other Doc' : name);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  Future<void> _uploadKycPhoto(String documentType) async {
    if (documentType == 'AADHAAR_IMAGE') {
      // 1. Capture Front
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please capture the FRONT side of your Aadhaar Card'), duration: Duration(seconds: 2)),
      );
      final picker = ImagePicker();
      final frontImage = await picker.pickImage(source: ImageSource.camera);
      if (frontImage == null) return;

      // 2. Capture Back
      await Future.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Front captured. Now capture the BACK side of your Aadhaar Card'), duration: Duration(seconds: 2)),
      );
      final backImage = await picker.pickImage(source: ImageSource.camera);
      if (backImage == null) return;

      // 3. Process and upload both
      setState(() => _isUploadingKyc = true);
      try {
        final tempDir = await getTemporaryDirectory();
        
        // Compress Front
        final frontPath = '${tempDir.path}/aadhaar_front_compress_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final compressedFront = await FlutterImageCompress.compressAndGetFile(frontImage.path, frontPath, quality: 75);
        final uploadFrontPath = compressedFront?.path ?? frontImage.path;
        final extensionFront = uploadFrontPath.split('.').last;
        final fileNameFront = 'kyc_aadhaar_front_${DateTime.now().millisecondsSinceEpoch}.$extensionFront';

        // Compress Back
        final backPath = '${tempDir.path}/aadhaar_back_compress_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final compressedBack = await FlutterImageCompress.compressAndGetFile(backImage.path, backPath, quality: 75);
        final uploadBackPath = compressedBack?.path ?? backImage.path;
        final extensionBack = uploadBackPath.split('.').last;
        final fileNameBack = 'kyc_aadhaar_back_${DateTime.now().millisecondsSinceEpoch}.$extensionBack';

        // Stream both to Supabase
        await ref.read(clientRepositoryProvider).uploadKycDocument(
          clientId: widget.clientId,
          documentType: 'AADHAAR_FRONT',
          localPath: uploadFrontPath,
          fileName: fileNameFront,
        );

        await ref.read(clientRepositoryProvider).uploadKycDocument(
          clientId: widget.clientId,
          documentType: 'AADHAAR_BACK',
          localPath: uploadBackPath,
          fileName: fileNameBack,
        );

        ref.invalidate(clientKycProvider(widget.clientId));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Successfully uploaded Aadhaar Front and Back documents')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Upload failed: $e'), backgroundColor: AppColors.statusDiscontinued),
          );
        }
      } finally {
        if (mounted) setState(() => _isUploadingKyc = false);
      }
      return;
    }

    String resolvedType = documentType;
    if (documentType == 'CUSTOM') {
      final customName = await _promptDocumentName();
      if (customName == null) return;
      resolvedType = 'CUSTOM:$customName';
    }

    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.camera);
    if (image == null) return;

    setState(() => _isUploadingKyc = true);
    try {
      // 1. Client side image compression
      final tempDir = await getTemporaryDirectory();
      final targetPath = '${tempDir.path}/kyc_compress_${DateTime.now().millisecondsSinceEpoch}.jpg';
      
      final compressedFile = await FlutterImageCompress.compressAndGetFile(
        image.path,
        targetPath,
        quality: 75,
      );

      final uploadPath = compressedFile?.path ?? image.path;
      final extension = uploadPath.split('.').last;
      final fileName = 'kyc_${resolvedType.toLowerCase().replaceAll(':', '_')}_${DateTime.now().millisecondsSinceEpoch}.$extension';

      // 2. Stream to Supabase
      await ref.read(clientRepositoryProvider).uploadKycDocument(
        clientId: widget.clientId,
        documentType: resolvedType,
        localPath: uploadPath,
        fileName: fileName,
      );

      ref.invalidate(clientKycProvider(widget.clientId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Successfully uploaded KYC document')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e'), backgroundColor: AppColors.statusDiscontinued),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingKyc = false);
    }
  }

  // Pick PDF/File and upload directly
  Future<void> _uploadKycFile(String documentType) async {
    if (documentType == 'AADHAAR_IMAGE') {
      // 1. Pick Front
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select the FRONT side file of Aadhaar Card'), duration: Duration(seconds: 2)),
      );
      final frontResult = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'png']);
      if (frontResult == null || frontResult.files.single.path == null) return;
      final frontPath = frontResult.files.single.path!;

      // 2. Pick Back
      await Future.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Front selected. Now select the BACK side file of Aadhaar Card'), duration: Duration(seconds: 2)),
      );
      final backResult = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'png']);
      if (backResult == null || backResult.files.single.path == null) return;
      final backPath = backResult.files.single.path!;

      // 3. Upload both
      setState(() => _isUploadingKyc = true);
      try {
        final extensionFront = frontPath.split('.').last;
        final fileNameFront = 'kyc_aadhaar_front_${DateTime.now().millisecondsSinceEpoch}.$extensionFront';

        final extensionBack = backPath.split('.').last;
        final fileNameBack = 'kyc_aadhaar_back_${DateTime.now().millisecondsSinceEpoch}.$extensionBack';

        await ref.read(clientRepositoryProvider).uploadKycDocument(
          clientId: widget.clientId,
          documentType: 'AADHAAR_FRONT',
          localPath: frontPath,
          fileName: fileNameFront,
        );

        await ref.read(clientRepositoryProvider).uploadKycDocument(
          clientId: widget.clientId,
          documentType: 'AADHAAR_BACK',
          localPath: backPath,
          fileName: fileNameBack,
        );

        ref.invalidate(clientKycProvider(widget.clientId));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Successfully uploaded Aadhaar Front and Back documents')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Upload failed: $e'), backgroundColor: AppColors.statusDiscontinued),
          );
        }
      } finally {
        if (mounted) setState(() => _isUploadingKyc = false);
      }
      return;
    }

    String resolvedType = documentType;
    if (documentType == 'CUSTOM') {
      final customName = await _promptDocumentName();
      if (customName == null) return;
      resolvedType = 'CUSTOM:$customName';
    }

    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'png']);
    if (result == null || result.files.single.path == null) return;

    setState(() => _isUploadingKyc = true);
    try {
      final localPath = result.files.single.path!;
      final extension = localPath.split('.').last;
      final fileName = 'kyc_${resolvedType.toLowerCase().replaceAll(':', '_')}_${DateTime.now().millisecondsSinceEpoch}.$extension';

      await ref.read(clientRepositoryProvider).uploadKycDocument(
        clientId: widget.clientId,
        documentType: resolvedType,
        localPath: localPath,
        fileName: fileName,
      );

      ref.invalidate(clientKycProvider(widget.clientId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Successfully uploaded KYC document')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e'), backgroundColor: AppColors.statusDiscontinued),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingKyc = false);
    }
  }

  // Secure Signed View & Share
  Future<void> _viewOrShareKyc(KycDocument doc, bool isShare) async {
    try {
      final signedUrl = await ref.read(clientRepositoryProvider).getKycSignedUrl(doc.storagePath);
      
      if (isShare) {
        // Download binary to temp directory and trigger sharesheet
        final tempDir = await getTemporaryDirectory();
        final extension = doc.storagePath.split('.').last;
        final localPath = '${tempDir.path}/${doc.documentType}_file.$extension';
        final file = File(localPath);
        
        final response = await http.get(Uri.parse(signedUrl));
        await file.writeAsBytes(response.bodyBytes);
        
        await Share.shareXFiles([XFile(localPath)], text: 'KYC: ${doc.documentType}');
        // Hardening: Immediate local storage release
        if (await file.exists()) {
          await file.delete();
        }
      } else {
        // Tapping simple opens in external browser using secure link
        final uri = Uri.parse(signedUrl);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _deleteKyc(KycDocument doc) async {
    try {
      await ref.read(clientRepositoryProvider).deleteKycDocument(doc.id, doc.storagePath);
      ref.invalidate(clientKycProvider(widget.clientId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('KYC document deleted')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Deletion failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Watch list to extract client information
    final clientsState = ref.watch(clientListProvider);
    final kycState = ref.watch(clientKycProvider(widget.clientId));
    final policiesState = ref.watch(clientPoliciesProvider(widget.clientId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Client Ledger Profile'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/clients/${widget.clientId}/edit'),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: AppColors.statusDiscontinued),
            onPressed: _deleteClient,
          ),
        ],
      ),
      body: clientsState.when(
        data: (list) {
          final client = list.firstWhere(
            (c) => c.id == widget.clientId,
            orElse: () => Client(
              id: '',
              name: 'Unknown Client',
              phone: '',
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          );

          if (client.id.isEmpty) {
            return const Center(child: Text('Client record not found'));
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(clientKycProvider(widget.clientId));
              ref.invalidate(clientPoliciesProvider(widget.clientId));
              try {
                await Future.wait([
                  ref.read(clientKycProvider(widget.clientId).future),
                  ref.read(clientPoliciesProvider(widget.clientId).future),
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
                  // 1. Google Contacts styled Profile Summary Card
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: AppColors.border),
                    ),
                    padding: const EdgeInsets.all(AppPadding.lg),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundColor: AppColors.primary.withOpacity(0.2),
                          child: Text(
                            client.name.substring(0, client.name.isEmpty ? 1 : 1).toUpperCase(),
                            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.primary),
                          ),
                        ),
                        const SizedBox(height: AppPadding.md),
                        Text(
                          client.name,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                        ),
                        if (client.nickname != null && client.nickname!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '(${client.nickname})',
                            style: const TextStyle(
                              fontSize: 15,
                              fontStyle: FontStyle.italic,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.phone_outlined, size: 16, color: AppColors.textSecondary),
                            const SizedBox(width: 6),
                            Text(client.phone, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary)),
                            const SizedBox(width: AppPadding.sm),
                            IconButton(
                              icon: const Icon(Icons.phone, color: AppColors.statusActive, size: 20),
                              onPressed: () async {
                                final uri = Uri.parse('tel:${client.phone}');
                                if (await canLaunchUrl(uri)) await launchUrl(uri);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppPadding.lg),

                  // 2. KYC Document Vault Card
                  _KycVaultSection(
                    kycState: kycState,
                    isUploading: _isUploadingKyc,
                    onCapture: _uploadKycPhoto,
                    onUpload: _uploadKycFile,
                    onView: (doc) => _viewOrShareKyc(doc, false),
                    onShare: (doc) => _viewOrShareKyc(doc, true),
                    onDelete: _deleteKyc,
                    onRetry: () => ref.invalidate(clientKycProvider(widget.clientId)),
                  ),
                  const SizedBox(height: AppPadding.lg),

                  // 3. Policies Card Header & Add button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Policies Ledger',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                      ),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add Policy', style: TextStyle(fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: AppPadding.md, vertical: 8),
                        ),
                        onPressed: () => context.push('/clients/${widget.clientId}/policies/new'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppPadding.sm),

                  // Policies Dynamic List
                  policiesState.when(
                    data: (policiesList) {
                      if (policiesList.isEmpty) {
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppPadding.lg),
                            child: Column(
                              children: const [
                                Icon(Icons.shield_outlined, size: 36, color: AppColors.textMuted),
                                SizedBox(height: AppPadding.sm),
                                Text('No policy records registered for this client', style: TextStyle(color: AppColors.textSecondary)),
                              ],
                            ),
                          ),
                        );
                      }

                      return ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: policiesList.length,
                        itemBuilder: (context, index) {
                          final policy = policiesList[index];
                          return _PolicyListCard(policy: policy);
                        },
                      );
                    },
                    loading: () => const Center(child: Padding(padding: EdgeInsets.all(AppPadding.lg), child: CircularProgressIndicator())),
                    error: (e, _) => ErrorDisplay(
                      message: ErrorHandler.getErrorMessage(e),
                      onRetry: () => ref.invalidate(clientPoliciesProvider(widget.clientId)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator(color: AppColors.primary)),
        error: (err, _) => ErrorDisplay(
          message: ErrorHandler.getErrorMessage(err),
          onRetry: () => ref.invalidate(clientListProvider),
        ),
      ),
    );
  }
}

// --- SUB-WIDGET: KYC VAULT CARD ---
class _KycVaultSection extends StatelessWidget {
  final AsyncValue<List<KycDocument>> kycState;
  final bool isUploading;
  final Function(String) onCapture;
  final Function(String) onUpload;
  final Function(KycDocument) onView;
  final Function(KycDocument) onShare;
  final Function(KycDocument) onDelete;
  final VoidCallback? onRetry;

  const _KycVaultSection({
    required this.kycState,
    required this.isUploading,
    required this.onCapture,
    required this.onUpload,
    required this.onView,
    required this.onShare,
    required this.onDelete,
    this.onRetry,
  });

  void _showDocumentOptions(BuildContext context, String type) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppPadding.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Upload $type Document', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: AppPadding.md),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: AppColors.primary),
                title: const Text('Capture with Camera'),
                onTap: () {
                  Navigator.pop(context);
                  onCapture(type);
                },
              ),
              ListTile(
                leading: const Icon(Icons.file_present, color: AppColors.primary),
                title: const Text('Select File / Photo'),
                onTap: () {
                  Navigator.pop(context);
                  onUpload(type);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: const [
                  Icon(Icons.folder_shared_outlined, color: AppColors.primary),
                  SizedBox(width: AppPadding.sm),
                  Text('KYC Document Vault', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                ],
              ),
              if (isUploading)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: AppPadding.md),
          
          // Action uploads grids
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isUploading ? null : () => _showDocumentOptions(context, 'PAN_IMAGE'),
                  child: const Text('PAN File', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: AppPadding.sm),
              Expanded(
                child: OutlinedButton(
                  onPressed: isUploading ? null : () => _showDocumentOptions(context, 'AADHAAR_IMAGE'),
                  child: const Text('Aadhaar File', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: AppPadding.sm),
              Expanded(
                child: OutlinedButton(
                  onPressed: isUploading ? null : () => _showDocumentOptions(context, 'CUSTOM'),
                  child: const Text('Other KYC', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
          
          const Divider(color: AppColors.border, height: AppPadding.lg),

          // File List
          kycState.when(
            data: (list) {
              if (list.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppPadding.md),
                  child: Text(
                    'No digital uploads stored. Capture docs to secure them in cloud vault.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                );
              }

              return Column(
                children: list.map((doc) => _KycFileRow(
                  doc: doc,
                  onView: () => onView(doc),
                  onShare: () => onShare(doc),
                  onDelete: () => onDelete(doc),
                )).toList(),
              );
            },
            loading: () => const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator())),
            error: (e, _) => ErrorDisplay(
              message: ErrorHandler.getErrorMessage(e),
              onRetry: onRetry,
            ),
          ),
        ],
      ),
    );
  }
}

class _KycFileRow extends StatelessWidget {
  final KycDocument doc;
  final VoidCallback onView;
  final VoidCallback onShare;
  final VoidCallback onDelete;

  const _KycFileRow({
    required this.doc,
    required this.onView,
    required this.onShare,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final typeText = doc.documentType.startsWith('CUSTOM')
        ? (doc.documentType.contains(':') ? doc.documentType.split(':').last.trim() : 'Other Doc')
        : (doc.documentType == 'PAN_IMAGE'
            ? 'PAN Card'
            : (doc.documentType == 'AADHAAR_FRONT'
                ? 'Aadhaar Front'
                : (doc.documentType == 'AADHAAR_BACK' ? 'Aadhaar Back' : 'Aadhaar Card')));
    final extension = doc.storagePath.split('.').last.toUpperCase();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.file_present_outlined, color: AppColors.textSecondary, size: 20),
              const SizedBox(width: AppPadding.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(typeText, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  Text('$extension format', style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
                ],
              ),
            ],
          ),
          Row(
            children: [
              IconButton(icon: const Icon(Icons.visibility_outlined, size: 20), onPressed: onView),
              IconButton(icon: const Icon(Icons.share_outlined, size: 20), onPressed: onShare),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.statusDiscontinued),
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Delete File?'),
                      content: const Text('Remove this digital file from cloud vault?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(context);
                            onDelete();
                          },
                          style: TextButton.styleFrom(foregroundColor: AppColors.statusDiscontinued),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// --- SUB-WIDGET: POLICIES LEDGER LIST CARD ---
class _PolicyListCard extends ConsumerWidget {
  final Policy policy;

  const _PolicyListCard({required this.policy});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Dynamic statuses styling
    final Color badgeColor = policy.status == 'ACTIVE'
        ? AppColors.statusActive
        : (policy.status == 'EXPIRING' 
            ? AppColors.statusExpiring 
            : (policy.status == 'RENEWED' ? AppColors.statusRenewed : AppColors.textMuted));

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
        padding: const EdgeInsets.all(AppPadding.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${policy.category} Policy',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.textPrimary),
                    ),
                    const SizedBox(width: AppPadding.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        policy.status,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('$providerName • No: ${policy.policyNumber}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(height: 2),
                Text(
                  'Expires: ${policy.expiryDate.day.toString().padLeft(2, '0')}-${policy.expiryDate.month.toString().padLeft(2, '0')}-${policy.expiryDate.year}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted),
                ),
              ],
            ),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
