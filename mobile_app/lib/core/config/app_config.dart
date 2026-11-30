/// Build-time configuration, passed with `--dart-define`.
///
/// Examples:
///   flutter run --dart-define=USE_MOCK_API=true
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.5:8000
class AppConfig {
  const AppConfig._();

  /// Backend address WITHOUT the trailing `/api`.
  /// `10.0.2.2` is how the Android emulator reaches your PC's localhost.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  /// DEMO MODE. When true the app never talks to a server: it uses the
  /// in-memory sample data in `*_mock_*` files and shows a "DEMO" banner.
  /// Nothing entered in demo mode is saved anywhere.
  static const bool useMockApi = bool.fromEnvironment('USE_MOCK_API');

  static const String appVersion = '0.2.0 (Phase 2)';
}
