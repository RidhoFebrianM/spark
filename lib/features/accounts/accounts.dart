import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/theme.dart';
import '../../core/app_failure.dart';
import '../../core/widgets.dart';
import '../auth/data/auth_repository.dart';

/// SPARK runs with two roles: employees book, super admins manage everything (client decision 2026-10-23).
const accountRoles = {'employee': 'Karyawan', 'super_admin': 'Super Admin'};

class Account {
  Account.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      fullName = j['full_name'] as String,
      employeeCode = j['employee_code'] as String?,
      isActive = j['is_active'] as bool,
      isAdmin = (j['user_roles'] as List? ?? const []).any((r) => (r as Map)['role'] == 'super_admin');

  final String id;
  final String fullName;
  final String? employeeCode;
  final bool isActive;
  final bool isAdmin;
}

final accountsRepositoryProvider = Provider<AccountsRepository>(
  (ref) => AccountsRepository(ref.watch(supabaseClientProvider)),
);

final accountsProvider = FutureProvider.autoDispose<List<Account>>(
  (ref) => ref.watch(accountsRepositoryProvider).accounts(),
);

class AccountsRepository {
  AccountsRepository(this._client);

  final SupabaseClient _client;

  Future<List<Account>> accounts() async {
    try {
      final rows = await _client
          .from('profiles')
          .select('id, full_name, employee_code, is_active, user_roles(role)')
          .order('full_name', ascending: true);
      return [for (final r in rows) Account.fromJson(r)];
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Runs server-side (Edge Function `create-user`): creating auth users needs the service key.
  Future<void> create({
    required String email,
    required String password,
    required String fullName,
    required String role,
    String? employeeCode,
  }) async {
    try {
      await _client.functions.invoke(
        'create-user',
        body: {
          'email': email,
          'password': password,
          'full_name': fullName,
          'employee_code': employeeCode,
          'role': role,
        },
      );
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Runs server-side (Edge Function `delete-user`). Returns false when the account had booking history
  /// and was deactivated instead of deleted, so reports keep the organizer.
  Future<bool> delete(String id) async {
    try {
      final res = await _client.functions.invoke('delete-user', body: {'user_id': id});
      return (res.data as Map)['result'] == 'deleted';
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}

Future<void> _confirmDelete(BuildContext context, WidgetRef ref, Account a) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Hapus akun ${a.fullName}?'),
      content: const Text(
        'Akun tidak bisa dipakai masuk lagi. Jika akun ini pernah memesan ruang, '
        'akun hanya dinonaktifkan agar riwayat dan laporan tetap utuh.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: PlnColors.red),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    final deleted = await ref.read(accountsRepositoryProvider).delete(a.id);
    ref.invalidate(accountsProvider);
    if (context.mounted) {
      showSnack(context, deleted ? 'Akun dihapus.' : 'Akun memiliki riwayat pemesanan, jadi dinonaktifkan.');
    }
  } catch (e) {
    if (context.mounted) showSnack(context, AppFailure.from(e).message);
  }
}

class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(supabaseClientProvider).auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Akun')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await showDialog<bool>(context: context, builder: (_) => const _CreateAccountDialog());
          if (created == true) {
            ref.invalidate(accountsProvider);
            if (context.mounted) showSnack(context, 'Akun berhasil dibuat.');
          }
        },
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Buat akun'),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(accountsProvider.future).then((_) {}, onError: (_) {}),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            AsyncSection(
              value: ref.watch(accountsProvider),
              onRetry: () => ref.invalidate(accountsProvider),
              builder: (list) => Column(
                children: [
                  for (final a in list)
                    Card(
                      child: ListTile(
                        leading: Icon(a.isAdmin ? Icons.admin_panel_settings_outlined : Icons.person_outline),
                        title: Text(a.fullName),
                        subtitle: Text([a.isAdmin ? 'Super Admin' : 'Karyawan', ?a.employeeCode].join(' · ')),
                        trailing: !a.isActive
                            ? const StatusBadge(label: 'Nonaktif', color: PlnColors.neutral, icon: Icons.block)
                            : a.id == me
                            ? null
                            : IconButton(
                                tooltip: 'Hapus akun',
                                color: PlnColors.red,
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _confirmDelete(context, ref, a),
                              ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateAccountDialog extends ConsumerStatefulWidget {
  const _CreateAccountDialog();

  @override
  ConsumerState<_CreateAccountDialog> createState() => _CreateAccountDialogState();
}

class _CreateAccountDialogState extends ConsumerState<_CreateAccountDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  String _role = 'employee';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _code, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(accountsRepositoryProvider)
          .create(
            email: _email.text.trim(),
            password: _password.text,
            fullName: _name.text.trim(),
            employeeCode: _code.text.trim().isEmpty ? null : _code.text.trim(),
            role: _role,
          );
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Buat akun'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nama lengkap *'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Nama wajib diisi.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email *'),
              validator: (v) => (v ?? '').contains('@') ? null : 'Masukkan email yang valid.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _code,
              decoration: const InputDecoration(labelText: 'Nomor pegawai'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              decoration: const InputDecoration(labelText: 'Kata sandi awal *', helperText: 'Minimal 8 karakter'),
              inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
              validator: (v) => (v ?? '').length < 8 ? 'Kata sandi minimal 8 karakter.' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Peran'),
              items: [for (final e in accountRoles.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _role = v ?? 'employee'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: PlnColors.red)),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: _busy
            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Text('Buat'),
      ),
    ],
  );
}
