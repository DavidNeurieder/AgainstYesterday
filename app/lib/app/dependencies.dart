// Copyright (C) 2026 David Neurieder
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Dependency injection root for the app (§4, §6).
///
/// The rest of the app consumes `EngineService` — never raw FFI. The engine is
/// selected at build time from `USE_RUST_ENGINE`:
///
///  * not set — auto: the native Rust engine is used when its library loads,
///    otherwise the deterministic [FakeEngineService] (the dev/demo fallback);
///  * `true` — require the Rust engine; a missing library becomes a startup
///    error;
///  * `false` — always the fake.
///
/// On Android the bare name `libgps_engine.so` resolves to the ABI-appropriate
/// cdylib that `app/tool/build_rust_engine_android.sh` bundles into the APK. On
/// host workloads point the build at the library with
/// `--dart-define=GPS_ENGINE_LIB=/path/to/libgps_engine.so`.
///
/// The live GPS source follows `USE_DEVICE_GPS`: unset means the phone receiver
/// on Android (the build default), `false` the deterministic demo timeline, and
/// `true` the receiver on any platform.
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../engine/device_gps_source.dart';
import '../engine/engine_service.dart';
import '../engine/fake_engine.dart';
import '../engine/rust_engine_service.dart';

/// Raw `USE_RUST_ENGINE` — `''` (auto), `'true'` (require), `'false'` (fake).
const String _useRustEngine = String.fromEnvironment('USE_RUST_ENGINE');

/// Whether the developer diagnostics entry point is exposed (M15 Phase 10).
/// Build with `--dart-define=DEV_TOOLS=true` to enable on devices; tests
/// override [devToolsEnabledProvider] directly.
const bool devToolsEnabled = bool.fromEnvironment('DEV_TOOLS');

/// Gate for the diagnostics screen entry button.
final devToolsEnabledProvider = Provider<bool>((_) => devToolsEnabled);

/// The engine facade the whole app talks to (§6).
final engineServiceProvider = Provider<EngineService>((_) {
  if (_useRustEngine == 'false') {
    return FakeEngineService();
  }
  final libraryPath = const String.fromEnvironment('GPS_ENGINE_LIB');
  final candidates = libraryPath.isNotEmpty
      ? [libraryPath]
      // Android resolves the bare name through the APK's native library
      // namespace. Never search the working directory there: on a shipped
      // device that is an untrusted path.
      : Platform.isAndroid
      ? <String>['libgps_engine.so']
      : <String>[
          '../target/release/libgps_engine.so',
          'target/release/libgps_engine.so',
          'build/libgps_engine.so',
          'libgps_engine.so',
        ];
  for (final candidate in candidates) {
    try {
      return RustEngineService.open(candidate);
    } on ArgumentError {
      // Try the next candidate location.
    }
  }
  if (_useRustEngine == 'true') {
    throw ArgumentError(
      'USE_RUST_ENGINE=true is set but no Rust engine library could be loaded '
      '(searched: ${candidates.join(', ')}).',
    );
  }
  // No native library found — fall back to the deterministic demo engine.
  return FakeEngineService();
});

/// Raw `USE_DEVICE_GPS` — `'true'` forces the phone receiver, `'false'` forces
/// the deterministic demo timeline; unset means "the receiver on Android".
const String _useDeviceGps = String.fromEnvironment('USE_DEVICE_GPS');

/// Resolves the raw `USE_DEVICE_GPS` value into a source, so the default
/// policy is testable without a device.
///
/// Unset is device-first: a phone build records the real receiver. The Linux
/// desktop and host tests fall back to the deterministic demo timeline (there
/// is no receiver to read there), and the on-device demo integration suite
/// passes `USE_DEVICE_GPS=false` explicitly.
GpsSource? deviceGpsSourceFromDefine(String raw, {required bool isAndroid}) {
  return switch (raw) {
    'false' => null,
    'true' => const DeviceGpsSource(),
    _ => isAndroid ? const DeviceGpsSource() : null,
  };
}

/// The live GPS source, or `null` to keep the deterministic scenario timeline.
final deviceGpsProvider = Provider<GpsSource?>(
  (_) =>
      deviceGpsSourceFromDefine(_useDeviceGps, isAndroid: Platform.isAndroid),
);
