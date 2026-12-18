import 'package:package_info_plus/package_info_plus.dart';

/// The installed app version: the single source for the profile screen and
/// the HTTP `User-Agent`.
class AppVersion {
  const AppVersion({required this.name, required this.build});

  /// Version name, e.g. `0.2.0`.
  final String name;

  /// Build number (Android versionCode), e.g. `2`.
  final String build;

  String get userAgent => 'stockgame/$name';
}

Future<AppVersion> loadAppVersion() async {
  final info = await PackageInfo.fromPlatform();
  return AppVersion(name: info.version, build: info.buildNumber);
}
