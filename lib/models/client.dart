class Client {
  final String id;
  final String name;
  final String phone;
  final String? nickname;
  final String? panCard;
  final String? aadhaarCard;
  final DateTime createdAt;
  final DateTime updatedAt;

  Client({
    required this.id,
    required this.name,
    required this.phone,
    this.nickname,
    this.panCard,
    this.aadhaarCard,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Client.fromJson(Map<String, dynamic> json) {
    return Client(
      id: json['id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String,
      nickname: json['nickname'] as String?,
      panCard: json['pan_card'] as String?,
      aadhaarCard: json['aadhaar_card'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'nickname': nickname,
      'pan_card': panCard,
      'aadhaar_card': aadhaarCard,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  Client copyWith({
    String? id,
    String? name,
    String? phone,
    String? nickname,
    String? panCard,
    String? aadhaarCard,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Client(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      nickname: nickname ?? this.nickname,
      panCard: panCard ?? this.panCard,
      aadhaarCard: aadhaarCard ?? this.aadhaarCard,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
