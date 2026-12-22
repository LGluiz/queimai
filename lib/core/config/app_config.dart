import 'package:flutter/foundation.dart';

/// Central release/development feature flags separating developer tooling from
/// the clean store product experience.
abstract final class AppConfig {
  /// Enables the developer FTMS + HR simulator inside Settings (`ConectarScreen`)
  /// during debug builds. Automatically **disabled** in Release/Profile builds.
  ///
  /// Override with: `--dart-define=ENABLE_DEV_SIMULATOR=false`
  static const bool _devSimulatorFlag = bool.fromEnvironment(
    'ENABLE_DEV_SIMULATOR',
    defaultValue: true,
  );

  /// Keeps quick simulator shortcut buttons hidden on Home / Activities so the
  /// app always looks like the real store product.
  ///
  /// Override with: `--dart-define=SHOW_SIMULATOR_SHORTCUTS=true`
  static const bool _simulatorShortcutsFlag = bool.fromEnvironment(
    'SHOW_SIMULATOR_SHORTCUTS',
    defaultValue: false,
  );

  /// Optional test overrides.
  static bool? debugOverrideDevSimulator;
  static bool? debugOverrideSimulatorShortcuts;

  /// True only in debug builds (always false in release builds for the store).
  static bool get isDevSimulatorAvailable =>
      debugOverrideDevSimulator ?? (kDebugMode && _devSimulatorFlag);

  /// False by default everywhere so main screens stay 100% store-ready.
  static bool get showSimulatorShortcuts =>
      debugOverrideSimulatorShortcuts ??
      (isDevSimulatorAvailable && _simulatorShortcutsFlag);
}
