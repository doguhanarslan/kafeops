/// Temporary product name. The launcher label is set separately in
/// android/app/src/main/AndroidManifest.xml and ios/Runner/Info.plist.
const appName = 'KafeOps';

/// Override with --dart-define=API_URL=... The default is the development machine as seen from the Android emulator.
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:5204');
