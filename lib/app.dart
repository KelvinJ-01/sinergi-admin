import 'package:flutter/material.dart';

import 'core/theme/brand.dart';
import 'features/auth/auth_gate.dart';

class SinergiAdminApp extends StatelessWidget {
  const SinergiAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sinergi Admin Panel',
      debugShowCheckedModeBanner: false,
      theme: SinergiBrand.theme,
      home: const AuthGate(),
    );
  }
}
