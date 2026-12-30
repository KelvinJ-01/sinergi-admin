import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/admin_user.dart';

class AdminUsersResult {
  const AdminUsersResult({required this.users, required this.truncated});

  final List<AdminUser> users;
  final bool truncated;
}

class AdminUserService {
  AdminUserService(this._client);

  final SupabaseClient _client;

  Future<AdminUsersResult> fetchUsers() async {
    final response = await _client.functions.invoke(
      'admin-users',
      body: const {'action': 'list'},
    );
    final data = _asMap(response.data);
    final items = data['users'];
    if (items is! List) {
      throw const FormatException('Respons daftar pengguna tidak valid.');
    }

    return AdminUsersResult(
      users: items
          .whereType<Map>()
          .map((item) => AdminUser.fromJson(_asMap(item)))
          .toList(growable: false),
      truncated: data['truncated'] == true,
    );
  }

  Future<void> updateName({
    required String userId,
    required String name,
  }) async {
    await _invoke({
      'action': 'update_name',
      'user_id': userId,
      'name': name.trim(),
    });
  }

  Future<void> setSuspended({
    required String userId,
    required bool suspended,
  }) async {
    await _invoke({
      'action': 'set_status',
      'user_id': userId,
      'suspended': suspended,
    });
  }

  Future<void> _invoke(Map<String, Object?> body) async {
    final response = await _client.functions.invoke('admin-users', body: body);
    if (response.status < 200 || response.status >= 300) {
      final payload = _asMap(response.data);
      throw StateError(
        (payload['error'] ?? 'Permintaan pengelolaan pengguna gagal.')
            .toString(),
      );
    }
  }

  Map<String, dynamic> _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FormatException('Format respons server tidak dikenali.');
  }
}
