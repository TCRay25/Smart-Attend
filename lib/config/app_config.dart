class AppConfig {
  static const String appName = 'Smart Attend';
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );
  static const String institutionName = String.fromEnvironment(
    'INSTITUTION_NAME',
    defaultValue: 'Smart Attend University',
  );
  static const String institutionShortName = String.fromEnvironment(
    'INSTITUTION_SHORT_NAME',
    defaultValue: 'Smart Attend',
  );
  static const String timezone = String.fromEnvironment(
    'INSTITUTION_TIMEZONE',
    defaultValue: 'Asia/Dhaka',
  );
  static const String androidPackageName = String.fromEnvironment(
    'ANDROID_PACKAGE_NAME',
    defaultValue: 'com.example.gstu_attendence',
  );
  static const int playIntegrityCloudProjectNumber = int.fromEnvironment(
    'PLAY_INTEGRITY_CLOUD_PROJECT_NUMBER',
    defaultValue: 0,
  );

  static const int offlineGraceSeconds = 300;
  static const int attendanceThreshold = 75;
  static const int maxSessionHours = 3;
  static const double defaultMinConfidenceScore = 0.65;
  static const int defaultRssiToleranceDb = 12;

  static const bool _forceDemo = bool.fromEnvironment('DEMO_MODE');

  static bool get hasSupabase =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static bool get demoMode => _forceDemo || !hasSupabase;

  static bool get hasPlayIntegrity => playIntegrityCloudProjectNumber > 0;

  /// Returns UTC [start, end) bounds for "today" in the configured institution
  /// timezone (defaults to Asia/Dhaka = UTC+06:00).
  static ({DateTime startUtc, DateTime endUtc}) institutionTodayBoundsUtc([
    DateTime? nowUtc,
  ]) {
    final offset = _timezoneOffset(timezone);
    final utcNow = (nowUtc ?? DateTime.now()).toUtc();
    final instNow = utcNow.add(offset);
    final instStart = DateTime.utc(instNow.year, instNow.month, instNow.day);
    final startUtc = instStart.subtract(offset);
    return (startUtc: startUtc, endUtc: startUtc.add(const Duration(days: 1)));
  }

  static Duration _timezoneOffset(String tz) {
    switch (tz.trim().toLowerCase()) {
      case 'asia/dhaka':
        return const Duration(hours: 6);
      case 'utc':
      case 'etc/utc':
        return Duration.zero;
      default:
        return DateTime.now().timeZoneOffset;
    }
  }
}
