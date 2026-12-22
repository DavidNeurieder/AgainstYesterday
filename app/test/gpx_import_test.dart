// Copyright (C) 2026 David Neurieder
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:against_yesterday/features/settings/application/gpx_import.dart';
import 'package:flutter_test/flutter_test.dart';

/// Settings → Import GPX: the geometry reader is lenient about attribute order
/// and quote style, and skips points it cannot parse instead of the whole file.
void main() {
  test('reads every track point in document order', () {
    const contents = '''
<?xml version="1.0"?>
<gpx version="1.1">
  <trk>
    <name>River Loop</name>
    <trkseg>
      <trkpt lat="52.5" lon="13.4"><ele>34</ele></trkpt>
      <trkpt lat="52.5005" lon="13.4005"/>
    </trkseg>
  </trk>
</gpx>
''';
    final details = parseGpxTrackDetails(contents);
    final points = details.points;
    expect(points, hasLength(2));
    expect(points.first.latitude, 52.5);
    expect(points.first.longitude, 13.4);
    expect(points.last.latitude, 52.5005);
    expect(points.last.longitude, 13.4005);
    expect(details.altitudes, [34.0, null]);
  });

  test('accepts lon before lat and single-quoted values', () {
    final points = parseGpxTrack("<trkpt lon='13.4' lat='52.5'></trkpt>");
    expect(points.single.latitude, 52.5);
    expect(points.single.longitude, 13.4);
  });

  test('skips malformed points and keeps the rest', () {
    final points = parseGpxTrack(
      '<trkpt lat="nope" lon="13.4"/><trkpt lat="52.5" lon="13.4"/>',
    );
    expect(points, hasLength(1));
    expect(points.single.latitude, 52.5);
  });

  test('an empty or point-free document yields no geometry', () {
    expect(parseGpxTrack(''), isEmpty);
    expect(parseGpxTrack('<gpx><trk><name>Empty</name></trk></gpx>'), isEmpty);
  });

  test('documents over the import cap are rejected before parsing', () {
    final oversized = ' ' * (kMaxGpxImportBytes + 1);
    expect(
      () => parseGpxTrackDetails(oversized),
      throwsA(isA<FormatException>()),
    );
  });

  test('the background parser returns the same track', () async {
    const contents =
        '<trkpt lat="52.5" lon="13.4"><ele>34</ele></trkpt>'
        '<trkpt lat="52.5005" lon="13.4005"/>';
    final foreground = parseGpxTrackDetails(contents);
    final background = await parseGpxTrackDetailsInBackground(contents);
    expect(background.points, foreground.points);
    expect(background.timestamps, foreground.timestamps);
    expect(background.altitudes, foreground.altitudes);
  });

  // A regression guard for the former quadratic scan: every unterminated
  // point used to rescan the whole remainder. The default test timeout fails
  // this long before an O(n²) scan of 20k tags finishes.
  test('many unterminated points stay linear', () {
    final hostile = '<trkpt lat="52.5" lon="13.4">' * 20000;
    expect(parseGpxTrack(hostile), isEmpty);
  });
}
