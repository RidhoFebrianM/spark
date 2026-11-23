import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/app_failure.dart';
import '../../../core/install/install_prompt.dart';
import '../data/auth_repository.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  bool _showInstall = canOfferInstall;
  String? _installHint;

  Future<void> _install() async {
    final result = await promptInstall();
    if (!mounted) return;
    if (result == 'ios' || result == 'ios-other') return _showIosSteps(otherBrowser: result == 'ios-other');
    setState(() {
      if (result == 'accepted') _showInstall = false;
      _installHint = result == 'manual'
          ? 'Buka menu browser (titik tiga di pojok kanan atas), lalu pilih "Instal aplikasi" atau "Tambahkan ke layar utama".'
          : null;
    });
  }

  // iPhone/iPad cannot install from a button; the user has to add the page to the home screen by hand.
  void _showIosSteps({required bool otherBrowser}) {
    final steps = [
      if (otherBrowser)
        'Buka halaman ini di Safari: salin alamat spark-ubp-kepri.vercel.app lalu tempel di Safari.'
      else
        'Pastikan dibuka di Safari. Jika dibuka dari WhatsApp, ketuk ikon Safari/kompas untuk "Buka di Safari".',
      'Ketuk tombol Bagikan (kotak dengan panah ke atas) di bagian bawah layar.',
      'Gulir ke bawah, pilih "Tambah ke Layar Utama" (Add to Home Screen).',
      'Ketuk "Tambah". Ikon SPARK muncul di layar utama, buka aplikasi dari ikon itu.',
    ];
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Download di iPhone'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(radius: 12, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
                    const SizedBox(width: 10),
                    Expanded(child: Text(step)),
                  ],
                ),
              ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti'))],
      ),
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).signIn(_email.text, _password.text);
      // Router redirect takes over once the auth state changes.
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: PlnColors.navy,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF061F33), PlnColors.navy, PlnColors.blue],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: CustomPaint(
          painter: _BackdropPainter(),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  // Phone-width card even on desktop.
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    builder: (_, t, child) => Opacity(
                      opacity: t,
                      child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _Brand(),
                        const SizedBox(height: 22),
                        const Text(
                          'Selamat datang',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Masuk untuk memesan ruang rapat UBP Kepri',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.75)),
                        ),
                        const SizedBox(height: 22),
                        Container(
                          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 40,
                                offset: const Offset(0, 16),
                              ),
                            ],
                          ),
                          child: Form(
                            key: _form,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Masuk',
                                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: PlnColors.ink),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Gunakan email kantor dan kata sandi Anda.',
                                  style: TextStyle(fontSize: 13, color: PlnColors.muted),
                                ),
                                const SizedBox(height: 20),
                                TextFormField(
                                  controller: _email,
                                  decoration: _field('Email kantor', Icons.mail_outline),
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.username],
                                  validator: (v) =>
                                      (v == null || !v.contains('@')) ? 'Masukkan email yang valid.' : null,
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _password,
                                  decoration: _field('Kata sandi', Icons.lock_outline).copyWith(
                                    suffixIcon: IconButton(
                                      tooltip: _obscure ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi',
                                      onPressed: () => setState(() => _obscure = !_obscure),
                                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                    ),
                                  ),
                                  obscureText: _obscure,
                                  autofillHints: const [AutofillHints.password],
                                  validator: (v) => (v == null || v.isEmpty) ? 'Kata sandi wajib diisi.' : null,
                                  onFieldSubmitted: (_) => _submit(),
                                ),
                                if (_error != null) ...[
                                  const SizedBox(height: 14),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: PlnColors.red.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.error_outline, color: PlnColors.red, size: 20),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            _error!,
                                            style: TextStyle(
                                              color: theme.colorScheme.error,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 22),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 54),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                  ),
                                  onPressed: _busy ? null : _submit,
                                  child: _busy
                                      ? const SizedBox.square(
                                          dimension: 22,
                                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                                        )
                                      : const Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text('Masuk', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                            SizedBox(width: 8),
                                            Icon(Icons.arrow_forward_rounded, size: 20),
                                          ],
                                        ),
                                ),
                                const SizedBox(height: 16),
                                const Row(
                                  children: [
                                    Icon(Icons.info_outline, size: 16, color: PlnColors.muted),
                                    SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Akun dibuat oleh administrator. Hubungi admin jika belum memiliki akun.',
                                        style: TextStyle(fontSize: 12, color: PlnColors.muted),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_showInstall) ...[
                          const SizedBox(height: 18),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor: Colors.white.withValues(alpha: 0.08),
                              side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                              minimumSize: const Size(0, 50),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            onPressed: _install,
                            icon: const Icon(Icons.download_rounded),
                            label: const Text('Download aplikasi', style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          if (_installHint != null)
                            Container(
                              margin: const EdgeInsets.only(top: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                              child: Text(_installHint!, style: theme.textTheme.bodyMedium),
                            ),
                        ],
                        const SizedBox(height: 20),
                        Text(
                          '© PT PLN Indonesia Power UBP Kepri',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.55)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _field(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon),
    filled: true,
    fillColor: PlnColors.background,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: PlnColors.blue, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: PlnColors.red),
    ),
  );
}

class _Brand extends StatelessWidget {
  const _Brand();

  // Transparent variant made for dark backgrounds (SPARK dark artwork + PLN mark with a white wordmark),
  // so the gradient shows through. The image already carries the SPARK name and tagline.
  @override
  Widget build(BuildContext context) => Center(
    child: Image.asset(
      'assets/images/logo_spark_pln_dark.png',
      height: 104,
      fit: BoxFit.contain,
      semanticLabel: 'SPARK - Sistem Pemesanan Area Rapat Kepri, PLN Indonesia Power UBP Kepri',
    ),
  );
}

/// Faint atom orbits (from the SPARK logo) and soft glows behind the login card.
class _BackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      Offset(size.width * 0.95, size.height * 0.08),
      size.shortestSide * 0.45,
      Paint()..color = PlnColors.cyan.withValues(alpha: 0.12),
    );
    canvas.drawCircle(
      Offset(size.width * 0.02, size.height * 0.95),
      size.shortestSide * 0.5,
      Paint()..color = Colors.white.withValues(alpha: 0.05),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: 0.08);
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.18);
    final c = Offset(size.width * 0.88, size.height * 0.12);
    final r = Size(size.shortestSide * 0.9, size.shortestSide * 0.34);
    for (final angle in [-0.6, 0.6]) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height), line);
      for (final t in [0.4, 2.2, 3.9]) {
        canvas.drawCircle(Offset(math.cos(t) * r.width / 2, math.sin(t) * r.height / 2), 5, dot);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter oldDelegate) => false;
}
