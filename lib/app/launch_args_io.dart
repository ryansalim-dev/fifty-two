import 'dart:io';

/// Launch options on iOS/Android: build-time defines
/// (`--dart-define=SCENE=title`, used for the README screenshots) or, where
/// the platform passes them through, environment variables.
Map<String, String> launchArgs() {
  const defines = {
    'scene': String.fromEnvironment('SCENE'),
    'date': String.fromEnvironment('DATE'),
    'seed': String.fromEnvironment('SEED'),
    'rule': String.fromEnvironment('RULE'),
  };
  final env = Platform.environment;
  return {
    for (final e in defines.entries)
      if (e.value.isNotEmpty) e.key: e.value else if (env[e.key.toUpperCase()] case final String v) e.key: v,
  };
}
