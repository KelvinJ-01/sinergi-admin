import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/brand.dart';
import '../users/user_management_screen.dart';
import 'login_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final client = Supabase.instance.client;
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = client.auth.currentUser;
        if (user == null) return const LoginScreen();
        return _AdminRoleGate(key: ValueKey(user.id), userId: user.id);
      },
    );
  }
}

class _AdminRoleGate extends StatefulWidget {
  const _AdminRoleGate({super.key, required this.userId});

  final String userId;

  @override
  State<_AdminRoleGate> createState() => _AdminRoleGateState();
}

class _AdminRoleGateState extends State<_AdminRoleGate> {
  late Future<String?> _roleFuture;

  @override
  void initState() {
    super.initState();
    _roleFuture = _loadRole();
  }

  Future<String?> _loadRole() async {
    final row = await Supabase.instance.client
        .from('sinergi_user_roles')
        .select('role')
        .eq('user_id', widget.userId)
        .maybeSingle();
    return row?['role']?.toString();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _roleFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _GateLoading();
        }
        if (snapshot.hasError) {
          return _AccessDenied(
            message:
                'Gagal memverifikasi role administrator. Periksa koneksi dan kebijakan RLS.',
            onRetry: () => setState(() => _roleFuture = _loadRole()),
          );
        }
        if (snapshot.data != 'admin') {
          return _AccessDenied(
            message:
                'Akun ini belum memiliki role admin untuk mengelola pengguna Sinergi.',
          );
        }
        return const UserManagementScreen();
      },
    );
  }
}

class _GateLoading extends StatelessWidget {
  const _GateLoading();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _AccessDenied extends StatelessWidget {
  const _AccessDenied({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SinergiBrand.canvas,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.admin_panel_settings_outlined,
                      size: 52,
                      color: SinergiBrand.danger,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Akses ditolak',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(message, textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    if (onRetry != null) ...[
                      OutlinedButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Coba lagi'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextButton.icon(
                      onPressed: () => Supabase.instance.client.auth.signOut(),
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Keluar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
