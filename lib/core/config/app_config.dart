/// Runtime application configuration loaded strictly from `--dart-define`.
///
/// Secrets and `service_role` keys must NEVER be stored here or in the repo.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
  });

  /// Loads configuration from compile-time `--dart-define` arguments.
  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  }

  final String supabaseUrl;
  final String supabaseAnonKey;

  bool get hasValidUrl {
    final uri = Uri.tryParse(supabaseUrl.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  bool get isValid => hasValidUrl && supabaseAnonKey.trim().isNotEmpty;

  /// Fails loudly when required runtime configuration is missing or invalid.
  void validate() {
    if (!hasValidUrl) {
      throw const AppConfigurationException(
        'SUPABASE_URL belum diatur atau tidak valid. '
        'Jalankan aplikasi dengan --dart-define=SUPABASE_URL=... '
        'dan --dart-define=SUPABASE_ANON_KEY=...',
      );
    }
    if (supabaseAnonKey.trim().isEmpty) {
      throw const AppConfigurationException(
        'SUPABASE_ANON_KEY belum diatur. '
        'Gunakan anon/publishable key melalui --dart-define=SUPABASE_ANON_KEY=...',
      );
    }
  }
}

class AppConfigurationException implements Exception {
  const AppConfigurationException(this.message);

  final String message;

  @override
  String toString() => 'AppConfigurationException: $message';
}
