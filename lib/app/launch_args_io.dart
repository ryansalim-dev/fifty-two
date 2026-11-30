import 'dart:io';

/// Launch options on iOS/Android: build-time defines
/// (`--dart-define=SCENE=title`), environment variables where the platform
/// passes them through, or a `launch.txt` of `key=value` lines in the app's
/// temp folder. The file is how the screenshot script picks a scene without a
/// rebuild: on a simulator, write it to
/// `$(xcrun simctl get_app_container <sim> <bundle> data)/tmp/launch.txt`.
Map<String, String> launchArgs() {
  const defines = {
    'scene': String.fromEnvironment('SCENE'),
    'date': String.fromEnvironment('DATE'),
    'seed': String.fromEnvironment('SEED'),
    'rule': String.fromEnvironment('RULE'),
  };
  final env = Platform.environment;
  final out = {
    for (final e in defines.entries)
      if (e.value.isNotEmpty) e.key: e.value else if (env[e.key.toUpperCase()] case final String v) e.key: v,
  };
  try {
    final f = File('${Directory.systemTemp.path}/launch.txt');
    if (f.existsSync()) {
      for (final line in f.readAsLinesSync()) {
        final i = line.indexOf('=');
        if (i > 0) out[line.substring(0, i).trim()] = line.substring(i + 1).trim();
      }
    }
  } catch (_) {}
  return out;
}
