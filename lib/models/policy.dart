class Policy {
  final String id;
  final String clientId;
  final String providerId;
  final String? brokerId; // Added dynamic broker support
  final String category; // 'VEHICLE', 'HEALTH', 'OFFICE'
  final String policyNumber;
  final String? pdfPath;
  final DateTime expiryDate;
  final double brokerCost;
  final double sellingPremium;
  final double profit; // Computed dynamically or fetched
  final String status; // 'ACTIVE', 'EXPIRING', 'RENEWED', 'DISCONTINUED'
  final Map<String, dynamic> additionalFields; // Maps standard Postgres JSONB
  final String? parentPolicyId;
  final DateTime createdAt;
  final DateTime updatedAt;

  Policy({
    required this.id,
    required this.clientId,
    required this.providerId,
    this.brokerId,
    required this.category,
    required this.policyNumber,
    this.pdfPath,
    required this.expiryDate,
    required this.brokerCost,
    required this.sellingPremium,
    required this.profit,
    required this.status,
    required this.additionalFields,
    this.parentPolicyId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Policy.fromJson(Map<String, dynamic> json) {
    // Parse double values safely supporting both int/double
    final double brokerCostVal = (json['broker_cost'] as num).toDouble();
    final double sellingPremiumVal = (json['selling_premium'] as num).toDouble();
    final double profitVal = json['profit'] != null 
        ? (json['profit'] as num).toDouble() 
        : (sellingPremiumVal - brokerCostVal);

    return Policy(
      id: json['id'] as String,
      clientId: json['client_id'] as String,
      providerId: json['provider_id'] as String,
      brokerId: json['broker_id'] as String?,
      category: json['category'] as String,
      policyNumber: json['policy_number'] as String,
      pdfPath: json['pdf_path'] as String?,
      expiryDate: DateTime.parse(json['expiry_date'] as String),
      brokerCost: brokerCostVal,
      sellingPremium: sellingPremiumVal,
      profit: profitVal,
      status: json['status'] as String,
      additionalFields: json['additional_fields'] != null 
          ? Map<String, dynamic>.from(json['additional_fields'] as Map) 
          : {},
      parentPolicyId: json['parent_policy_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'client_id': clientId,
      'provider_id': providerId,
      'broker_id': brokerId,
      'category': category,
      'policy_number': policyNumber,
      'pdf_path': pdfPath,
      'expiry_date': expiryDate.toIso8601String().substring(0, 10), // Only date (YYYY-MM-DD)
      'broker_cost': brokerCost,
      'selling_premium': sellingPremium,
      'status': status,
      'additional_fields': additionalFields,
      'parent_policy_id': parentPolicyId,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  Policy copyWith({
    String? id,
    String? clientId,
    String? providerId,
    String? brokerId,
    String? category,
    String? policyNumber,
    String? pdfPath,
    DateTime? expiryDate,
    double? brokerCost,
    double? sellingPremium,
    double? profit,
    String? status,
    Map<String, dynamic>? additionalFields,
    String? parentPolicyId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Policy(
      id: id ?? this.id,
      clientId: clientId ?? this.clientId,
      providerId: providerId ?? this.providerId,
      brokerId: brokerId ?? this.brokerId,
      category: category ?? this.category,
      policyNumber: policyNumber ?? this.policyNumber,
      pdfPath: pdfPath ?? this.pdfPath,
      expiryDate: expiryDate ?? this.expiryDate,
      brokerCost: brokerCost ?? this.brokerCost,
      sellingPremium: sellingPremium ?? this.sellingPremium,
      profit: profit ?? this.profit,
      status: status ?? this.status,
      additionalFields: additionalFields ?? this.additionalFields,
      parentPolicyId: parentPolicyId ?? this.parentPolicyId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
