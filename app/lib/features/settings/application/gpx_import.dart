// Copyright (C) 2026 David Neurieder
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Minimal GPX track-point reader for Settings → Import GPX.
///
/// The app only needs the geometry of a `<trk>`: every `<trkpt>` becomes a
/// [GeoPoint], in document order. Time and elevation are retained separately
/// so imported recordings can be compared statistically and drawn with an
/// elevation profile; extensions are ignored.
library;

import 'dart:isolate';

import '../../../engine/models.dart';

/// Largest GPX document the importer accepts, in bytes.
///
/// A multi-day recording is a few megabytes; the cap keeps a hostile or
/// broken file from exhausting memory before parsing even starts.
const int kMaxGpxImportBytes = 20 * 1024 * 1024;

/// A parsed GPX track: its geometry and the (possibly missing) timestamp and
/// elevation of every point, in the same order.
class GpxTrack {
  const GpxTrack({
    required this.points,
    required this.timestamps,
    this.altitudes = const [],
  });

  final List<GeoPoint> points;
  final List<DateTime?> timestamps;
  final List<double?> altitudes;
}

/// Parses [contents] on a background isolate, so importing a large file
/// cannot block the UI.
///
/// Throws a [FormatException] for a document over [kMaxGpxImportBytes].
Future<GpxTrack> parseGpxTrackDetailsInBackground(String contents) =>
    Isolate.run(() => parseGpxTrackDetails(contents));

/// Parses a GPX document into geometry plus per-point timestamps/elevation.
///
/// Points without a usable position are dropped, along with their timestamp and
/// elevation. Values that cannot be parsed become `null` rather than failing
/// the point, so a partial trace still imports its shape.
///
/// The scan is linear in the document length: it never rescans the remainder
/// of the file for every opening tag (see [_firstMatch]).
GpxTrack parseGpxTrackDetails(String contents) {
  if (contents.length > kMaxGpxImportBytes) {
    throw const FormatException('GPX file is too large to import.');
  }
  final points = <GeoPoint>[];
  final timestamps = <DateTime?>[];
  final altitudes = <double?>[];
  var consumedUntil = 0;
  for (final open in _trackPointOpen.allMatches(contents)) {
    // A nested opening tag inside a point already read belongs to that point.
    if (open.start < consumedUntil) continue;
    final attributes = open.group(1)!;
    var inner = '';
    if (!attributes.trimRight().endsWith('/')) {
      final close = _firstMatch(_trackPointClose, contents, open.end);
      // An unterminated point swallows the rest of the document; stop rather
      // than rescanning that remainder for every later opening tag.
      if (close == null) break;
      inner = contents.substring(open.end, close.start);
      consumedUntil = close.end;
    }
    final lat = _attribute('lat', attributes);
    final lon = _attribute('lon', attributes);
    if (lat == null || lon == null) {
      continue;
    }
    points.add(GeoPoint(latitude: lat, longitude: lon));
    var timestamp = _time.firstMatch(inner)?.group(1)?.trim();
    if (timestamp != null &&
        !timestamp.endsWith('Z') &&
        !_timeZoneSuffix.hasMatch(timestamp)) {
      timestamp = '$timestamp' 'Z';
    }
    DateTime? parsed;
    if (timestamp != null) {
      parsed = DateTime.tryParse(timestamp);
    }
    timestamps.add(parsed);

    final parsedElevation = double.tryParse(
      _elevation.firstMatch(inner)?.group(1)?.trim() ?? '',
    );
    altitudes.add(
      parsedElevation != null && parsedElevation.isFinite
          ? parsedElevation
          : null,
    );
  }
  return GpxTrack(points: points, timestamps: timestamps, altitudes: altitudes);
}

/// Extracts every `<trkpt>` position from a GPX document, in file order.
List<GeoPoint> parseGpxTrack(String contents) =>
    parseGpxTrackDetails(contents).points;

/// Converts a geometry into a synthetic track so the engine's route matcher
/// (which works on recordings) can compare two courses. Timestamps are spaced
/// one second apart; matching is shape-based, so the absolute timing is
/// irrelevant.
List<TrackPoint> geometryToTrack(List<GeoPoint> geometry) => [
  for (var i = 0; i < geometry.length; i++)
    TrackPoint(
      position: geometry[i],
      timestamp: DateTime.fromMillisecondsSinceEpoch(i * 1000, isUtc: true),
    ),
];

/// The first match of [pattern] at or after [start], without copying the
/// remainder of [input]. Iterating `allMatches` is lazy, so this stops at the
/// first hit and each call costs only the distance it scans.
Match? _firstMatch(RegExp pattern, String input, int start) {
  for (final match in pattern.allMatches(input, start)) {
    return match;
  }
  return null;
}

/// A `<trkpt ...>` opening tag. Bounded to one tag: `[^>]*` cannot run past
/// the closing angle bracket, so matching stays linear.
final RegExp _trackPointOpen = RegExp(
  r'<trkpt\b([^>]*)>',
  caseSensitive: false,
);

/// The closing tag of the current `<trkpt>`.
final RegExp _trackPointClose = RegExp(r'</trkpt\s*>', caseSensitive: false);

final RegExp _time = RegExp(
  r'<time>(.*?)</time>',
  caseSensitive: false,
  dotAll: true,
);
final RegExp _elevation = RegExp(
  r'<ele>(.*?)</ele>',
  caseSensitive: false,
  dotAll: true,
);
final RegExp _timeZoneSuffix = RegExp(r'[+-]\d{2}:\d{2}$');

/// One numeric attribute of a tag, whichever quote style it uses.
double? _attribute(String name, String attributes) {
  final match = RegExp(
    '$name\\s*=\\s*["\']([^"\']+)["\']',
    caseSensitive: false,
  ).firstMatch(attributes);
  return match == null ? null : double.tryParse(match.group(1)!);
}
