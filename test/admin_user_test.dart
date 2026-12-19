import 'package:flutter_test/flutter_test.dart';
import 'package:sinergi_admin/core/models/admin_user.dart';

void main() {
  group('AdminUser', () {
    test('maps auth user fields and uses email as name fallback', () {
      final user = AdminUser.fromJson({
        'id': 'auth-user-1',
        'email': 'andi@example.com',
        'name': '',
        'created_at': '2026-01-10T10:00:00Z',
        'email_confirmed_at': '2026-01-10T10:01:00Z',
      });

      expect(user.displayName, 'andi');
      expect(user.isVerified, isTrue);
      expect(user.statusLabel, 'Aktif');
    });

    test('marks unverified users separately', () {
      final user = AdminUser.fromJson({
        'id': 'auth-user-2',
        'email': 'baru@example.com',
      });

      expect(user.isVerified, isFalse);
      expect(user.statusLabel, 'Belum verifikasi');
    });
  });
}
