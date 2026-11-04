import 'package:flutter_test/flutter_test.dart';
import 'package:spark/core/app_failure.dart';
import 'package:spark/features/accounts/accounts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('create-user errors keep their coded message', () {
    final f = AppFailure.from(
      const FunctionException(status: 409, details: {'error': 'CONFLICT: Email sudah terdaftar.'}),
    );
    expect(f.code, 'CONFLICT');
    expect(f.message, 'Email sudah terdaftar.');
    expect(AppFailure.from(const FunctionException(status: 401)), AppFailure.sessionExpired);
    expect(AppFailure.from(const FunctionException(status: 500, details: 'boom')), AppFailure.unknown);
  });

  test('Account.fromJson detects super admins', () {
    Account parse(List<String> roles) => Account.fromJson({
      'id': 'u',
      'full_name': 'Budi',
      'is_active': true,
      'user_roles': [
        for (final r in roles) {'role': r},
      ],
    });
    expect(parse(['employee']).isAdmin, isFalse);
    expect(parse(['employee', 'super_admin']).isAdmin, isTrue);
  });
}
