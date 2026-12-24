// Copyright (C) 2026 David Neurieder
// SPDX-License-Identifier: AGPL-3.0-or-later

/// [`EngineService`] backed by the Rust engine over FFI (M9).
///
/// Mirrors `rust/gps-engine/src/capi.rs` on the Dart side: every method
/// encodes the request into the documented little-endian buffer, calls the
/// C API, and decodes the response back into domain models. All methods are
/// deterministic and synchronous at the call site (the interface's `Future`
/// return is a cheap `Future.sync` wrapper).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'engine_service.dart';
import 'gps_ffi.dart';
import '../core/units.dart';
import 'models.dart';

/// A `EngineService` that delegates geometry to the native Rust engine.
final class RustEngineService implements EngineService {
  RustEngineService(this._ffi);

  /// Loads and wraps the shared library found at [libraryPath].
  ///
  /// Rejects libraries whose C ABI version does not match
  /// [kGpsCapiAbiVersion] before any request is encoded against them.
  factory RustEngineService.open(String libraryPath) {
    final ffi = GpsEngineFfi.open(libraryPath);
    final abi = ffi.abiVersion;
    if (abi != kGpsCapiAbiVersion) {
      throw ArgumentError(
        'Incompatible Rust engine C ABI in $libraryPath: '
        'expected $kGpsCapiAbiVersion, got $abi.',
      );
    }
    return RustEngineService(ffi);
  }

  final GpsEngineFfi _ffi;

  String get version => _ffi.version;

  @override
  String get engineDescription => 'rust v$version';

  @override
  Future<ProcessedTrack> processTrack({
    required String id,
    required List<TrackPoint> points,
  }) async {
    final req = _W()
      ..str(id)
      ..points(points);
    final r = _R(_ffi.processTrack(req.takeBytes()));
    return ProcessedTrack(
      id: id,
      inputPoints: r.u32(),
      outputPoints: r.u32(),
      originalDistance: Distance.meters(r.f64()),
      processedDistance: Distance.meters(r.f64()),
      duration: Elapsed.seconds(r.f64()),
      movingTime: Elapsed.seconds(r.f64()),
    );
  }

  @override
  Future<RouteMatchResult> matchRoutes({
    required List<TrackPoint> a,
    required List<TrackPoint> b,
  }) async {
    final req = _W()
      ..points(a)
      ..points(b);
    final r = _R(_ffi.matchRoutes(req.takeBytes()));
    return RouteMatchResult(
      score: MatchScore(
        startDistance: Distance.meters(r.f64()),
        endDistance: Distance.meters(r.f64()),
        distanceRatio: r.f64(),
        spatialOverlap: r.f64(),
        directionSimilarity: r.f64(),
        overallScore: r.f64(),
      ),
      sameRoute: r.u8() == 1,
    );
  }

  @override
  Future<List<RouteSegmentComparison>> compareRouteSegments({
    required List<Attempt> attempts,
    required double segmentDistanceMeters,
    required double routeDistanceMeters,
  }) async {
    final req = _W()
      ..f64(routeDistanceMeters)
      ..f64(segmentDistanceMeters)
      ..u32(attempts.length);
    for (final a in attempts) {
      req.attempt(a.samples);
    }
    final r = _R(_ffi.compareRouteSegments(req.takeBytes()));
    final count = r.u32();
    final result = <RouteSegmentComparison>[];
    for (var i = 0; i < count; i++) {
      final index = r.u32();
      final start = r.f64();
      final end = r.f64();
      final attemptCount = r.u32();
      final segments = <RouteSegment>[];
      for (var j = 0; j < attemptCount; j++) {
        segments.add(
          RouteSegment(
            index: index,
            startDistanceM: start,
            endDistanceM: end,
            durationSeconds: r.f64(),
            averageSpeedMps: r.f64(),
            complete: r.u8() == 1,
          ),
        );
      }
      result.add(
        RouteSegmentComparison(
          index: index,
          startDistanceM: start,
          endDistanceM: end,
          segments: segments,
          minSpeedMps: r.f64(),
          maxSpeedMps: r.f64(),
          meanSpeedMps: r.f64(),
          speedSpreadMps: r.f64(),
        ),
      );
    }
    return result;
  }

  @override
  Future<Attempt> createAttempt({
    required String activityId,
    required String routeId,
    required List<TrackPoint> points,
    required List<GeoPoint> routeGeometry,
    bool movingTime = false,
  }) async {
    final req = _W()
      ..str(activityId)
      ..str(routeId)
      ..points(points)
      ..coordinates(routeGeometry)
      ..u8(movingTime ? 1 : 0);
    final r = _R(_ffi.createAttempt(req.takeBytes()));
    return Attempt(
      activityId: activityId,
      routeId: routeId,
      elapsed: Elapsed.seconds(r.f64()),
      samples: r.attemptSamples(),
    );
  }

  @override
  Future<({double lengthMeters, double durationSeconds})> routeInfo({
    required List<TrackPoint> points,
  }) async {
    final req = _W()..points(points);
    final r = _R(_ffi.routeInfo(req.takeBytes()));
    return (lengthMeters: r.f64(), durationSeconds: r.f64());
  }

  @override
  Future<TrackAnalytics> analyzeTrack({
    required List<TrackPoint> points,
  }) async {
    final req = _W()..points(points);
    final bytes = _ffi.analyzeTrack(req.takeBytes());
    final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final quality = json['quality'] as Map<String, dynamic>;
    final paceSamples = (json['pace_samples'] as List<dynamic>? ?? [])
        .map((e) {
          final m = e as Map<String, dynamic>;
          return (distanceMeters: (m['distance_m'] as num).toDouble(),
              paceMsPerKm: (m['pace_ms_per_km'] as num).toInt());
        })
        .toList(growable: false);
    final smoothedPaceSamples = (json['smoothed_pace_samples'] as List<dynamic>? ?? [])
        .map((e) {
          final m = e as Map<String, dynamic>;
          return (distanceMeters: (m['distance_m'] as num).toDouble(),
              paceMsPerKm: (m['pace_ms_per_km'] as num).toInt());
        })
        .toList(growable: false);
    final elevSamples = _elevationSamples(json['elevation_samples'], 'elevation_m');
    final elevGainSamples =
        _elevationSamples(json['elevation_gain_samples'], 'gain_m');
    final elevLossSamples =
        _elevationSamples(json['elevation_loss_samples'], 'loss_m');
    return TrackAnalytics(
      distanceMeters: (json['distance_m'] as num).toDouble(),
      elapsedTimeMs: (json['elapsed_time_ms'] as num).toInt(),
      movingTimeMs: (json['moving_time_ms'] as num).toInt(),
      pausedTimeMs: (json['paused_time_ms'] as num).toInt(),
      stoppedTimeMs: (json['stopped_time_ms'] as num).toInt(),
      averagePaceMsPerKm: json['average_pace_ms_per_km'] as int?,
      averageSpeedMps: (json['average_speed_mps'] as num?)?.toDouble(),
      movingSpeedMps: (json['moving_speed_mps'] as num?)?.toDouble(),
      maxSpeedMps: (json['max_speed_mps'] as num?)?.toDouble(),
      bestPaceMsPerKm: json['best_pace_ms_per_km'] as int?,
      rollingBestPaceMsPerKm: json['rolling_best_pace_ms_per_km'] as int?,
      smoothedBestPaceMsPerKm: json['smoothed_best_pace_ms_per_km'] as int?,
      elevationGainMeters: (json['elevation_gain_m'] as num?)?.toDouble(),
      elevationLossMeters: (json['elevation_loss_m'] as num?)?.toDouble(),
      robustElevationGainMeters:
          (json['robust_elevation_gain_m'] as num?)?.toDouble(),
      robustElevationLossMeters:
          (json['robust_elevation_loss_m'] as num?)?.toDouble(),
      elevationMinMeters: (json['elevation_min_m'] as num?)?.toDouble(),
      elevationMaxMeters: (json['elevation_max_m'] as num?)?.toDouble(),
      paceSamples: paceSamples,
      smoothedPaceSamples: smoothedPaceSamples,
      elevationSamples: elevSamples,
      elevationGainSamples: elevGainSamples,
      elevationLossSamples: elevLossSamples,
      quality: TrackAnalyticsQuality(
        acceptedSamples: (quality['accepted_samples'] as num).toInt(),
        rejectedSamples: (quality['rejected_samples'] as num).toInt(),
        coverageRatio: (quality['coverage_ratio'] as num).toDouble(),
        gpsGapCount: (quality['gps_gap_count'] as num).toInt(),
        hasSufficientDistance: quality['has_sufficient_distance'] as bool,
        hasElevationData: quality['has_elevation_data'] as bool,
      ),
    );
  }

  @override
  Future<RouteStats> computeRouteStats({
    required Route route,
    required List<Activity> attempts,
  }) async {
    final req = _W();
    final pb = route.personalBest;
    req.i64(pb == null ? -1 : (pb.seconds * 1000).round());
    req.u32(route.attemptCount);
    req.u32(attempts.length);
    for (final a in attempts) {
      req.i64(a.startedAt.millisecondsSinceEpoch);
      req.f64(a.duration?.seconds ?? 0.0);
      req.f64(a.distance?.meters ?? double.nan);
    }
    final bytes = _ffi.routeStats(req.takeBytes());
    final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    Elapsed? el(dynamic v) =>
        v == null ? null : Elapsed.seconds((v as num).toDouble());
    return RouteStats(
      pb: el(json['pb_seconds']),
      average: el(json['average_seconds']),
      median: el(json['median_seconds']),
      last: el(json['last_seconds']),
      runs: (json['runs'] as num).toInt(),
      eligibleAttemptCount:
          (json['eligible_attempt_count'] as num?)?.toInt() ?? 0,
      timeBasis: json['time_basis'] as String? ?? 'duration',
      fastest: el(json['fastest_seconds']),
      slowest: el(json['slowest_seconds']),
      stdDev: el(json['std_dev_seconds']),
      range: el(json['range_seconds']),
      trendSecondsPerRun: (json['trend_seconds_per_run'] as num?)?.toDouble(),
      recentAverage: el(json['recent_average_seconds']),
      verdict: json['verdict'] as String?,
      totalDistanceMeters:
          (json['total_distance_meters'] as num?)?.toDouble() ?? 0.0,
      totalTimeSeconds: (json['total_time_seconds'] as num?)?.toDouble() ?? 0.0,
      averagePaceSecondsPerKm:
          (json['average_pace_seconds_per_km'] as num?)?.toDouble(),
      bestPaceSecondsPerKm:
          (json['best_pace_seconds_per_km'] as num?)?.toDouble(),
      improvementSeconds: (json['improvement_seconds'] as num?)?.toDouble(),
    );
  }
  @override
  Future<List<RouteProgressionEvent>> computeRouteProgression({
    required Route route,
    required List<Activity> attempts,
  }) async {
    final seed = route.isExample ? null : route.personalBest;
    final req = _W();
    req.i64(seed == null ? -1 : (seed.seconds * 1000).round());
    req.u32(attempts.length);
    for (final a in attempts) {
      req.i64(a.startedAt.millisecondsSinceEpoch);
      req.f64(a.duration?.seconds ?? 0.0);
    }
    final r = _R(_ffi.routeProgression(req.takeBytes()));
    final count = r.u32();
    final events = <RouteProgressionEvent>[];
    for (var i = 0; i < count; i++) {
      final index = r.u32();
      final hasPrev = r.u8() == 1;
      final prev = r.f64();
      if (index >= attempts.length) continue;
      events.add(
        RouteProgressionEvent(
          activity: attempts[index],
          previous: hasPrev ? Elapsed.seconds(prev) : null,
        ),
      );
    }
    return events;
  }

  @override
  Future<int?> computeRouteAttemptRank({
    required Route route,
    required List<Activity> attempts,
    required String activityId,
  }) async {
    var target = -1;
    for (var i = 0; i < attempts.length; i++) {
      if (attempts[i].id == activityId) {
        target = i;
        break;
      }
    }
    if (target < 0) return null;
    final req = _W();
    req.u32(target);
    req.u32(attempts.length);
    for (final a in attempts) {
      req.i64(a.startedAt.millisecondsSinceEpoch);
      req.f64(a.duration?.seconds ?? 0.0);
    }
    final r = _R(_ffi.routeRank(req.takeBytes()));
    final hasRank = r.u8() == 1;
    final rank = r.u32();
    return hasRank ? rank : null;
  }

  @override
  Future<PaceAnalysis> computePaceAnalysis({
    required Activity activity,
    required Route route,
    required double trackMeters,
  }) async {
    final pb = route.personalBest;
    final req = _W();
    req.i64(pb == null ? -1 : (pb.seconds * 1000).round());
    req.f64(route.distance.meters);
    final geometry = route.geometry;
    if (geometry.isNotEmpty) {
      req.u8(1);
      req.f64(geometry.first.latitude);
      req.f64(geometry.first.longitude);
    } else {
      req.u8(0);
    }
    req.f64(trackMeters);
    req.points(activity.track ?? const <TrackPoint>[]);

    final json = jsonDecode(utf8.decode(_ffi.paceAnalysis(req.takeBytes())))
        as Map<String, dynamic>;
    final splits = <SplitDelta>[
      for (final s in json['splits'] as List)
        SplitDelta(
          kilometer: ((s as Map<String, dynamic>)['kilometer'] as num).toInt(),
          elapsedSeconds: (s['elapsed_seconds'] as num).toDouble(),
          deltaSeconds: (s['delta_seconds'] as num).toDouble(),
        ),
    ];
    final gapCurve = <GapPoint>[
      for (final p in json['gap_curve'] as List)
        GapPoint(
          distanceMeters:
              ((p as Map<String, dynamic>)['distance_meters'] as num)
                  .toDouble(),
          aheadSeconds: (p['ahead_seconds'] as num).toDouble(),
        ),
    ];
    return PaceAnalysis(splits: splits, gapCurve: gapCurve);
  }

  @override
  Future<LiveRunHandle> createLiveRun({
    List<GeoPoint>? route,
    List<AttemptSample>? ghostSamples,
  }) async {
    final req = _W();
    if (route != null) {
      req.u8(1);
      req.coordinates(route);
    } else {
      req.u8(0);
    }
    if (ghostSamples != null) {
      req.u8(1);
      req.attempt(ghostSamples);
    } else {
      req.u8(0);
    }
    final r = _R(_ffi.liveNew(req.takeBytes()));
    return _RustLiveRun(_ffi, r.u64());
  }

  @override
  Future<ReplayHandle> createReplay({
    required List<GpsFix> fixes,
    List<GeoPoint>? routeGeometry,
    List<AttemptSample>? ghostSamples,
  }) async {
    final req = _W();
    req.fixes(fixes);
    if (routeGeometry != null) {
      req.u8(1);
      req.coordinates(routeGeometry);
    } else {
      req.u8(0);
    }
    if (ghostSamples != null) {
      req.u8(1);
      req.attempt(ghostSamples);
    } else {
      req.u8(0);
    }
    final r = _R(_ffi.replayNew(req.takeBytes()));
    return _RustReplayRun(_ffi, r.u64());
  }

  @override
  GhostState ghostStateAt({
    required Ghost ghost,
    required Attempt current,
    required Distance distance,
  }) {
    final req = _W()
      ..attempt(ghost.samples)
      ..attempt(current.samples)
      ..f64(distance.meters);
    final r = _R(_ffi.ghostStateAt(req.takeBytes()));
    return GhostState(
      distance: Distance.meters(r.f64()),
      timeDifference: Elapsed.seconds(r.f64()),
      ahead: r.u8() == 1,
    );
  }

  @override
  GhostState liveGhostGap({
    required Ghost ghost,
    required double distanceM,
    required double movingSeconds,
    required double loopLengthM,
  }) {
    final req = _W()
      ..attempt(ghost.samples)
      ..f64(distanceM)
      ..f64(movingSeconds)
      ..f64(loopLengthM);
    final r = _R(_ffi.liveGhostGap(req.takeBytes()));
    return GhostState(
      distance: Distance.meters(r.f64()),
      timeDifference: Elapsed.seconds(r.f64()),
      ahead: r.u8() == 1,
    );
  }

  @override
  List<TrackPoint> generateRecording({
    double noiseMeters = 2.0,
    double speedMetersPerSecond = 2.5,
    double sampleEverySeconds = 1.0,
  }) {
    final req = _W()
      ..coordinates(_recordingGeometry)
      ..f64(speedMetersPerSecond)
      ..f64(sampleEverySeconds)
      ..f64(noiseMeters);
    final r = _R(_ffi.generateRecording(req.takeBytes()));
    return r.points();
  }
}

/// The demo loop the host-side generator walks, mirroring
/// `FakeEngineService.riverLoop` so fake and Rust engines produce matching
/// deterministic fixtures. This is the engine's test geometry — the app
/// catalog starts empty and is user-built only.
/// A stateful live recorder backed by the Rust engine's opaque handle.
class _RustLiveRun implements LiveRunHandle {
  _RustLiveRun(this._ffi, this._handle);

  final GpsEngineFfi _ffi;
  int _handle;
  bool _disposed = false;

  void _check() {
    if (_disposed) {
      throw StateError('LiveRunHandle used after dispose');
    }
  }

  @override
  void push(GpsFix fix) {
    _check();
    final req = _W()
      ..u64(_handle)
      ..fix(fix);
    _ffi.livePush(req.takeBytes());
  }

  @override
  void pause() {
    _check();
    _ffi.livePause((_W()..u64(_handle)).takeBytes());
  }

  @override
  void resume() {
    _check();
    _ffi.liveResume((_W()..u64(_handle)).takeBytes());
  }

  @override
  void finish() {
    _check();
    _ffi.liveFinish((_W()..u64(_handle)).takeBytes());
  }

  @override
  void seed({required double distanceMeters, required double movingSeconds}) {
    _check();
    final req = _W()
      ..u64(_handle)
      ..f64(distanceMeters)
      ..f64(movingSeconds);
    _ffi.liveSeed(req.takeBytes());
  }

  @override
  void setGhost(List<AttemptSample>? samples) {
    _check();
    final req = _W()..u64(_handle);
    if (samples != null) {
      req.u8(1);
      req.attempt(samples);
    } else {
      req.u8(0);
    }
    _ffi.liveSetGhost(req.takeBytes());
  }

  @override
  LiveEngineSnapshot snapshot() {
    _check();
    final r = _R(_ffi.liveSnapshot((_W()..u64(_handle)).takeBytes()));
    final distanceMeters = r.f64();
    final movingSeconds = r.f64();
    final paceMps = r.f64();
    final routeProgress = r.f64();
    final hasOff = r.u8() == 1;
    final off = r.f64();
    final hasAcc = r.u8() == 1;
    final acc = r.f64();
    final hasPos = r.u8() == 1;
    final lat = r.f64();
    final lon = r.f64();
    final hasGhost = r.u8() == 1;
    final gDistance = r.f64();
    final gDiff = r.f64();
    final gAhead = r.u8() == 1;
    final gSpatial = r.f64();
    final gConf = r.f64();
    final matchStatus = r.u8();
    final matchConfidence = r.f64();
    // Appended ghost evidence (v2+). Order must match the Rust C API writer in
    // capi.rs::live_snapshot / write_replay_snapshot:
    //   1. ghost match status (u8)
    //   2. ghost match confidence (f64)
    //   3. has-position-confidence flag (u8) + value (f64) when present
    //   4. reliable flag (u8)
    // An older native library (v1) omits all five bytes, so hasMore is false
    // and the defaults below are used.
    final ghostMatchStatus = r.hasMore ? r.u8() : LiveMatchStatusCode.none;
    final ghostMatchConfidence = r.hasMore ? r.f64() : 0.0;
    final hasGhostPositionConfidence = r.hasMore && r.u8() == 1;
    final ghostPositionConfidence =
        hasGhostPositionConfidence && r.hasMore ? r.f64() : null;
    final ghostReliable = r.hasMore ? r.u8() == 1 : true;
    return LiveEngineSnapshot(
      distanceMeters: distanceMeters,
      movingSeconds: movingSeconds,
      paceMps: paceMps,
      routeProgress: routeProgress,
      offRouteMeters: hasOff ? off : null,
      accuracyMeters: hasAcc ? acc : null,
      position: hasPos ? GeoPoint(latitude: lat, longitude: lon) : null,
      ghost: hasGhost
          ? LiveGhostSnapshot(
              distanceMeters: gDistance,
              timeDifferenceSeconds: gDiff,
              ahead: gAhead,
              spatialGapMeters: gSpatial,
              confidence: gConf,
              matchStatus: ghostMatchStatus,
              matchConfidence: ghostMatchConfidence,
              positionConfidence: ghostPositionConfidence,
              reliable: ghostReliable,
            )
          : null,
      matchStatus: matchStatus,
      matchConfidence: matchConfidence,
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ffi.liveFree(_handle);
    _handle = 0;
  }
}

class _RustReplayRun implements ReplayHandle {
  _RustReplayRun(this._ffi, this._handle);

  final GpsEngineFfi _ffi;
  int _handle;
  bool _disposed = false;

  void _check() {
    if (_disposed) {
      throw StateError('replay handle used after dispose');
    }
  }

  @override
  void play() {
    _check();
    _ffi.replayPlay((_W()..u64(_handle)).takeBytes());
  }

  @override
  void pause() {
    _check();
    _ffi.replayPause((_W()..u64(_handle)).takeBytes());
  }

  @override
  void seek(double elapsedSeconds) {
    _check();
    final req = _W()
      ..u64(_handle)
      ..f64(elapsedSeconds);
    _ffi.replaySeek(req.takeBytes());
  }

  @override
  void setSpeed(double speed) {
    _check();
    final req = _W()
      ..u64(_handle)
      ..f64(speed);
    _ffi.replaySetSpeed(req.takeBytes());
  }

  ReplaySnapshot _readSnapshot(Uint8List bytes) {
    final r = _R(bytes);
    final elapsed = r.f64();
    final total = r.f64();
    final stateCode = r.u8();
    final speed = r.f64();
    final applied = r.u32();
    final totalFixes = r.u32();
    final hasPos = r.u8() == 1;
    final lat = r.f64();
    final lon = r.f64();
    final hasAcc = r.u8() == 1;
    final acc = r.f64();
    final distance = r.f64();
    final moving = r.f64();
    final pace = r.f64();
    final routeProgress = r.f64();
    final reversed = r.u8() == 1;
    final hasOff = r.u8() == 1;
    final off = r.f64();
    final hasGhost = r.u8() == 1;
    final gDistance = r.f64();
    final gDiff = r.f64();
    final gAhead = r.u8() == 1;
    final gSpatial = r.f64();
    final gConf = r.f64();
    final matchStatus = r.u8();
    final matchConfidence = r.f64();
    // Appended ghost evidence (v2+). See capi.rs::write_replay_snapshot.
    // Order: ghost match status (u8), match confidence (f64),
    // position-confidence presence (u8) + value (f64), reliable flag (u8).
    final ghostMatchStatus = r.hasMore ? r.u8() : matchStatus;
    final ghostMatchConfidence = r.hasMore ? r.f64() : matchConfidence;
    final hasGhostPositionConfidence = r.hasMore && r.u8() == 1;
    final ghostPositionConfidence =
        hasGhostPositionConfidence && r.hasMore ? r.f64() : null;
    final ghostReliable = r.hasMore ? r.u8() == 1 : true;
    final state = switch (stateCode) {
      0 => ReplayState.playing,
      2 => ReplayState.finished,
      _ => ReplayState.paused,
    };
    return ReplaySnapshot(
      elapsedSeconds: elapsed,
      totalSeconds: total,
      state: state,
      speed: speed,
      appliedFixes: applied,
      totalFixes: totalFixes,
      position: hasPos ? GeoPoint(latitude: lat, longitude: lon) : null,
      accuracyMeters: hasAcc ? acc : null,
      distanceMeters: distance,
      movingSeconds: moving,
      paceMps: pace,
      routeProgress: routeProgress,
      reversed: reversed,
      offRouteMeters: hasOff ? off : null,
      ghost: hasGhost
          ? LiveGhostSnapshot(
              distanceMeters: gDistance,
              timeDifferenceSeconds: gDiff,
              ahead: gAhead,
              spatialGapMeters: gSpatial,
              confidence: gConf,
              matchStatus: ghostMatchStatus,
              matchConfidence: ghostMatchConfidence,
              positionConfidence: ghostPositionConfidence,
              reliable: ghostReliable,
            )
          : null,
      matchStatus: matchStatus,
      matchConfidence: matchConfidence,
    );
  }

  @override
  ReplaySnapshot advance(double deltaSeconds) {
    _check();
    final req = _W()
      ..u64(_handle)
      ..f64(deltaSeconds);
    return _readSnapshot(_ffi.replayAdvance(req.takeBytes()));
  }

  @override
  ReplaySnapshot snapshot() {
    _check();
    return _readSnapshot(_ffi.replaySnapshot((_W()..u64(_handle)).takeBytes()));
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ffi.replayFree(_handle);
    _handle = 0;
  }
}

final List<GeoPoint> _recordingGeometry = const [
  GeoPoint(latitude: 52.5050, longitude: 13.3600),
  GeoPoint(latitude: 52.5095, longitude: 13.3660),
  GeoPoint(latitude: 52.5105, longitude: 13.3760),
  GeoPoint(latitude: 52.5065, longitude: 13.3840),
  GeoPoint(latitude: 52.5000, longitude: 13.3820),
  GeoPoint(latitude: 52.4980, longitude: 13.3720),
  GeoPoint(latitude: 52.5000, longitude: 13.3620),
  GeoPoint(latitude: 52.5050, longitude: 13.3600),
];

/// Reads one engine sample series. Older engines omit the cumulative keys, so
/// a missing series stays empty instead of failing analysis.
List<({double distanceMeters, double elevationMeters})> _elevationSamples(
  Object? raw,
  String valueKey,
) =>
    (raw as List<dynamic>? ?? const <dynamic>[])
        .map((e) {
          final m = e as Map<String, dynamic>;
          return (
            distanceMeters: (m['distance_m'] as num).toDouble(),
            elevationMeters: (m[valueKey] as num).toDouble(),
          );
        })
        .toList(growable: false);

// ---------------------------------------------------------------------------
// Binary wire codec (mirror of capi.rs)
// ---------------------------------------------------------------------------

/// Request writer, little-endian.
class _W {
  final BytesBuilder _builder = BytesBuilder(copy: false);

  _W str(String value) {
    final bytes = utf8.encode(value);
    u32(bytes.length);
    _builder.add(bytes);
    return this;
  }

  _W u64(int value) => _add(value, 8);
  _W u32(int value) => _add(value, 4);
  _W i64(int value) => _add(value, 8);
  _W f64(double value) {
    _addFromBytes(ByteData(8)..setFloat64(0, value, Endian.little));
    return this;
  }

  _W u8(int value) {
    _builder.addByte(value & 0xff);
    return this;
  }

  _W _add(int value, int size) {
    final data = ByteData(size);
    if (size == 4) {
      data.setUint32(0, value, Endian.little);
    } else {
      data.setInt64(0, value, Endian.little);
    }
    _addFromBytes(data);
    return this;
  }

  void _addFromBytes(ByteData data) {
    _builder.add(data.buffer.asUint8List());
  }

  _W fix(GpsFix fix) {
    f64(fix.latitude);
    f64(fix.longitude);
    i64(fix.timestamp.millisecondsSinceEpoch);
    var mask = 0;
    if (fix.accuracyMeters != null) mask |= 0x01;
    if (fix.altitudeMeters != null) mask |= 0x02;
    if (fix.speedMetersPerSecond != null) mask |= 0x04;
    if (fix.bearingDegrees != null) mask |= 0x08;
    u8(mask);
    if (fix.accuracyMeters != null) f64(fix.accuracyMeters!);
    if (fix.altitudeMeters != null) f64(fix.altitudeMeters!);
    if (fix.speedMetersPerSecond != null) f64(fix.speedMetersPerSecond!);
    if (fix.bearingDegrees != null) f64(fix.bearingDegrees!);
    return this;
  }

  _W fixes(List<GpsFix> fixes) {
    u32(fixes.length);
    for (final f in fixes) {
      fix(f);
    }
    return this;
  }

  /// Per point: f64 lat, f64 lon, u8 hasAlt, [f64 altitude], i64 unix-ms.
  /// Keep this order in sync with `read_points` in the Rust C ABI.
  _W points(List<TrackPoint> points) {
    u32(points.length);
    for (final p in points) {
      f64(p.position.latitude);
      f64(p.position.longitude);
      final altitude = p.altitudeMeters;
      if (altitude == null) {
        u8(0);
      } else {
        u8(1);
        f64(altitude);
      }
      i64(p.timestamp.millisecondsSinceEpoch);
    }
    return this;
  }

  _W coordinates(List<GeoPoint> geometry) {
    u32(geometry.length);
    for (final p in geometry) {
      f64(p.latitude);
      f64(p.longitude);
    }
    return this;
  }

  _W attempt(List<AttemptSample> samples) {
    u32(samples.length);
    for (final s in samples) {
      f64(s.distance.meters);
      f64(s.elapsed.seconds);
    }
    return this;
  }

  Uint8List takeBytes() => _builder.takeBytes();
}

/// Response reader, little-endian, with bounds checks.
class _R {
  _R(this.data);

  final Uint8List data;
  int _pos = 0;

  /// Whether appended v2+ evidence is available. The v1 prefix is unchanged,
  /// so an older native library simply leaves these fields absent.
  bool get hasMore => _pos < data.length;

  void _ensure(int n) {
    if (_pos + n > data.length) {
      throw const FormatException('gps_engine: truncated response buffer');
    }
  }

  int u8() {
    _ensure(1);
    return data[_pos++];
  }

  int u64() => _rawI64(); // Dart int holds 64-bit on 64-bit platforms
  int u32() {
    _ensure(4);
    final v = ByteData.sublistView(
      data,
      _pos,
      _pos + 4,
    ).getUint32(0, Endian.little);
    _pos += 4;
    return v;
  }

  int _rawI64() {
    _ensure(8);
    final v = ByteData.sublistView(
      data,
      _pos,
      _pos + 8,
    ).getInt64(0, Endian.little);
    _pos += 8;
    return v;
  }

  double f64() {
    _ensure(8);
    final v = ByteData.sublistView(
      data,
      _pos,
      _pos + 8,
    ).getFloat64(0, Endian.little);
    _pos += 8;
    return v;
  }

  List<TrackPoint> points() {
    final n = u32();
    final result = <TrackPoint>[];
    for (var i = 0; i < n; i++) {
      final latitude = f64();
      final longitude = f64();
      final hasAlt = u8();
      final altitude = hasAlt == 1 ? f64() : null;
      final tsMs = _rawI64();
      result.add(
        TrackPoint(
          position: GeoPoint(latitude: latitude, longitude: longitude),
          altitudeMeters: altitude,
          timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs, isUtc: true),
        ),
      );
    }
    return result;
  }

  List<AttemptSample> attemptSamples() {
    final n = u32();
    final result = <AttemptSample>[];
    for (var i = 0; i < n; i++) {
      result.add(
        AttemptSample(
          distance: Distance.meters(f64()),
          elapsed: Elapsed.seconds(f64()),
        ),
      );
    }
    return result;
  }
}
