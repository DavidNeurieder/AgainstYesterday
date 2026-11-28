// Copyright (C) 2026 David Neurieder
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Domain models — lightweight Dart representations of Rust engine concepts
/// (§5 of the app plan). Pure data plus small derived helpers; they never
/// contain algorithms that duplicate the Rust engine.
library;

import 'dart:math' as math;

import '../core/units.dart';

/// A geographic position in decimal degrees (WGS84).
class GeoPoint {
  const GeoPoint({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      (latitude - other.latitude).abs() < 1e-9 &&
      (longitude - other.longitude).abs() < 1e-9;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'GeoPoint($latitude, $longitude)';
}

/// One recorded GPS fix.
class TrackPoint {
  const TrackPoint({
    required this.position,
    this.altitudeMeters,
    required this.timestamp,
  });

  final GeoPoint position;
  final double? altitudeMeters;
  final DateTime timestamp;
}

/// One *raw* GPS observation (M15 Phase 12): the mobile receiver's direct
/// output, kept unprocessed so a later pipeline (or a re-run with new filters)
/// can replay the original signal instead of a derived track.
///
/// Richer than a [TrackPoint] — which is the *processed* form the engine
/// consumes — a fix carries the receiver's own accuracy/altitude/speed/bearing
/// estimates. Any of them may be `null` when the hardware did not report it;
/// the app must never invent a value to fill the gap.
class GpsFix {
  const GpsFix({
    required this.timestamp,
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.altitudeMeters,
    this.speedMetersPerSecond,
    this.bearingDegrees,
  });

  final DateTime timestamp;
  final double latitude;
  final double longitude;

  /// Horizontal accuracy (68% confidence radius) in meters, when reported.
  final double? accuracyMeters;
  final double? altitudeMeters;
  final double? speedMetersPerSecond;
  final double? bearingDegrees;
}

/// Cumulative sample on the route distance axis: how far, by what time.
class AttemptSample {
  const AttemptSample({required this.distance, required this.elapsed});

  final Distance distance;
  final Elapsed elapsed;
}

/// A canonical route the user can run again.
class Route {
  const Route({
    required this.id,
    required this.name,
    required this.distance,
    required this.geometry,
    this.elevations = const [],
    this.attemptCount = 0,
    this.personalBest,
    this.isExample = false,
  });

  final String id;
  final String name;
  final Distance distance;
  final List<GeoPoint> geometry;

  /// Elevation in meters aligned with [geometry], when the source reported it.
  /// Empty when unknown; a `null` entry means that one sample had no altitude.
  /// Horizontal matching and rendering ignore it — GPX export uses it so a
  /// saved course keeps the vertical shape it was recorded/imported with.
  final List<double?> elevations;
  final int attemptCount;
  final Elapsed? personalBest;

  /// Whether this route ships with the app as a bundled demonstration course.
  /// Example routes are read-only-ish (removable/restorable) and are excluded
  /// from personal statistics and history aggregates.
  final bool isExample;

  Route copyWith({
    String? id,
    String? name,
    Distance? distance,
    List<GeoPoint>? geometry,
    List<double?>? elevations,
    int? attemptCount,
    Elapsed? personalBest,
    bool? isExample,
  }) =>
      Route(
        id: id ?? this.id,
        name: name ?? this.name,
        distance: distance ?? this.distance,
        geometry: geometry ?? this.geometry,
        elevations: elevations ?? this.elevations,
        attemptCount: attemptCount ?? this.attemptCount,
        personalBest: personalBest ?? this.personalBest,
        isExample: isExample ?? this.isExample,
      );
}

/// A completed or in-progress recording.
class Activity {
  const Activity({
    required this.id,
    this.routeId,
    required this.startedAt,
    this.duration,
    this.clockElapsed,
    this.distance,
    this.performance,
    this.track,
    this.rawFixes,
    this.isExample = false,
  });

  final String id;
  final String? routeId;
  final DateTime startedAt;

  /// Motion-gated performance time. PBs, ghosts and route statistics compare
  /// this axis, so a stationary runner cannot manufacture a faster attempt.
  final Elapsed? duration;

  /// Total active wall-clock time of the recording, excluding explicit pauses.
  /// This is the run's "total time"; `duration` stays the performance basis.
  /// Older stored activities predate this field, so presentation falls back to
  /// [duration] through [totalElapsed].
  final Elapsed? clockElapsed;

  final Distance? distance;

  /// Provisional result caption (§43), e.g. `24:22 · 1st`.
  final String? performance;

  /// Processed fixes, persisted as a blob alongside the metadata (§27).
  final List<TrackPoint>? track;

  /// Raw GPS observations retained before processing (M15 Phase 12). Persisted
  /// additively so the complete source trace survives the recording lifecycle
  /// and can be exported/replayed later — not just the derived [track].
  final List<GpsFix>? rawFixes;

  /// Whether this activity is a bundled demonstration run rather than a real
  /// recording. Example activities are excluded from personal history and
  /// statistics.
  final bool isExample;

  /// The best available total-time value for this activity. Falls back to the
  /// stored performance duration for records written before [clockElapsed].
  Elapsed? get totalElapsed => clockElapsed ?? duration;
}

/// One attempt reduced to the route axis (GPS → distance ↔ elapsed time).
class Attempt {
  const Attempt({
    required this.activityId,
    required this.routeId,
    required this.elapsed,
    required this.samples,
  });

  final String activityId;
  final String routeId;
  final Elapsed elapsed;
  final List<AttemptSample> samples;
}

/// One fixed-distance slice of an attempt along a canonical route.
class RouteSegment {
  const RouteSegment({
    required this.index,
    required this.startDistanceM,
    required this.endDistanceM,
    required this.durationSeconds,
    required this.averageSpeedMps,
    required this.complete,
  });

  final int index;
  final double startDistanceM;
  final double endDistanceM;
  final double durationSeconds;
  final double averageSpeedMps;
  final bool complete;
}

/// Section-by-section comparison of a group of attempts on one route.
class RouteSegmentComparison {
  const RouteSegmentComparison({
    required this.index,
    required this.startDistanceM,
    required this.endDistanceM,
    required this.segments,
    required this.minSpeedMps,
    required this.maxSpeedMps,
    required this.meanSpeedMps,
    required this.speedSpreadMps,
  });

  final int index;
  final double startDistanceM;
  final double endDistanceM;
  final List<RouteSegment> segments;
  final double minSpeedMps;
  final double maxSpeedMps;
  final double meanSpeedMps;
  final double speedSpreadMps;
}

/// A point-in-time view of a live run, computed entirely by the engine.
/// Route-matching state (engine-reported, additive).
/// 0 none/free-run, 1 initializing, 2 matched, 3 uncertain, 4 off-route, 5 reacquiring.
class LiveMatchStatusCode {
  const LiveMatchStatusCode._();
  static const int none = 0;
  static const int initializing = 1;
  static const int matched = 2;
  static const int uncertain = 3;
  static const int offRoute = 4;
  static const int reacquiring = 5;
}

/// Typed live route-matching status for UI/diagnostics consumers.
enum RouteMatchStatus {
  none,
  initializing,
  matched,
  uncertain,
  offRoute,
  reacquiring,
}

RouteMatchStatus routeMatchStatusFromCode(int code) => switch (code) {
  LiveMatchStatusCode.initializing => RouteMatchStatus.initializing,
  LiveMatchStatusCode.matched => RouteMatchStatus.matched,
  LiveMatchStatusCode.uncertain => RouteMatchStatus.uncertain,
  LiveMatchStatusCode.offRoute => RouteMatchStatus.offRoute,
  LiveMatchStatusCode.reacquiring => RouteMatchStatus.reacquiring,
  _ => RouteMatchStatus.none,
};

class LiveEngineSnapshot {
  const LiveEngineSnapshot({
    required this.distanceMeters,
    required this.movingSeconds,
    required this.paceMps,
    required this.routeProgress,
    this.offRouteMeters,
    this.accuracyMeters,
    this.position,
    this.ghost,
    this.matchStatus = LiveMatchStatusCode.none,
    this.matchConfidence = 0.0,
  });

  final double distanceMeters;
  final double movingSeconds;
  final double paceMps;
  final double routeProgress;
  final double? offRouteMeters;
  final double? accuracyMeters;
  final GeoPoint? position;
  final LiveGhostSnapshot? ghost;

  /// Route-matching state (additive). See [LiveMatchStatusCode].
  final int matchStatus;

  /// Confidence in the route match, `0.0..=1.0` (additive).
  final double matchConfidence;
}

/// Engine-computed ghost comparison for the current live progress.
class LiveGhostSnapshot {
  const LiveGhostSnapshot({
    required this.distanceMeters,
    required this.timeDifferenceSeconds,
    required this.ahead,
    required this.spatialGapMeters,
    required this.confidence,
    this.matchStatus = LiveMatchStatusCode.none,
    this.matchConfidence = 0.0,
    this.positionConfidence,
    this.reliable = true,
  });

  final double distanceMeters;
  final double timeDifferenceSeconds;
  final bool ahead;
  final double spatialGapMeters;

  /// Confidence from reference-sample spacing alone (the original v1 signal).
  final double confidence;

  /// Live route-match status at the comparison point (`none` for free runs).
  final int matchStatus;

  /// Confidence in the live route match, `0.0..=1.0`.
  final double matchConfidence;

  /// Confidence in the live position estimate, when the engine supplied one.
  final double? positionConfidence;

  /// Whether all available evidence is strong enough to show AHEAD/BEHIND.
  /// Defaults to `true` so pre-evidence callers keep the v1 display behavior.
  final bool reliable;

  /// Where the ghost is along the route at the runner's current moving time.
  double get ghostDistanceMeters => distanceMeters + spatialGapMeters;

  GhostState toGhostState() => GhostState(
        distance: Distance.meters(distanceMeters),
        timeDifference: Elapsed.seconds(timeDifferenceSeconds),
        ahead: ahead,
      );
}

/// A stateful live recorder owned by the engine. The only place live-run
/// calculations happen in production.
abstract class LiveRunHandle {
  void push(GpsFix fix);
  void pause();
  void resume();
  void finish();
  void seed({required double distanceMeters, required double movingSeconds});
  void setGhost(List<AttemptSample>? samples);
  LiveEngineSnapshot snapshot();
  void dispose();
}

/// Replay playback state.
enum ReplayState { playing, paused, finished }

/// Point-in-time replay state produced by the engine.
class ReplaySnapshot {
  const ReplaySnapshot({
    required this.elapsedSeconds,
    required this.totalSeconds,
    required this.state,
    required this.speed,
    required this.appliedFixes,
    required this.totalFixes,
    this.position,
    this.accuracyMeters,
    required this.distanceMeters,
    required this.movingSeconds,
    required this.paceMps,
    required this.routeProgress,
    this.reversed = false,
    this.offRouteMeters,
    this.ghost,
    this.matchStatus = LiveMatchStatusCode.none,
    this.matchConfidence = 0.0,
  });

  final double elapsedSeconds;
  final double totalSeconds;
  final ReplayState state;
  final double speed;
  final int appliedFixes;
  final int totalFixes;
  final GeoPoint? position;
  final double? accuracyMeters;
  final double distanceMeters;
  final double movingSeconds;
  final double paceMps;
  final double routeProgress;

  /// `true` when the replay engine oriented the route to a track that ran it
  /// backwards; presentation must draw progress/ghost along reversed geometry.
  final bool reversed;
  final double? offRouteMeters;
  final LiveGhostSnapshot? ghost;
  final int matchStatus;
  final double matchConfidence;

  bool get finished => state == ReplayState.finished;
  double get progress =>
      totalSeconds <= 0 ? 0.0 : (elapsedSeconds / totalSeconds).clamp(0.0, 1.0);

  GhostState? get ghostGap => ghost?.toGhostState();
}

/// A stateful replay session owned by the engine (timeline/state in Rust,
/// presentation driven by Flutter).
abstract class ReplayHandle {
  void play();
  void pause();
  void seek(double elapsedSeconds);
  void setSpeed(double speed);

  /// Advances by [deltaSeconds] of real time and returns the snapshot.
  ReplaySnapshot advance(double deltaSeconds);

  ReplaySnapshot snapshot();
  void dispose();
}

/// A reference attempt (the PB) to ghost against.
class Ghost {
  const Ghost({required this.attemptId, required this.samples});

  final String attemptId;
  final List<AttemptSample> samples;
}

/// Where the live run stands relative to the ghost at a given distance.
class GhostState {
  const GhostState({
    required this.distance,
    required this.timeDifference,
    required this.ahead,
  });

  final Distance distance;

  /// `current - reference`: positive means the live run is *behind*.
  final Elapsed timeDifference;

  /// `true` when the live run is ahead of the reference at this distance.
  final bool ahead;
}

/// Structured similarity report between two recorded routes.
class MatchScore {
  const MatchScore({
    required this.startDistance,
    required this.endDistance,
    required this.distanceRatio,
    required this.spatialOverlap,
    required this.directionSimilarity,
    required this.overallScore,
  });

  final Distance startDistance;
  final Distance endDistance;

  /// Recording length ratio (a/b), 0..∞.
  final double distanceRatio;

  /// Fraction of each track near the other's geometry, 0..1.
  final double spatialOverlap;

  /// Directional agreement of matched segments, 0..1.
  final double directionSimilarity;

  /// Provisional aggregate, 0..1.
  final double overallScore;
}

/// A route-match decision plus its diagnostics.
class RouteMatchResult {
  const RouteMatchResult({required this.score, required this.sameRoute});

  final MatchScore score;
  final bool sameRoute;
}

/// Report returned by [`EngineService.processTrack`].
class ProcessedTrack {
  const ProcessedTrack({
    required this.id,
    required this.inputPoints,
    required this.outputPoints,
    required this.originalDistance,
    required this.processedDistance,
    required this.duration,
    required this.movingTime,
  });

  final String id;
  final int inputPoints;
  final int outputPoints;
  final Distance originalDistance;
  final Distance processedDistance;
  final Elapsed duration;
  final Elapsed movingTime;
}

/// Recording state machine states (§8).
enum RunStatus {
  idle,
  preparing,
  gpsAcquiring,
  ready,
  running,
  paused,
  finishing,
  completed,
  error,
}

/// A recoverable snapshot of an in-progress run (M13, §28). Persisted while
/// the app runs in the background so a killed process can be resumed.
class RunSnapshot {
  const RunSnapshot({
    required this.status,
    required this.startedAt,
    required this.movingSeconds,
    this.clockSeconds = 0,
    required this.distanceMeters,
    required this.loopMeters,
    this.routeId,
    this.rawFixes = const [],
  });

  /// `running` or `paused` when the app left the foreground.
  final RunStatus status;
  final DateTime startedAt;
  final double movingSeconds;

  /// Wall-clock stopwatch at the snapshot (the recorder's live TIME), so a
  /// recovered run resumes the visible clock where it left off.
  final double clockSeconds;

  final double distanceMeters;
  final double loopMeters;
  final String? routeId;

  /// Raw GPS fixes captured so far, so recovery can restore the recorded
  /// trace and rebuild derived state without losing observations.
  final List<GpsFix> rawFixes;
}

/// Why a run failed to start (M14), rendered on the error screen.
class RunError {
  const RunError({required this.message, this.gpsSettingsAction = false});

  /// Human-readable reason; the error screen shows it verbatim.
  final String message;

  /// Set when the failure is a device-GPS activation problem (services off or
  /// permission denied), so the error screen can offer to open the matching
  /// system settings.
  final bool gpsSettingsAction;
}

/// Live recording state delivered to the UI at roughly 1–2 Hz (§7).
///
/// The UI is a pure projection of this state (§9): every screen reads it and
/// derives what to show — it never mutates recording logic itself.
/// Whether Android is keeping the GPS pipeline alive when the phone screen is
/// off (foreground `location` service). Deliberately separate from [RunStatus]:
/// GNSS may still record perfectly with the screen on even when protection is
/// unavailable, and the UI must never claim protection it does not have.
enum BackgroundProtection {
  /// No elevation requested — idle, paused, a scenario run, or after a clean
  /// stop.
  inactive,

  /// Elevation requested; the platform's answer is still pending.
  starting,

  /// The platform confirmed the foreground service is running: screen-off
  /// recording is protected.
  active,

  /// The last elevation attempt failed. The run may keep recording with the
  /// screen on, but screen-off recording is NOT protected.
  unavailable;

  String get label => switch (this) {
    BackgroundProtection.inactive => 'inactive',
    BackgroundProtection.starting => 'starting',
    BackgroundProtection.active => 'active',
    BackgroundProtection.unavailable => 'unavailable',
  };
}

class LiveRunState {
  const LiveRunState({
    required this.status,
    required this.elapsed,
    this.clockElapsed = const Elapsed.zero(),
    required this.distance,
    this.currentPosition,
    required this.pace,
    this.ghostGap,
    this.ghostReliable = true,
    required this.routeProgress,
    this.gpsQuality = 'good',
    this.offRoute,
    this.hasUnsavedData = false,
    this.route,
    this.ghostPosition,
    this.startedAt,
    this.error,
    this.rawFixCount = 0,
    this.backgroundProtection = BackgroundProtection.inactive,
    this.track = const [],
    this.matchStatus = 0,
    this.matchConfidence = 0.0,
  });

  final RunStatus status;
  final Elapsed elapsed;

  /// Wall-clock stopwatch since START, excluding paused stretches. The
  /// recorder's live TIME reads this so the timer runs from the first second;
  /// [elapsed] stays the motion-gated moving time a PB or ghost gap is
  /// measured on, so a parked phone can still not manufacture one.
  final Elapsed clockElapsed;

  final Distance distance;
  final GeoPoint? currentPosition;
  final Speed pace;

  /// How the live run compares to the ghost at the current distance.
  final GhostState? ghostGap;

  /// Whether the ghost comparison has enough independent evidence to show an
  /// AHEAD/BEHIND change. Defaults to `true` for callers without engine
  /// confidence signals.
  final bool ghostReliable;

  /// Fraction of the route completed, 0..1.
  final double routeProgress;

  /// 'good' | 'reduced' | 'poor' (§17).
  final String gpsQuality;

  /// How far the runner currently is from the route line when that distance
  /// exceeds the off-route threshold; `null` while on the route (§18).
  final Distance? offRoute;

  /// True while the run holds state that isn't persisted yet (§9). Cleared
  /// once the completed run is saved (M11).
  final bool hasUnsavedData;

  /// The selected route, when recognised (§11). `null` = "new route".
  final Route? route;

  /// Rendered position of the PB ghost at the live runner's *elapsed* time
  /// (the runner races the ghost, §14). `null` when racing no ghost.
  final GeoPoint? ghostPosition;

  /// Wall-clock start of the run session — exposed for diagnostics
  /// (M15 Phase 10), e.g. to compute sample ages or fixture timestamps.
  final DateTime? startedAt;

  /// Why the run failed to start, when the status is [RunStatus.error]. Lives
  /// only while the error state is live — cleared as soon as the run moves on.
  final RunError? error;

  /// How many raw GPS fixes the session has received so far (M15 Phase 12).
  /// The live "FIXES" readout shows the count climbing during a run, so a
  /// weak or indoor receiver that delivers almost nothing is visible
  /// immediately instead of as a surprise in the saved track.
  final int rawFixCount;

  /// Foreground-service protection for screen-off recording, kept separate
  /// from the run status (see [BackgroundProtection]).
  final BackgroundProtection backgroundProtection;

  /// The actual recorded GPS path so far, so a run that diverges from the
  /// planned course is still visible on the map.
  final List<GeoPoint> track;

  /// Live route-match status code (0=none, 1=initializing, 2=matched,
  /// 3=uncertain, 4=off-route, 5=reacquiring).
  final int matchStatus;

  /// Confidence of the current route match, 0..1.
  final double matchConfidence;

  /// Typed view of [matchStatus].
  RouteMatchStatus get routeMatchStatus => routeMatchStatusFromCode(matchStatus);

  /// Total active time to show for the run. Callers that construct a state
  /// without a wall-clock value fall back to the motion-gated elapsed time;
  /// the controller always supplies [clockElapsed] for a real session.
  Elapsed get totalElapsed =>
      clockElapsed.seconds > 0 ? clockElapsed : elapsed;
}

/// Position along a polyline at [distanceMeters] from its start (linear
/// interpolation on segment length). Returns `null` when out of range.
///
/// NOTE: a pure display/rendering helper for the fake engine and map; the real
/// engine (M9) owns geometry interpolation.
GeoPoint? pointAlongPolyline(List<GeoPoint> geometry, double distanceMeters) {
  if (geometry.isEmpty || distanceMeters < 0) {
    return null;
  }
  var walked = 0.0;
  for (var i = 1; i < geometry.length; i++) {
    final segment = haversineMeters(geometry[i - 1], geometry[i]);
    if (walked + segment >= distanceMeters) {
      final fraction = (distanceMeters - walked) / segment;
      final t = fraction.clamp(0.0, 1.0);
      return GeoPoint(
        latitude:
            geometry[i - 1].latitude +
            (geometry[i].latitude - geometry[i - 1].latitude) * t,
        longitude:
            geometry[i - 1].longitude +
            (geometry[i].longitude - geometry[i - 1].longitude) * t,
      );
    }
    walked += segment;
  }
  return geometry.last;
}

/// Arc length (and snapped point) of the polyline position nearest to
/// [point], or `null` when the geometry can't map the position.
///
/// The app-side twin of the engine's route projection: used for the live
/// distance axis on a recognised route and the off-route signal (§18).
({double distanceM, GeoPoint point})? projectOnPolyline(
  List<GeoPoint> geometry,
  GeoPoint point,
) {
  if (geometry.length < 2) {
    return null;
  }
  var bestDistance = double.infinity;
  var bestArcMeters = 0.0;
  var bestPoint = point;
  var walked = 0.0;
  for (var i = 1; i < geometry.length; i++) {
    final a = geometry[i - 1];
    final b = geometry[i];
    final segment = math.max(1e-9, haversineMeters(a, b));
    final closest = _closestOnSegment(a, b, point, segment);
    final d = haversineMeters(point, closest);
    if (d < bestDistance) {
      bestDistance = d;
      bestPoint = closest;
      bestArcMeters = walked + math.max(0, haversineMeters(a, closest));
    }
    walked += segment;
  }
  return (distanceM: bestArcMeters, point: bestPoint);
}

/// Orthogonal projection of [p] onto segment [a]–[b] (equal-distance
/// latitude/longitude plane, fine for short local segments).
GeoPoint _closestOnSegment(
  GeoPoint a,
  GeoPoint b,
  GeoPoint p,
  double segmentLength,
) {
  final dx = b.latitude - a.latitude;
  final dy = b.longitude - a.longitude;
  final denom = dx * dx + dy * dy;
  if (denom <= 0) {
    return a;
  }
  final t = (((p.latitude - a.latitude) * dx +
              (p.longitude - a.longitude) * dy) /
          denom)
      .clamp(0.0, 1.0);
  return GeoPoint(
    latitude: a.latitude + dx * t,
    longitude: a.longitude + dy * t,
  );
}

/// GPS quality bucket for the live readout (§17): 'good' | 'reduced' | 'poor'.
///
/// Derived from the latest fix's horizontal accuracy (68% confidence
/// radius): under 15 m is good, 15–40 m is reduced, 40 m or worse is poor.
/// A missing accuracy counts as good — the fake receiver always reports 5 m.
String qualityForGpsAccuracy(double? accuracyMeters) {
  if (accuracyMeters == null || accuracyMeters < 15) {
    return 'good';
  }
  if (accuracyMeters < 40) {
    return 'reduced';
  }
  return 'poor';
}

/// Lateral distance from [position] to the nearest point on [geometry], or
/// `null` while within [thresholdMeters] of the line — the off-route signal
/// (§18). No position or a degenerate geometry is never "off route".
Distance? offRouteDistance({
  required List<GeoPoint> geometry,
  GeoPoint? position,
  double thresholdMeters = 30,
}) {
  if (position == null || geometry.length < 2) {
    return null;
  }
  final projection = projectOnPolyline(geometry, position);
  if (projection == null) {
    return null;
  }
  final lateral = haversineMeters(position, projection.point);
  return lateral < thresholdMeters ? null : Distance.meters(lateral);
}

/// How the live run compares to the reference at a point on the route (§45).
enum AheadBehind {
  ahead,
  behind,
  tied,
  unknown;

  static AheadBehind fromGap(GhostState gap) {
    if (gap.timeDifference.seconds == 0) {
      return AheadBehind.tied;
    }
    return gap.ahead ? AheadBehind.ahead : AheadBehind.behind;
  }
}

/// Great-circle distance in meters (haversine approximation).
///
/// NOTE: this duplicate of the Rust `geo` distance exists *only* so the fake
/// engine and UI can render deterministic demo data. The real engine (M9)
/// owns distance — the fake never needs to be numerically identical.
double haversineMeters(GeoPoint a, GeoPoint b) {
  const earthRadiusM = 6_371_000.0;
  final dLat = _rad(a.latitude - b.latitude);
  final dLon = _rad(a.longitude - b.longitude);
  final lat1 = _rad(a.latitude);
  final lat2 = _rad(b.latitude);
  final sLat = math.sin(dLat / 2);
  final sLon = math.sin(dLon / 2);
  final h = sLat * sLat + math.cos(lat1) * math.cos(lat2) * sLon * sLon;
  return 2 * earthRadiusM * math.asin(math.min(1.0, math.sqrt(h)));
}

/// Derived track analytics produced by the Rust engine (M30).
class TrackAnalytics {
  const TrackAnalytics({
    required this.distanceMeters,
    required this.elapsedTimeMs,
    required this.movingTimeMs,
    required this.pausedTimeMs,
    required this.stoppedTimeMs,
    this.averagePaceMsPerKm,
    this.averageSpeedMps,
    this.movingSpeedMps,
    this.maxSpeedMps,
    this.bestPaceMsPerKm,
    this.rollingBestPaceMsPerKm,
    this.smoothedBestPaceMsPerKm,
    this.elevationGainMeters,
    this.elevationLossMeters,
    this.robustElevationGainMeters,
    this.robustElevationLossMeters,
    this.elevationMinMeters,
    this.elevationMaxMeters,
    this.elevationSamples = const [],
    this.elevationGainSamples = const [],
    this.elevationLossSamples = const [],
    this.paceSamples = const [],
    this.smoothedPaceSamples = const [],
    required this.quality,
  });

  final double distanceMeters;
  final int elapsedTimeMs;
  final int movingTimeMs;
  final int pausedTimeMs;
  final int stoppedTimeMs;
  final int? averagePaceMsPerKm;
  final double? averageSpeedMps;
  final double? movingSpeedMps;
  final double? maxSpeedMps;
  final int? bestPaceMsPerKm;
  final int? rollingBestPaceMsPerKm;
  final double? elevationGainMeters;
  final double? elevationLossMeters;
  final double? robustElevationGainMeters;
  final double? robustElevationLossMeters;
  final double? elevationMinMeters;
  final double? elevationMaxMeters;
  final List<({double distanceMeters, int paceMsPerKm})> paceSamples;
  final List<({double distanceMeters, int paceMsPerKm})> smoothedPaceSamples;
  final int? smoothedBestPaceMsPerKm;
  final List<({double distanceMeters, double elevationMeters})> elevationSamples;
  final List<({double distanceMeters, double elevationMeters})>
      elevationGainSamples;
  final List<({double distanceMeters, double elevationMeters})>
      elevationLossSamples;
  final TrackAnalyticsQuality quality;

  /// Best available best pace: rolling when the engine reported it, legacy
  /// when talking to an older engine or a minimal fake.
  int? get displayBestPaceMsPerKm => rollingBestPaceMsPerKm ?? bestPaceMsPerKm;

  /// Best available elevation gain: robust when the engine reported it, raw
  /// when talking to an older engine or a minimal fake.
  double? get displayElevationGainMeters =>
      robustElevationGainMeters ?? elevationGainMeters;

  /// Best available elevation loss: robust when the engine reported it, raw
  /// when talking to an older engine or a minimal fake.
  double? get displayElevationLossMeters =>
      robustElevationLossMeters ?? elevationLossMeters;

  /// Cumulative robust gain reached at [distanceMeters], or `null` when the
  /// engine did not supply a progress series. Distances before the first
  /// sample read `+0`, so a replay at the start never shows the whole run.
  double? elevationGainAt(double distanceMeters) =>
      _elevationAt(elevationGainSamples, distanceMeters);

  /// Cumulative robust loss reached at [distanceMeters], or `null` when the
  /// engine did not supply a progress series.
  double? elevationLossAt(double distanceMeters) =>
      _elevationAt(elevationLossSamples, distanceMeters);
}

double? _elevationAt(
  List<({double distanceMeters, double elevationMeters})> samples,
  double distanceMeters,
) {
  if (samples.isEmpty) return null;
  if (distanceMeters < samples.first.distanceMeters) return 0.0;
  var low = 0;
  var high = samples.length - 1;
  while (low < high) {
    final mid = (low + high + 1) ~/ 2;
    if (samples[mid].distanceMeters <= distanceMeters) {
      low = mid;
    } else {
      high = mid - 1;
    }
  }
  return samples[low].elevationMeters;
}

class TrackAnalyticsQuality {
  const TrackAnalyticsQuality({
    required this.acceptedSamples,
    required this.rejectedSamples,
    required this.coverageRatio,
    required this.gpsGapCount,
    required this.hasSufficientDistance,
    required this.hasElevationData,
  });

  final int acceptedSamples;
  final int rejectedSamples;
  final double coverageRatio;
  final int gpsGapCount;
  final bool hasSufficientDistance;
  final bool hasElevationData;
}

/// Total along-polyline distance of a list of positions, in meters.
double polylineMeters(List<GeoPoint> points) {
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    total += haversineMeters(points[i - 1], points[i]);
  }
  return total;
}

double _rad(double degrees) => degrees * (3.141592653589793 / 180.0);

/// Route-level statistics (M12, §23). Mirrors the Rust `RouteStats` so fake
/// and native engines agree.
class RouteStats {
  const RouteStats({
    required this.pb,
    required this.average,
    required this.last,
    required this.runs,
    this.eligibleAttemptCount = 0,
    this.timeBasis = 'duration',
    this.median,
    this.fastest,
    this.slowest,
    this.stdDev,
    this.range,
    this.trendSecondsPerRun,
    this.recentAverage,
    this.verdict,
    this.totalDistanceMeters = 0.0,
    this.totalTimeSeconds = 0.0,
    this.averagePaceSecondsPerKm,
    this.bestPaceSecondsPerKm,
    this.improvementSeconds,
  });

  final Elapsed? pb;
  final Elapsed? average;
  final Elapsed? last;
  final int runs;
  final int eligibleAttemptCount;
  final String timeBasis;
  final Elapsed? median;
  final Elapsed? fastest;
  final Elapsed? slowest;
  final Elapsed? stdDev;
  final Elapsed? range;
  final double? trendSecondsPerRun;
  final Elapsed? recentAverage;
  final String? verdict;

  /// Sum of known attempt distances (meters).
  final double totalDistanceMeters;

  /// Sum of attempt durations (seconds).
  final double totalTimeSeconds;

  /// Aggregate pace from total time / total distance (seconds per km).
  final double? averagePaceSecondsPerKm;

  /// Fastest per-attempt pace among attempts with known distance (s/km).
  final double? bestPaceSecondsPerKm;

  /// First comparable attempt time minus latest attempt time (seconds).
  /// Positive means improvement (latest faster than first).
  final double? improvementSeconds;
}


/// One per-kilometer split, measured against the route's personal best.
class SplitDelta {
  const SplitDelta({
    required this.kilometer,
    required this.elapsedSeconds,
    required this.deltaSeconds,
  });

  /// 1-based kilometer marker.
  final int kilometer;

  /// Running elapsed (seconds) when this km was reached.
  final double elapsedSeconds;

  /// Positive = behind PB, negative = ahead.
  final double deltaSeconds;
}

/// One sample of the gap-to-PB curve.
class GapPoint {
  const GapPoint({
    required this.distanceMeters,
    required this.aheadSeconds,
  });

  /// Distance from the start, in meters.
  final double distanceMeters;

  /// Seconds ahead of the PB at this distance (negative = behind).
  final double aheadSeconds;
}

/// Engine-computed pace analysis for one attempt: per-kilometer splits plus
/// the gap-to-PB curve.
class PaceAnalysis {
  const PaceAnalysis({required this.splits, required this.gapCurve});

  /// An analysis with no data (no PB, no track, or too short a run).
  static const PaceAnalysis empty = PaceAnalysis(splits: [], gapCurve: []);

  /// Per-kilometer split deltas.
  final List<SplitDelta> splits;

  /// Gap-to-PB curve, sampled every 100 m.
  final List<GapPoint> gapCurve;
}

/// One PB progression event: [activity] set a new best, improving on
/// [previous] (null for the first recorded best).
class RouteProgressionEvent {
  const RouteProgressionEvent({required this.activity, this.previous});

  final Activity activity;
  final Elapsed? previous;
}
