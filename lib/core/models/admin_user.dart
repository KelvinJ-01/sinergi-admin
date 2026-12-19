class AdminUser {
  const AdminUser({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.createdAt,
    required this.lastSignInAt,
    required this.emailConfirmedAt,
    required this.bannedUntil,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final DateTime? createdAt;
  final DateTime? lastSignInAt;
  final DateTime? emailConfirmedAt;
  final DateTime? bannedUntil;

  bool get isSuspended =>
      bannedUntil != null && bannedUntil!.isAfter(DateTime.now().toUtc());

  bool get isVerified => emailConfirmedAt != null;

  String get displayName {
    final value = name.trim();
    if (value.isNotEmpty) return value;
    if (email.contains('@')) return email.split('@').first;
    return 'Pengguna Sinergi';
  }

  String get statusLabel {
    if (isSuspended) return 'Ditangguhkan';
    if (!isVerified) return 'Belum verifikasi';
    return 'Aktif';
  }

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    final rawName = (json['name'] ?? '').toString();
    return AdminUser(
      id: (json['id'] ?? '').toString(),
      name: rawName,
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      createdAt: _date(json['created_at']),
      lastSignInAt: _date(json['last_sign_in_at']),
      emailConfirmedAt: _date(json['email_confirmed_at']),
      bannedUntil: _date(json['banned_until']),
    );
  }

  static DateTime? _date(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }
}
