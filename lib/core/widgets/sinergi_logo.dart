import 'package:flutter/material.dart';

/// Official Sinergi wordmark supplied with the project branding assets.
/// The white surface keeps the dark-green wordmark readable in the dark sidebar.
class SinergiLogo extends StatelessWidget {
  const SinergiLogo({super.key, this.compact = false, this.onDark = false});

  final bool compact;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/branding/sinergi-logo.png',
      width: compact ? 138 : (onDark ? 184 : 240),
      height: compact ? 44 : (onDark ? 58 : 78),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      semanticLabel: 'Logo Sinergi',
    );

    if (!onDark) return image;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: image,
    );
  }
}
