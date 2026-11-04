import 'package:supabase_flutter/supabase_flutter.dart';

/// User-facing error. Backend RPCs raise messages shaped `CODE: pesan`; anything else is
/// reduced to a generic message so internal details never reach the UI (PRD 11).
class AppFailure implements Exception {
  const AppFailure(this.code, this.message);

  final String code;
  final String message;

  static final _coded = RegExp(r'^([A-Z_]+): (.+)$', dotAll: true);

  factory AppFailure.from(Object error) {
    if (error is AppFailure) return error;
    if (error is PostgrestException) {
      final match = _coded.firstMatch(error.message);
      if (match != null) return AppFailure(match.group(1)!, match.group(2)!);
      if (error.code == '42501') return const AppFailure('FORBIDDEN', 'Anda tidak memiliki akses.');
      if (error.code == 'PGRST301' || error.code == '401') return sessionExpired;
      return unknown;
    }
    if (error is FunctionException) {
      final details = error.details;
      final match = details is Map ? _coded.firstMatch('${details['error']}') : null;
      if (match != null) return AppFailure(match.group(1)!, match.group(2)!);
      return error.status == 401 ? sessionExpired : unknown;
    }
    if (error is AuthException) {
      if (error.code == 'invalid_credentials') {
        return const AppFailure('AUTH', 'Email atau kata sandi salah.');
      }
      return const AppFailure('AUTH', 'Gagal masuk. Periksa data Anda dan coba lagi.');
    }
    final text = error.toString();
    if (text.contains('SocketException') || text.contains('ClientException')) {
      return const AppFailure('NETWORK', 'Tidak dapat terhubung ke server. Periksa koneksi internet.');
    }
    return unknown;
  }

  static const unknown = AppFailure('UNKNOWN', 'Terjadi kesalahan. Silakan coba lagi.');
  static const sessionExpired = AppFailure('SESSION_EXPIRED', 'Sesi login berakhir. Silakan masuk kembali.');

  @override
  String toString() => message;
}
