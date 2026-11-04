import 'package:flutter/material.dart';

/// Development-only preview: renders the app inside a phone-sized frame when running on web,
/// so the mobile layout can be checked in a browser / VS Code Simple Browser.
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child});

  final Widget child;

  static const _screen = Size(390, 844);
  static const _insets = EdgeInsets.only(top: 47, bottom: 34);

  @override
  Widget build(BuildContext context) {
    final data = MediaQueryData.fromView(View.of(context))
        .copyWith(size: _screen, padding: _insets, viewPadding: _insets);
    return ColoredBox(
      color: const Color(0xFF2B2B2B),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(52)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(40),
              child: SizedBox.fromSize(
                size: _screen,
                child: MediaQuery(data: data, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
