import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme/brand.dart';
import '../core/widgets/sinergi_logo.dart';

class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.child});

  final Widget child;

  Future<void> _signOut(BuildContext context) async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final email = Supabase.instance.client.auth.currentUser?.email ?? 'Admin';

    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 920;
        return Scaffold(
          backgroundColor: SinergiBrand.canvas,
          body: Row(
            children: [
              if (desktop) const _Sidebar(),
              Expanded(
                child: Column(
                  children: [
                    _TopBar(
                      email: email,
                      desktop: desktop,
                      onSignOut: () => _signOut(context),
                    ),
                    Expanded(child: child),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 258,
      color: SinergiBrand.primary,
      padding: const EdgeInsets.fromLTRB(20, 26, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 42),
            child: SinergiLogo(onDark: true),
          ),
          const Padding(
            padding: EdgeInsets.only(left: 12, bottom: 12),
            child: Text(
              'MENU UTAMA',
              style: TextStyle(
                color: Colors.white60,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const ListTile(
              leading: Icon(Icons.people_alt_outlined, color: Colors.white),
              title: Text(
                'Manajemen Pengguna',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              dense: true,
              minLeadingWidth: 22,
            ),
          ),
          const Spacer(),
          const Divider(color: Colors.white24),
          const SizedBox(height: 12),
          const Row(
            children: [
              Icon(Icons.shield_outlined, color: Colors.white70, size: 17),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Area administrator',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.email,
    required this.desktop,
    required this.onSignOut,
  });

  final String email;
  final bool desktop;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 76,
      padding: EdgeInsets.symmetric(horizontal: desktop ? 32 : 18),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: SinergiBrand.border)),
      ),
      child: Row(
        children: [
          if (!desktop) ...[
            const SinergiLogo(compact: true),
            const SizedBox(width: 18),
            const VerticalDivider(indent: 22, endIndent: 22),
            const SizedBox(width: 16),
          ],
          if (desktop) ...[
            Text(
              'Admin Panel',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Spacer(),
          ] else
            const Spacer(),
          const Icon(
            Icons.account_circle_outlined,
            color: SinergiBrand.muted,
            size: 22,
          ),
          const SizedBox(width: 9),
          if (desktop)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(
                email,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: SinergiBrand.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Keluar',
            child: IconButton(
              onPressed: onSignOut,
              icon: const Icon(Icons.logout_rounded),
              color: SinergiBrand.muted,
            ),
          ),
        ],
      ),
    );
  }
}
