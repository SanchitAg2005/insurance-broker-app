class KycDocument {
  final String id;
  final String clientId;
  final String documentType; // 'PAN_IMAGE', 'AADHAAR_IMAGE', 'CUSTOM'
  final String storagePath; // Link to private bucket
  final DateTime createdAt;

  KycDocument({
    required this.id,
    required this.clientId,
    required this.documentType,
    required this.storagePath,
    required this.createdAt,
  });

  factory KycDocument.fromJson(Map<String, dynamic> json) {
    return KycDocument(
      id: json['id'] as String,
      clientId: json['client_id'] as String,
      documentType: json['document_type'] as String,
      storagePath: json['storage_path'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'client_id': clientId,
      'document_type': documentType,
      'storage_path': storagePath,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
