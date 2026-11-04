/// Build-time configuration, passed with `--dart-define-from-file=env/<env>.json`.
/// Only public values belong here: the publishable (or legacy anon) key is safe for clients, the
/// service-role / secret key is not.
class Env {
  static const appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'development');
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
