# Changelog

All notable changes to the Against Yesterday project (Flutter client +
`gps-engine` Rust crate) are
documented here, grouped by the implementation milestones in
`specification/app_implementation_plan.txt`.

---

## [Unreleased]

### Usability

- Published the Rust engine's C ABI v1 contract in
  `rust/gps-engine/include/gps_engine.h` and `rust/gps-engine/docs/capi_v1.md`.
  Added `gps_capi_abi_version()` and a load-time version check in the Flutter
  client so an incompatible cdylib is rejected before any request is encoded.
- Added `gps_engine::prelude`, a runnable crate-level doctest, `--version` on
  the CLI and `cargo install` instructions. Fixed all rustdoc warnings and
  made `make engine-doc` deny warnings.
- Every public Python class, function and method now has a `__doc__` string;
  pytest verifies the `_native.pyi` stubs, docstrings and documented examples
  against the compiled extension.
- `parse_gpx()` and `Track.from_gpx()` accept `bytes` and `os.PathLike` in
  addition to `str`.
- Aligned the Rust crate and Python package versions (0.2.0) with the app and
  added a `check-versions` assertion.

### Security

- Android Auto Backup is disabled (`android:allowBackup="false"`) and the
  documents directory is excluded from iCloud/iTunes backup on iOS, so routes,
  recorded runs and settings cannot leave the device through cloud backup.
- `file_picker` is upgraded to 11.0.3, fixing CVE-2026-38093 (Android path
  traversal when caching a file picked from a malicious content provider).
- GPX import is capped at 20 MiB, parses on a background isolate, and scans
  linearly: a crafted file can no longer freeze the UI.
- `quick-xml` is upgraded to 0.41 (RUSTSEC-2026-0194/-0195) with XML references
  resolved only for predefined and numeric entities (DTD entities are never
  expanded), `pyo3` to 0.30.1 (RUSTSEC-2025-0020/-2026-0177), and `rustix` past
  RUSTSEC-2026-0486.

### Fixed

- The Privacy dialog and the project page no longer claim the app never uses
  the network: map imagery is fetched from OpenStreetMap/OpenFreeMap (or the
  configured tile server), and that traffic is disclosed.
- "Delete all data" also removes saved offline regions and the cached map
  tiles instead of leaving them on disk.

## [0.2.0] - 2026-11-17

### Changed

- Device builds now use live GPS and the MapLibre map by default; the
  deterministic demo timeline and the self-contained painter remain available
  for host tests via `USE_DEVICE_GPS=false` and `MAP_VIEW=false`.
- Android recording keeps receiving location fixes with the screen off through
  a foreground `location` service, with typed diagnostics for missing
  background permission or service start failure.
- Route statistics are computed in the Rust engine, with eligibility metadata,
  attempt progression/ranking, pace and elevation summaries, range filtering,
  and a route comparison screen.
- Free runs can be matched to known routes with quality and ambiguity guards;
  raw fixes are persisted and match status/confidence is shown in diagnostics.
- Map surfaces gained fullscreen and multi-track views with legends, and the
  live run, activity track, and route-detail course map all use `MapSurface`.
- Local `make build-release` and F-Droid build from a fixed canonical source
  path with the repo-pinned Rust toolchain, producing byte-identical unsigned
  APKs.

### Fixed

- Result ranking handles ineligible or reordered attempts, and gap curves cope
  with irregular samples and stationary periods.
- F-Droid-clean MapLibre builds no longer ship Google Play Services
  declarations, and `libdartjni.so` no longer carries a path-dependent GNU
  build ID.
- F-Droid builds install the host C toolchain so Rust build scripts can link;
  the bare buildserver image does not provide `cc` or `libc6-dev`.

## [0.1.0] - 2026-11-12

### Added

- A welcome card on the Routes screen for an empty library (with “Try replay a
  route” guidance and a pointer to importing GPX tracks in Settings → Data) and
  an opt-in bundled example course (“Cycling Finland”, GeoPrivacy CC BY 4.0,
  adapted) with install/remove/restore, attribution on the route, and exclusion
  from personal history/PB aggregates.
- Replay and “Race this run” actions on each run row in the route detail: replay
  opens the run replay, and racing a specific run uses that attempt as the ghost
  (`/race/:id/ghost/:ghostId`) instead of the route’s personal best.
- `make release-all` builds and collects Android, Linux, and CLI release
  artifacts into `release/v<version>/` (the arm64-v8a APK, the `gps-engine`
  binary, and a standalone `against_yesterday-linux-x64.tar.gz` bundle).
- The companion CLI gains `gps-engine map`: it renders one or more GPX files
  (or a directory of them) into a self-contained HTML page that overlays every
  track on a MapLibre basemap, with per-track colours, start/finish markers, a
  legend of distance/duration/points, and click popups. The page uses the same
  OpenFreeMap Liberty style as the app, attributes OpenStreetMap (ODbL), and
  falls back to a plain background when the style cannot be fetched, so the
  routes still draw offline. The written page is handed to the platform's
  default browser (`xdg-open`/`open`/`start`, spawned without blocking);
  files the engine rejects (e.g. non-monotonic timestamps) are reported and
  skipped, so a directory with a few corrupt recordings still maps the rest;
  options: `--out` (defaults to a sibling `.html` for one file, `map.html`
  otherwise), `--out -` for stdout, `--no-open` to skip the browser, `--title`,
  and `--style-url`; the new `viz` module holds the renderer and its escaping /
  determinism tests (`tests/viz.rs`, `tests/cli.rs`).
- `gps-engine benchmark` loads its corpus leniently too: recordings the engine
  rejects are reported on stderr and skipped before discovery/pairwise timing,
  and a corpus with no usable track fails with the same summary used by `map`.
- `gps-engine group` (aliases `organize`/`cluster`/`arrange`/`partition`/
  `bucket`) clusters a corpus with the same discovery logic and copies each
  recording into `<out>/route_<id>/`, so tracks on the same route end up in the
  same folder; `--out`/`-o` set the destination (default `grouped/`),
  `--move` moves instead of copying, unreadable recordings are reported and
  skipped, and a corpus with no usable track fails. Duplicate basenames within
  a route get a numeric suffix instead of overwriting.
- `gps-engine segments` (aliases `sections`/`segment`/`section`) splits a
  group of tracks into N equal-distance sections and prints per-section
  average speed (km/h) for every track plus the min/max/mean/spread, so
  sectionwise differences in pace are visible. The underlying
  `segments`/`compare_segments` functions (with aliases `compare_sections`,
  `compare_sectionwise`, `section_compare`, `sectionwise_compare`,
  `track_segments`) are exported from the crate.
- Test coverage from the Android hardening plan: degenerate/zero-distance
  attempts and personal-best tie-breaks (`degenerate_attempt_test.dart`,
  `pb_classification_test.dart`), duplicate/out-of-order/repeated-timestamp
  fix filtering (`track_filter_test.dart`), multi-pause track integrity
  (`pause_resume_test.dart`), and receiver-loss recovery
  (`gps_recovery_test.dart`). On-device: an Android permission-state suite
  (`integration_test/permissions_test.dart`, `--permissions`) and a genuine
  process-death recovery suite that races a seeded route, `am force-stop`s the
  app, relaunches it and asserts the interrupted run was restored from the real
  on-disk `JsonFileStore` (`--process-death`). It drives the installed app
  through `flutter run` (not `flutter test`, which uninstalls the package on
  exit, so storage cannot span two invocations) with a semantics-enabled test
  entry point (`integration_test/process_death_main.dart`) so uiautomator can
  tap real widgets. The nightly `--map-smoke` suite now also drives the native
  renderer: it asserts the route and travelled GeoJSON sources hold what the
  scene says (`querySourceFeatures`), that the native camera follows YOU as new
  fixes arrive (`getVisibleRegion`), and that an unreachable style document
  fails quietly instead of taking the screen down.
- Light and dark themes with a system option, controlled from **Settings → Display → Theme** (§6). The default stays dark to preserve the shipped look. The app now builds a `theme`/`darkTheme` pair with a brightness-aware palette and follows the selected `themeMode`. Settings persist the choice.
- Both run flows explain **why the app needs location** *before* Android's own
  permission dialog can appear (§33): a one-time "Why location?" note ("Against
  Yesterday records your run from your phone's GPS receiver: the track you
  cover, your pace, and the ghost you race. Android will ask you to allow
  location access next.") shown when a run flow opens on an install that has
  not given the explanation yet. It is informational, never a gate — the
  runner continues and meets the system dialog with its reason already told,
  and a denial is still recovered on the run-start error screen. It appears
  only where a system dialog can still be shown (`GpsSource.canAskPermission`:
  permission missing but not permanently denied) and only on a real install
  (`locationRationaleSeenProvider`, mirroring the first-launch intro's gate),
  so the demo timeline, the hermetic suites and an already-granted receiver
  are never interrupted; the flag lives in the settings document alongside
  `onboardingSeen`. See `location_rationale_test.dart`.
- History gains a per-run **Export GPX** action (§33 "activity → export GPX"):
  each row whose run has a recorded track gets a share button that writes that
  run's GPX to Downloads, the same destination Settings → Export GPX uses. The
  file is named after the route and the run's own start
  (`against-yesterday-river-loop-2026-01-02-030405.gpx`) and each point carries
  its `<time>` and `<ele>`; a run with no track offers no button. The write
  reuses the existing `TrackExporter` seam, so the hermetic suites inject a
  recording fake. See `history_test.dart`.
- Settings → About gains two outward links: **GitHub** (the source repository,
  `github.com/DavidNeurieder/AgainstYesterday`) and **Report an issue** (its
  issue tracker). Tapping a row hands the URL to the platform's default browser
  through `url_launcher` in `LaunchMode.externalApplication`; a launcher that
  cannot open it (no handler, or a hermetic host) surfaces a "Could not open …"
  snackbar instead of failing silently. Both sit behind a `LinkLauncher`
  provider seam (`features/settings/application/link_launcher.dart`) so the
  hermetic suites inject a recording fake, and the About card remains the only
  place Settings leaves the phone. See `settings_test.dart`.
- Map renderer behind the offline map: screens draw route and track geometry
  through a `MapSurface` seam (`lib/features/map/`) whose concrete renderer is
  picked at build time by `MAP_VIEW` — unset/`false` keeps the self-contained
  `RouteMap` painter (host, tests, desktop), `true` selects the MapLibre
  renderer (`maplibre_gl`, the engine behind Organic Maps) with an OpenFreeMap
  style overridable via `MAP_STYLE_URL`. The live run screen now renders
  through the seam: MapLibre draws the route and travelled portion as GeoJSON
  line layers plus YOU and PB-ghost markers, follows YOU until the runner pans,
  and offers a recenter button; the painter path is byte-for-byte the old
  behaviour. Per-route offline downloads follow
  (`ideas/offline_map_plan.txt`). Android builds now require JDK 21 (MapLibre
  compiles with Java 21); CI pins Temurin 21 and the Makefile exports a
  detected JDK 21 as `JAVA_HOME`.
- Activity detail now puts the recorded run on the map: the persisted
  `Activity.track` is drawn fitted to the viewport through the same `MapSurface`
  seam (static view, no follow, no markers), so every run — including a free
  "New route" run — shows its trace, and runs recorded before the map kept no
  track fall back to the previous layout.
- Activity detail also exposes the raw GPS behind the track: a collapsible
  "Raw GPS" card lists every recorded fix (lat/lon, local time, altitude when
  the receiver reported it) in a bounded scroller, and "Copy coordinates"
  puts one comma-separated line per fix — UTC timestamps — on the clipboard
  for pasting into map tools. The live run screen gains a small FIXES
  readout fed by the controller's raw-fix count, so a receiver that is
  delivering almost nothing (indoors, pocket, no lock) is visible mid-run
  rather than as a surprise in the saved track.
- Offline regions (Phase 3 of `ideas/offline_map_plan.txt`): each route can be
  downloaded for offline use from the route detail page ("Download offline
  map") and managed in Settings → Map — progress while it downloads, delete
  with confirmation, and the OSM/OpenFreeMap attribution. Downloads are
  one-at-a-time and size-capped by a client-side tile budget: the zoom is
  chosen per route so the estimated Web-Mercator tile count stays under a
  fixed cap, honouring the tile provider's no-bulk-collection terms. Metadata
  survives restarts via the persistence store; the tiles themselves live in
  MapLibre Native's offline database. Only MapLibre builds expose the
  download affordances; host/tests drive the state machine through the
  downloader seam.
- Offline-map Phase 4 polish: `docs/map_licensing.md` records the engine
  (BSD-3-Clause), data (OSM/ODbL) and tile-service licenses, the attribution
  requirement and the recorded no-bundled-region decision; the READMEs and
  this changelog document the renderer seam, `MAP_VIEW`/`MAP_STYLE_URL` and
  the JDK 21 requirement; and an on-device map smoke
  (`integration_test/map_smoke_test.dart`, `./tool/android_integration_test.sh
  --map-smoke`) renders a route on the real MapLibre map and waits for the
  style to load. The smoke needs network, so it runs only in the nightly
  workflow (new API 34 `map` row); PR/off-network CI stays hermetic.
- Export every route and recorded run to the Android Downloads folder as a
  single timestamped GPX file: Settings → Export GPX now writes
  `against-yesterday-YYYY-MM-DD-HHMMSS.gpx` through a `MediaStore` platform
  channel (`MainActivity`), so API 29+ needs no permission while API 24–28
  fall back to asking for the legacy `WRITE_EXTERNAL_STORAGE` grant. The write
  is abstracted behind a `TrackExporter` that tests replace with a recording
  fake, and non-Android hosts (desktop runs) save into the platform Download
  directory instead (`track_export.dart`, `gpx_export_test.dart`).
- Delete a recorded run from History: each row carries a delete affordance
  that opens a confirmation dialog before removing the activity. Route stats
  and PB badges are derived from the history list, so deleting a run updates
  them immediately, the in-memory history is authoritative even if the disk
  write fails, and the removal persists across restarts
  (`ActivityRepository.deleteActivity`).
- On-emulator end-to-end tests with simulated GPS (M30): a new
  `integration_test/device_gps_test.dart` records a route and races a saved
  one against fixes that arrive through the real geolocator platform channel
  (`USE_DEVICE_GPS=true`), so acquisition, recording and the race axis run on
  the same path a phone uses. The harness
  `tool/android_integration_test.sh --device-gps` drives it: it grants the
  location permission while `flutter test` runs, pre-flights location
  services and the emulator geo console, and feeds 1 Hz positions along the
  saved route's start segment over that console. Getting there needed two
  fixes in `DeviceGpsSource`: the fused client gates its update request on
  Google Play services' location-settings check, which never resolves on an
  offline emulator, so `fixes()` now forces the plain `LocationManager`
  client on Android, and the service acquisition check got a timeout instead
  of hanging forever. Wired up as `make connected-test-gps` and as a second,
  sequential run inside the CI `android-integration-test` job (M30).

- First-launch onboarding (§34): a fresh install opens on three swipeable
  screens — "Against Yesterday / Race your best." → "Choose a route. / Your
  previous best becomes your opponent." → "See the gap. / Know exactly when
  you're winning or losing." — and GET STARTED drops the user straight into
  record-a-route, never more than three screens and no account step. The
  gate lives in the settings store: hermetic (test/demo) stores never
  onboard, a real install shows the intro until the settings document
  records it as seen, and documents written before this milestone count as
  already seen. The milestone also wires the device store itself — `main()`
  now hands the app a `JsonFileStore` rooted in the application documents
  directory (via `path_provider`), so settings, routes, activities and
  snapshots finally survive a restart on a phone instead of the in-memory
  `NoopPersistenceStore` default (M29).
- Accessibility audit (§32): the palette is pinned to WCAG AA — every text
  token keeps ≥4.5:1 on all three surfaces (muted text, the ghost grey and
  the error red were nudged lighter, and destructive buttons got their own
  darker fill so the white label still reads), splits now spell out ahead
  or behind instead of leaning on green or amber, the map's PB chip is a
  readable size and colour, the detail back button is named for screen
  readers, and a new suite checks the contrast maths, the colour
  alternatives, the spoken names and the 48 px touch targets (M28).
- Consistent error screens (§33): every failure lands on one ErrorScreen
  skeleton — title bar, icon, headline, reason, recovery actions. A GPS
  refusal headlines GPS UNAVAILABLE and offers the matching location
  settings; a race whose route vanished from the catalog shows COULDN'T
  LOAD ROUTE with RETRY, which reloads the catalog and drops back into
  the pre-race as soon as the route is back; and a failed disk write no
  longer costs the run — a failing route matcher now just saves the run
  without a route, the activity is held in memory, and the finish and
  result screens show an inline COULDN'T SAVE ACTIVITY block whose TRY
  AGAIN rewrites the storage (M27).
- The performance graph (§23): the result screen's GAP TO YOUR BEST chart
  plots how far ahead of (green) or behind (amber) your personal best you
  were at every 100 m of the covered distance, against a dashed zero rule
  with an AHEAD/BEHIND gutter so the direction never rests on colour
  alone. The line follows the same constant-speed PB model as the splits,
  the distance axis honours the display unit, screen readers get a spoken
  summary of the finish gap, and the chart appears once 250 m are covered
  — between the performance bar and the splits (M26).
- The race speaks up when GPS gets shaky (§17) and when you wander off
  the line (§18): a weak-signal banner sits above the readout whenever the
  latest fix's accuracy drops out of the good bucket (<15 m good, 15–40 m
  reduced, ≥40 m poor — the pill keeps the exact level), and a centred
  OFF ROUTE card floats over the map with the metres back to the route.
  The race screen stays visible underneath and both clear themselves the
  moment the state recovers. Only a recognised route can be left, and the
  demo runner tracks the geometry exactly, so the overlays never fire in
  normal play (M25).
- Responsive layout (§31): a regression suite pumps every primary screen
  — Home, Routes, History, Settings, both detail screens, the whole race
  flow, and the live run in landscape — at the 320/390/430 px phone range
  (Flutter's test runner fails on any RenderFlex overflow). Fixes it
  turned up: the finish screen scrolls when its content cannot fit the
  smallest phones while staying centered when it can, and the settings
  Units control wraps onto its own line instead of pushing past the card
  edge (M24).
- Deliberate animation (§30): Home's hero and recent cards fade up in a
  subtle stagger, the result screen's stats arrive in sequence, and a PB
  finish gets its moment — a springing trophy, the "0:04 FASTER" gain and
  the previous-PB line behind the NEW PERSONAL BEST heading (ideas §20).
  The race gap's digits now tween between ticks instead of snapping, while
  the AHEAD/BEHIND state and semantics stay instant. Everything is one-shot
  and drops out entirely when animations are disabled (M23). Ghost/YOU
  marker interpolation already shipped with §14, the countdown with M19.
- History (§24–§25) grows up: activities group under calendar-month headers
  ("October", "October 2025" for other years), each row shows the route,
  time and "distance · Today/Yesterday/date", runs that stood up their
  route's best carry a gold trophy, and everything else trails a `+0:44`
  delta versus the route's current PB. The light filter set is route chips
  plus "PBs only" (the plan's All/Running/Cycling would need a sport field
  a running-only app doesn't have). Shared date labels moved out of the
  route-detail screen into `core/date_labels.dart` (M22).
- Settings (§26) replace the M16 stub: Race (Haptics, Countdown), Display
  (Units), Data (Export GPX, Delete all data) and About (version, privacy,
  licenses). Both toggles are wired for real — every tick in the app now goes
  through one haptics gate, and turning Countdown off makes a route race START
  jump straight into the run the way a plain `/record` does. Units switches
  between kilometers and miles for distance, pace and speed on every readout
  (hero, cards, live, complete, result, history, details); the engine keeps
  meters and seconds, only the display changes. Export GPX copies the route
  catalog and recorded tracks as a GPX 1.1 document to the clipboard; Delete
  all data wipes the store behind a confirm. The app is still a dark-only,
  running-only design, so there is no theme or default-activity row yet
  (M21).
- The result screen closes the race loop (§29): after a route race, RACE
  AGAIN drops straight back into that route's pre-race (fresh session, still
  the 3-2-1-GO countdown), with DONE leaving the loop; route-less results
  keep DONE alone (M20).
- Races are now route-bound (§9–§11): Home's hero, every route card's RACE
  button, and a route detail's RACE YOUR BEST open that route's pre-race
  (named screen, GPS-ready gate, big START), and pressing START plays a
  full-screen 3-2-1-GO countdown before the timer starts (§11, ~2.6 s total,
  large animated number, scale/fade per step). Plainer `/record` entries
  still start on the button press (M19).
- A record-a-route flow (§8) reaches the shell from Home's empty state and
  the Routes tab's permanent "Record Route" action: a pushed full-screen flow
  that gates on GPS, records distance + time (no ghost — simpler than a
  race), then asks for a name and saves the route with this first attempt as
  its baseline PB. The finished activity is tagged to the new route so it
  appears in History and the route's attempt list (M18). The deterministic
  scenario timeline now walks the demo loop during route-less recordings so
  a route can actually be recorded on a fresh demo install; device-GPS
  recordings keep their own receiver timeline.
- Home is reworked around the race loop (§4–5): with a route catalog it shows
  a "READY TO RACE" hero — the featured route's name, distance, PB and a big
  "RACE YOUR BEST" button into the pre-run — above a truncated "Recent"
  activity list; on a fresh install it shows the "Your first race awaits."
  empty state whose "RECORD ROUTE" button opens the record flow. The full
  route catalog lives on the Routes tab, History stays the full activity view
  (M17).
- The navigation shell is reworked to **Home / Routes / History** tabs; the
  recording flow is a pushed full-screen route off Home's primary action
  (M16). A settings stub and the History tab take the space the Record tab
  used; the gear on Home opens Settings.
- A shared design system under `app/lib/core/ui/` — `PrimaryButton`,
  `EmptyState` (full + inline), `LoadingState`, `ErrorState`, `SectionHeader`,
  `StatRow`, `MetricDisplay`, `GapLine`, `SplitRow` and `tabular()` figures —
  replaces the per-screen re-implementations that had drifted (10/12/18/20 px
  button radii, duplicated gap lines and split rows across the complete /
  result / activity screens).

### Fixed

- `gps-engine discover` now tolerates invalid recordings the same way `map`
  and `benchmark` do: a GPX that fails to parse (e.g. non-monotonic
  timestamps) is reported on stderr and skipped, and the run continues;
  a corpus with no usable track still fails. The summary prints
  `Skipped files: N`.
- `gps-engine evaluate` now says what it needs instead of failing with a bare
  ENOENT: a missing `manifest.json` reports the path plus a hint that
  `evaluate` scores a *labeled* corpus (with the manifest shape and the
  synthetic corpus as an example) and points at `discover`/`benchmark`/`map`
  for unlabeled directories. It also loads only the recordings its manifest
  references, so an unreadable file that no labeled pair mentions no longer
  fails the run (and a large corpus is no longer parsed to score a few pairs);
  a referenced recording that is missing or invalid is still a hard error,
  because silently dropping it would corrupt the confusion matrix.
- The live map follows YOU from the very first fix. The native map's own
  startup camera event was being read as the runner panning away, which cleared
  the follow flag before the first follow had even run, so the camera stayed on
  the route's bounding-box centre (half a screen off, and a route-detail
  thumbnail opened unfitted) until the runner dragged the map. Camera events
  before the scene's camera has been applied are now ignored, and a move that
  lands on YOU is recognised as the app's own. The first camera application is
  also verified against the native visible region and re-applied if the
  platform's own camera restore undid it, since that restore lands after the
  style-loaded callback.
- The recenter button only appears when the runner actually pans away. It used
  to appear on the app's own camera moves — that same startup event, and every
  follow afterwards — which made a live run look as though it had lost the
  runner.
- The GPS acquisition gate no longer re-issues the permission request on every
  tick. `gpsAcquiring` ticks every 500 ms while Android's dialog is still open,
  and each tick started a fresh `requestPermission()`, so an unanswered dialog
  was re-shown indefinitely (Android logs "can request only one set of
  permissions at a time" and delivers an empty `grantResults` for each stacked
  request). Acquisition now runs once per gate entry, so answering the dialog —
  or dismissing it — lands the error screen as intended; RETRY still re-enters
  cleanly (`gps_recovery_test.dart`).
- The screens survive a raised **system font scale** (§7, §31). Label/value rows
  — the shared `StatRow` and the route detail's stat and attempt rows — now give
  the label the slack and let it wrap instead of pushing the value off the end
  of the row. At Android's 2.0× setting the route detail's stat row overflowed
  by 150 px; it was the only failure when the whole browse-and-race journey was
  pumped at 1.3× and 2.0×, which `responsive_test.dart` now does.
- The on-device record-a-route test waits for the saved screen to leave the
  navigation stack before asserting the Home tile. The shell is only revealed
  while that transition drains, and both screens render the route name in the
  same centred `titleLarge` style, so the assertion sampled mid-transition and
  found two (`device_gps_test.dart`).
- The on-device distance helpers in the integration harness read the meter
  label again. `_metersOrNull` took a raw `ValueKey`, which typed each call
  site's `const ValueKey('live-distance')` / `const ValueKey('record-distance')`
  as `ValueKey<dynamic>`; `ValueKey.==` rejects a mismatched type argument, so
  `find.byKey` never matched, `tester.any` was always false and every
  `displayedMeters` probe read a silent 0 — which timed out the demo suite's two
  "the distance to advance" tests on every emulator (the host suites read the
  key directly and never saw it). The parameter is a plain `Key` now, and
  `integration_helpers_test.dart` guards the helpers from the host, where the
  trap is otherwise invisible (`integration_test/support.dart`).
- Racing a route is entered the same way — Home's hero, a courses-tab card, a
  route detail's RACE YOUR BEST and the result's RACE AGAIN now `context.push`
  the `/race/:id` flow instead of replacing the navigation stack. With nothing
  beneath to pop, the race pre-race's AppBar showed no back button and the
  system back gesture exited the app, stranding the runner on the pre-race; it
  is pushed now, so back returns to where the race was started — Home, the
  courses tab, the detail page, or the result (`race_flow_test.dart`).
- The record-a-route flow is now a *pushed* full-screen route — Home and the
  Routes tab open it with `context.push` instead of `context.go`, which had
  replaced the navigation stack. With nothing beneath to pop, the flow's AppBar
  showed no back button and the Android system back gesture exited the app, so
  the prep screen trapped the runner with no way back to the main screen. It is
  pushed now (matching the router's stated "pushed full-screen flow on top of
  the shell" design), so the AppBar back button and the system back gesture
  return to the shell; onboarding still replaces, since it has no trail to keep
  (`record_route_test.dart`).
- Live GPS recording on Android no longer stops when the phone screen turns
  off. On API 31+ a backgrounded app (stopped activity) receives no location
  fixes, so while the device receiver is streaming, the recording controller
  now runs a foreground `location` service
  (`RecordingForegroundService`, driven over a
  `dev.neurieder.against_yesterday/recording` platform channel) that keeps a
  persistent "Recording your run" notification up for exactly as long as the
  stream lives — started on START/RESUME, dropped on PAUSE/FINISH. The service
  owns no GPS itself (the Dart geolocator stream still drives the recording);
  it only keeps the process foreground in the OS's eyes. Scenario and host
  runs never touch the channel (`recording_service_lifespan_test.dart`).
- The screen-off service is now *observable* and honest (phases 1–3 of
  `ideas/android_plan.txt`): startup reports a typed result — success,
  `permission-denied`, `location-disabled`, `not-allowed`, or a generic
  failure — recorded as a `BackgroundProtection` deliberately separate from
  the run status. A failed start no longer silently assumes protection: the
  live screen shows a "SCREEN-OFF RECORDING NOT PROTECTED" banner and the
  developer diagnostics add a `Foreground service` row, while the run itself
  keeps recording (screen-on GNSS never needed the service; the cause is
  logged with context). Lifecycle hardening: start/pause/resume/finish/
  dispose are idempotent, a finish while startup is still pending leaves no
  orphaned service (the in-flight start is superseded), and process death is
  explicitly unsupported — the service is `START_NOT_STICKY` so the OS never
  resurfaces a "Recording your run" notification for a recording that no
  longer exists. Verifies:
  `recording_service_lifespan_test.dart` (lifecycle, failure surfacing, no
  orphan, idempotency), `run_foreground_channel_test.dart` (native code →
  typed failure mapping), `live_run_protection_banner_test.dart`; full design
  and compatibility notes in `docs/android_foreground_recording.md`.
- Screen-off GPS recording now covers the two cases the foreground service
  alone could not: the app declares `ACCESS_BACKGROUND_LOCATION` and the
  native start fails with a typed `background-denied` on Android 10/11
  (API 29/30) when the user has not chosen "Allow all the time" — the
  foreground-service exemption only exists on Android 12+, so on 10/11 the
  UI now reports `BackgroundProtection.unavailable` instead of silently
  claiming protection that cannot exist. The recording service also holds a
  partial wake lock for the duration of a run (Doze cannot suspend the CPU
  underneath the fix pipeline) and asks once per install for the OEM
  battery-optimization exemption via `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`
  (Xiaomi/OnePlus/Samsung/Huawei-style power managers kill even foreground
  services at screen-off) — the standard tracker stack
  (`docs/android_foreground_recording.md`).
- A *free* device recording now reports the engine's own distance instead of a
  raw consecutive-fix sum or an over-eager dropout drop. The live path either
  fabricated the straight line `haversine(prev, this)` between every pair of
  raw fixes — so a spike became kilometres that were never run — or, after an
  earlier guard, dropped the chord across any gap wider than the engine's 60 s
  ceiling and stopped re-anchoring a spike, which stalled *all* later distance:
  a real 2.8 km track collapsed to a few dozen metres. The device driver now
  runs an incremental mirror of `gps-engine`'s two-pass track filter
  (`lib/engine/track_filter.dart`, `TrackFilter`): pass 1 ignores a fix the
  receiver marks worse than the 50 m `max_accuracy` or faster than the 500 km/h
  `max_speed`; pass 2 drops a fix only when *both* its neighbouring segments are
  implausible jumps (past `max_jump`, or an implied speed past `max_speed`),
  anchored on the last surviving point, so a re-acquisition teleport survives
  and only an isolated spike is removed. Distance and moving time are the
  geodesic axis of those survivors — exactly `ProcessingReport::distance_after`
  — so a GPS hole or a teleport keeps the ground the engine would, and a spike
  is retracted rather than stalling the run. Route runs are unchanged: they read
  the distance straight off the recognised geometry, which is absolute and
  already immune to both (`gps_edge_cases_test.dart`: `gps_dropout`,
  `gps_spike`; `track_filter_test.dart`).

### Changed

- Android release builds now ship one arm64-v8a APK with no `--split-per-abi`
  step: splitting a single ABI only changed the versionCode to 2001, which did
  not match the pubspec build number (1) or the F-Droid recipe, whose build
  failed on that mismatch. Gradle filters the packaged native libraries to the
  `--target-platform` Flutter was invoked with, so the APK is still arm64-only
  (and `ANDROID_ABI=x86_64` still works for an emulator).
- Route matching got a prepared-geometry fast path. `PreparedTrack` indexes a
  recording once (polyline, per-segment boxes, cumulative distances, 50 m
  length basis), `compare_prepared` / `compare_either_direction_prepared`
  compare two indexes, and `RouteCatalog` keeps one per route representative
  instead of re-deriving it for every comparison. A pair is rejected before any
  point loop by a bounding-box + start/end + length-ratio gate, pairs whose
  boxes never come within the lateral tolerance score exactly zero overlap, and
  the overlap and continuity metrics now share one projection pass instead of
  two. `gps-engine benchmark` compares each unordered pair once and prints a
  note when it is an unoptimised debug build. On the 2063-file Geoprivacy
  corpus (1985 valid tracks) discovery + the 1985² pairwise matrix now take
  57 s in release (about 7 minutes in a debug build) instead of tens of hours;
  the reported metrics are unchanged (a regression test checks them against a
  direct recomputation).
- The live run screen now leads with the **PB gap** (§2, checklist 1): the gap
  is drawn at its full hero size in the whole row left over, with the distance
  demoted beside it instead of the gap being squeezed into a fixed 168 px box
  next to a larger distance. A free run — no ghost to race — keeps distance as
  the hero readout, and the gap still scales down rather than wrapping on the
  narrowest phones (a "+1:08:21" gap at 320 px). See `live_run_hero_test.dart`.
- The live run's **FINISH** now asks first: a confirmation dialog ("Finish this
  run?") offers *Keep running* and *Finish*, so a stray tap while the phone is
  in hand mid-stride can no longer end the run. Confirming ends the run exactly
  as before — the firm haptic simply moved from the tap to the confirmation —
  and the on-device suites end a run through the shared `finishAndConfirm`
  helper. See `ui_state_test.dart`.
- The engine's GPS speed ceiling was raised from 90 km/h to 500 km/h, so the app
  records cars and trains instead of mangling them. `FilterConfig::max_speed`
  (default) and its Dart mirror (`TrackFilterConfig.maxSpeedMps`) both use it: a
  fix the receiver reports faster than 500 km/h is ignored, and a step implying a
  faster-than-500 km/h movement is a jump. 90 km/h sat *below* a motorway or a
  high-speed train — every interior fix of such a track was rejected, collapsing
  its distance to the end-to-end chord — while 500 km/h still clears every road
  and rail vehicle (high-speed rail included) and stays below a genuine GPS
  artifact. The live spike-hold now triggers on the whole *jump* rule rather than
  the speed rule alone, so a large-but-slow isolated jump (a 680 m spike) is
  still held back until the next fix refutes it, and the pace readout is
  suppressed for any step the filter is withholding (never a phantom pace). The
  route-matching recipe (`standard_pipeline` and the CLI's
  `compare`/`discover`/`evaluate`) keeps a tighter 90 km/h denoiser via
  `FilterConfig::matching()`: it is measured on run/ride recordings and is
  sensitive to the spikes a car/train ceiling would let through. The engine's
  `gps_jump` fixture now displaces its outliers past the 200 m jump ceiling, so
  it still exercises the spike rule under the broader default. `gps_fixtures.dart`
  is unchanged; see `track_filter_test.dart` and the engine's `filtering.rs`.
- The record-a-route screen's TIME is now a wall-clock stopwatch: it starts on
  START RECORDING, pauses with PAUSE and resumes with RESUME, so the timer
  reads a live value even while the runner stands still — no more watching
  `0:00` on a parked phone and thinking the recording is broken. Distance and
  pace stay motion-gated, and the saved baseline PB is still the moving time,
  now labelled MOVING TIME on the name-and-save screen so the two figures are
  not confused.
- Real-GPS recordings now gate movement on the ground the receiver actually
  covered. A fix must clear a 0.5 m/s motion floor (measured between fixes, or
  a receiver-reported speed corroborated by matching displacement) before it
  adds moving time, distance or pace. A parked phone — even one serving a
  stale cached speed — freezes moving time, keeps distance at zero and shows
  "— /km" instead of a phantom cruise pace, while still buffering the raw
  fixes for the persisted track.
- The app no longer ships pre-recorded demo data. The route catalog and
  activity history start empty on a fresh install — users build both by
  finishing runs. Recording without a route is always a free run (no synthetic
  ghost geometry) in every mode; host tests and the E2E seed their own
  fixtures through `app/test/test_catalog.dart`. The deterministic fake GPS
  timeline and the River Loop engine fixture remain for host/test exploration.
- The live run can now record the phone's **real GPS**. A build with
  `USE_DEVICE_GPS=true` streams 1 Hz fixes from the geolocator plugin into the
  recording controller, so position, distance, pace, the raw-fix buffer and the
  persisted track all come from the receiver (Android `ACCESS_FINE_LOCATION`,
  iOS `NSLocationWhenInUseUsageDescription`). On a recognised route the live
  fix snaps onto that route's geometry for the ghost gap (never rewinding
  accumulated distance); an unrecognised line accumulates ground distance as a
  new route. Refused services/permission surface as the recoverable recording
  ERROR state. Without the define the app keeps the deterministic demo
  timeline — the host/test/E2E default — and `make build`, `make install` and
  `make build-release` pass the define so installed phone artifacts record
  real GPS. The diagnostics GPS section names the live source.
- The engine is now auto-selected at build time instead of defaulting to the
  fake. A build whose native `libgps_engine.so` loads (the Android cdylibs
  bundled into the APK by `app/tool/build_rust_engine_android.sh`, or a host
  library pointed at with `GPS_ENGINE_LIB`) runs the real `gps-engine`
  pipeline; a build without it falls back to the deterministic
  `FakeEngineService` demo. `USE_RUST_ENGINE` stays meaningful as a tri-state
  flag — unset means auto, `true` requires the Rust engine (a missing library
  becomes a startup error, as CI uses for the FFI suites), `false` always uses
  the fake. `make install` and `make build-release` now run the Android
  cross-compile first, so a device artifact carries the real engine by
  default.
- The project is now called **Against Yesterday** (previously `gps_app`). The
  repository and every user-visible string — Android launcher label, Flutter
  and Linux GTK window titles, iOS bundle name — carry the new name. The
  pubspec package became `against_yesterday`, so all imports moved to
  `package:against_yesterday/…`; the `GpsApp` widget class became
  `AgainstYesterdayApp`; and the platform identifiers moved out of the
  `dev.gpsapp.*` namespace into `dev.neurieder.against_yesterday` (Android
  applicationId/namespace, Linux `APPLICATION_ID`) and
  `dev.neurieder.againstyesterday` (iOS bundle IDs), which also re-identifies
  where the app installs.

### Fixes

- Installed phone artifacts could not download offline maps: the device build
  targets (`make build`/`install`/`build-release`) never passed
  `MAP_VIEW=true`, so the app rendered with the painter and the route-detail
  download button plus the Settings region list never appeared. They now build
  with `MAP_VIEW=true` (alongside `USE_DEVICE_GPS=true`).
- Release/sideloaded APKs declared no `android.permission.INTERNET`, so the
  MapLibre map could not fetch its style document or tiles (and region
  downloads would fail); the main manifest now declares it explicitly. Debug
  builds inherited it automatically, which is why this only bit installed
  builds.
- Only the run's activity detail (reached from History) drew through the
  MapLibre seam; the route-detail course map still used the self-contained
  painter, so on a phone the Routes tab showed a dark polyline panel with no
  map. The route thumbnail now renders through `MapSurface` too, so device
  builds draw it with MapLibre exactly like the activity track and the live
  run (host/test builds keep the painter).
- Attempt dates were labelled from *elapsed* time rather than calendar days, so
  on a daylight-saving day — when consecutive local midnights are 23 hours apart
  — a date that was clearly yesterday came out as "Today". Labelling now
  compares year/month/day fields in UTC (`calendarDayDifference`), where every
  day is 24 hours, so the result never depends on the machine's timezone or on
  a transition falling between the two dates. CI runs the date tests a second
  time under `TZ=Europe/Berlin` so the 23-hour day is actually exercised.
- `route_library_test.dart` pinned the attempt list to the label `Yesterday`,
  but the seeded activity is a fixed 26 hours old, so between 00:00 and 02:00
  the app correctly renders an absolute date and the test failed — a nightly CI
  flake. The label formatting is now `dateLabelFor(d, {now})` with an
  injectable clock, the widget test asserts a valid label shape, and four unit
  tests cover the relative/absolute branches directly.
- `rust_engine_test.dart` declared `late RustEngineService? engine`, so when the
  `cdylib` was absent the intended `markTestSkipped` path instead threw
  `LateInitializationError` — six hard failures on any machine without a Rust
  build. The tests now skip cleanly (and CI builds the `cdylib` so they run for
  real).
- CI: the `flutter` job now runs `cargo build --release -p gps-engine` before
  `flutter test`, so the FFI suites execute against the real engine rather than
  skipping. The `android-engine-lib` job no longer uses
  `android-actions/setup-android@v3`, which fails on the current runner image
  ("Wrong version in preinstalled sdkmanager"); it relies on the image's
  preinstalled SDK/NDK and logs what it found. The on-device job downloads the
  verified x86_64 `cdylib` from that matrix job instead of rebuilding it.
- Finishing a run (FINISH, or DONE on the summary) used to complete on the
  *next* 500 ms timer tick; dismissing in the finishing→complete gap cancelled
  the timer and re-armed a fresh session, so the finished run was dropped
  without saving — a race the KVM/software-GPU CI emulator hit reliably
  ("the finished run never appears as a third Home tile"). `finishRun()`
  completes synchronously now, so the background save starts the instant the
  user finishes and no longer depends on a tick surviving until dismissal.

### Tooling

- **Release checklist.** `docs/release_checklist.md` turns the plan's eight
  release-acceptance gates into an actionable list, mapping each gate to the CI
  job or test suite that covers it and marking the device-only items, plus the
  manual device matrix and the endurance, battery, storage-full,
  upgrade-over-existing-data, and release-APK smoke checks.
- **Fixed-outcome race tests.** `test/race_fixtures.dart` adds a
  `LinearGhostEngine` whose reference time is exactly `distance / speed`, so a
  scripted fix timeline pins the ghost gap's sign and magnitude instead of
  accepting either result; `test/race_outcomes_test.dart` covers ahead, behind,
  and the distance-scaled magnitude, and asserts the completion header for
  ahead (NEW PERSONAL BEST), behind, an exact PB tie (RUN COMPLETE, since a PB
  needs a strictly negative gap), and no ghost. The screen-lock, background,
  and process-teardown transitions are each pinned in `test/lifecycle_test.dart`
  as well.
- **Wider Android matrix.** The CI emulator job runs the full journey on API 34
  and, in parallel, a new `--smoke` subset (the record-and-save journey) on API
  24, the oldest supported release; a new `nightly.yml` adds API 36 and a
  repeated run to surface flakes. `tool/android_integration_test.sh --smoke`
  backs the old-API job.
- **Deterministic GPS edge-case suite.** `test/gps_fixtures.dart` gives the
  device-mode tests named receiver timelines with independently computed
  expectations, and `test/gps_edge_cases_test.dart` drives them through the
  recording controller: a still phone and sub-meter jitter add no distance, a
  duplicate coordinate or timestamp cannot prove motion, a 30 s outage adds
  nothing until fixes resume, a stale cached first fix is ignored, poor
  accuracy is flagged while the movement still counts, missing sensor fields
  are handled, a date-line crossing does not fabricate a planet-sized jump, a
  high-latitude zonal walk keeps its true length, leaving a route raises the
  off-route signal, and a rapid start/pause/resume/finish persists exactly one
  run.
- **The on-device harness fails loudly instead of quietly.** A missing
  `USE_DEVICE_GPS` now trips `REQUIRE_DEVICE_GPS` (set by the device-GPS
  suite) rather than skipping every test green; the integration suite's
  distance labels fail on an unreadable value instead of parsing to a silent
  `0`; each suite uninstalls the app first so a run cannot inherit the
  previous one's saved routes, history or snapshot; and the emulator boot and
  `flutter test` runs carry explicit timeouts. On failure the harness keeps
  the app log, a screenshot and the location/permission dumps under
  `app/build/integration-artifacts/<suite>/`, which CI uploads with
  `if: always()`. The `android-integration-test` job also gets a
  `timeout-minutes` and a pinned `google_apis` emulator image. The staged
  plan behind this lives in `specification/android_test_plan_adoption.txt`.
- **Deterministic Android NDK.** `build_rust_engine_android.sh` no longer
  picks "the newest installed NDK" (which depended on directory order and moved
  with the runner image). It now resolves, in order: `ANDROID_NDK_HOME`,
  `ANDROID_NDK_VERSION`, or a single unambiguous install — and fails with
  guidance when none of those holds. CI installs and exports
  `ANDROID_NDK_HOME=28.2.13676358`, the version `flutter.ndkVersion`
  hardcodes and Gradle therefore requires, and reports the Android SDK, NDK and
  Rust versions before cross-compiling.
- `app/tool/build_rust_engine_android.sh` cross-compiles the `gps-engine`
  `cdylib` for Android (arm64-v8a and x86_64 by default, API 24) using the NDK
  clang linker and installs it into `app/android/app/src/main/jniLibs/<abi>/`,
  so `--dart-define=USE_RUST_ENGINE=true` builds resolve the bare library name
  `libgps_engine.so` through the platform loader. Previously the Android +
  native-engine build had no documented or automated path.
- Fixed `app/tool/android_integration_test.sh` consuming its first argument as
  the AVD name unconditionally, which made it impossible to pass any flag
  through to `flutter test` (for example `--dart-define=USE_RUST_ENGINE=true`).
  A leading non-flag argument still names the AVD; `ANDROID_AVD` and
  `ANDROID_SERIAL` now override the AVD and serial.
- CI: a new `android-engine-lib` matrix job cross-compiles the `cdylib` per
  Android ABI and checks the complete 33-symbol `gps_*` export set that the
  Dart FFI layer binds. PRs now run one native-engine smoke on API 34 with
  `USE_RUST_ENGINE=true` and a software-GPU emulator; the wider on-device
  matrix (API 24/34/36, real receiver, permissions, process death, MapLibre)
  remains in `nightly.yml`.
  The FFI boundary also has proptest and Miri coverage.
- **Skips are not a silent fallback in CI.** The Rust FFI suites skip
  themselves when the `cdylib` is unbuilt, which is right locally but would let
  a misconfigured CI job go green with less coverage than it advertises. They
  now take `--dart-define=REQUIRE_RUST_ENGINE=true` (set by the `flutter` job)
  and fail instead, naming the exact build command to run.

### Licensing

- The whole repository (`gps-engine` crate and Flutter app) is licensed under
  **`AGPL-3.0-or-later`**: SPDX id in the workspace `Cargo.toml` (inherited by
  the crate) and in `app/pubspec.yaml`, with the full text added as `LICENSE`
  at the repository root.
- The grant is now stated everywhere it can be: all 128 hand-written source
  files (Dart, Rust, Kotlin/Gradle, shell, iOS and Linux runner code) open with
  `Copyright (C) 2026 David Neurieder` and
  `SPDX-License-Identifier: AGPL-3.0-or-later`, and `app/README.md` and
  `rust/gps-engine/README.md` gained the License sections they lacked.
  `LICENSE` itself stays the verbatim AGPL-3.0 text — it can only say
  "version 3"; the "or later" is what the SPDX id records.

### M15 — Real-world reliability

**Rust engine (`gps-engine`)** — the raw-GPS quality pipeline and its replay
safety net:

- **`gps` module** — `GpsFix`/`GpsTrace` with a hand-rolled JSON codec (no
  serde): the trace normalizes late/out-of-order fixes, then filters by dropped
  duplicates, first-fix sink, accuracy, jump distance, gap and impossible speed
  (`FilterReason`), while every raw sample is retained with its
  accepted/rejected decision (`GpsQuality` grading). JSON is
  panic-free on arbitrary bytes and idempotent (round-trip proptest).
- **Replay fixtures** — `examples/generate_fixtures.rs` writes five
  deterministic raw-GPS fixtures (`tests/fixtures/`): clean loop, jitter,
  jump, dropout, out-and-back. `tests/gps_torture.rs` replays each through the
  pipeline and asserts acceptance audit, route coverage and corridor
  invariants; `tests/gps_properties.rs` fuzzes the parser and the audit
  invariant.
- **Ghost geometry invariants** — `GhostSnapshot` with distance, elapsed
  current/PB, gap, ahead/behind and a sample-spacing `confidence`
  (`conf_at_<10 m = 1.0`, `>60 m = 0.0`), plus interpolation proxy tests.
- **Continuity-aware matching** — `ContinuityConfig` (speed-bounded forward
  window with a max backtracking tolerance; `best_forward_candidate`)
  eliminates nearest-point jump artifacts on out-and-back routes, exposed as
  `MatchScore.continuity` (deliberately not folded into `overall_score`).
- Test counts are updated in the README; `cargo clippy --all-targets` and
  `cargo fmt --check` stay clean.

**Flutter app** — developer diagnostics (M15 Phase 10):

- `DEV_TOOLS` build gate (`--dart-define=DEV_TOOLS=true`); a bug-report button
  floats on the shell and opens `/dev/diagnostics`, always route-registered.
- `DiagnosticsScreen` — live readout of ENGINE (fake vs Rust + version), GPS
  (raw fix, quality, pace), TRACK (elapsed/distance/session points), ROUTE,
  GHOST (ahead/behind gap) and PERSISTENCE (recovery snapshot availability).
- One-tap **Export run as fixture JSON** copies the in-flight track (or the
  most recent saved run) in the M15 fixture schema, so a real-GPS bug can be
  pasted into `tests/fixtures/` and replayed (Phase 6/12 workflow).
- `LiveRunState` carries `startedAt` for diagnostics; `EngineService` exposes
  `engineDescription`.
- Tests: `test/diagnostics_test.dart` (gate, engine identity, live GPS/TRACK/
  GHOST readout, backgrounded snapshot, clipboard export). Flutter suite now
  159 tests.

### M15.10 — Diagnostics & fixture reliability

**Rust engine (`gps-engine`)** — fixture-schema hardening:

- `schema_version: 1` is written by `Fixture::to_json`/`GpsTrace::to_json` and
  validated by `Fixture::from_json`: legacy versionless fixtures still parse,
  newer versions are rejected with an actionable message.
- Optional sensor fields may be explicit JSON `null` (equivalent to missing),
  matching the Flutter exporter's self-describing output.
- `tests/gps_schema.rs` pins the contract — including the exact document the
  Flutter exporter emits — and `tests/gps_pipeline.rs` exercises the whole
  raw → filter/quality → continuity projection → ghost pipeline.
- Fixtures regenerated with `schema_version`.

**Flutter app** — raw-fix retention and honest exports:

- `GpsFix` raw observations are retained for the whole session
  (`RecordingController.currentFixes()`) and persisted additively with the
  completed `Activity` (`raw_fixes`), instead of keeping only the derived 25 m
  track.
- `fixture_export.dart` consumes the raw `GpsFix`es, writes `schema_version`,
  and emits missing sensor fields as explicit `null`; it never fabricates
  accuracy/altitude/speed/bearing (the old constant defaults are gone).
- Export refuses, with an explicit message, when no route geometry is
  available — demo geometry is never silently substituted. A privacy warning
  guards the clipboard copy, and the diagnostics screen reads one
  `DiagnosticsSnapshot` aggregate instead of probing repositories.
- `/dev/diagnostics` is gated in the router as well as in the shell.
- Tests: `test/fixture_export_test.dart` (schema, empty/single/multiple/
  out-of-order traces, absent fields, poor accuracy, large trace) and expanded
  `test/diagnostics_test.dart` (route gate, privacy cancel/confirm, route-less
  refusal). Flutter suite now 169 tests, and it is engine-agnostic: the same
  169 pass against the real Rust engine
  (`--dart-define=USE_RUST_ENGINE=true --dart-define=GPS_ENGINE_LIB=…`).

---

- **Test expansion** (per `ideas/test_plan.txt`) — Flutter suite grows from 89
  to 153 tests, closing behavioural gaps:
  - `test/state_machine_test.dart` — invalid transitions are strict no-ops
    (pause/finish before running, resume while running, double-pause,
    double-finish, second `beginRun`, `ensureSession`, resume-after-completion),
    GPS quality reduced→good through acquisition, distance/pace invariants at
    the loop seam.
  - `test/pause_resume_test.dart` — paused time never counts toward moving time
    or distance (multi-pause, immediate-pause, 1-second run, resume/immediate
    finish).
  - `test/persistence_recovery_test.dart` — snapshot cleared on finish,
    stale/unknown `routeId` resumes safely on river-loop geometry, headless
    runs clamp at `polylineMeters(riverLoop)`, malformed/missing/null snapshot
    documents degrade to `null`, corrupt history falls back to seeds.
  - `test/geometry_invariants_test.dart` — haversine symmetry/non-negativity/
    known reference (1° ≈ 111.19 km)/antimeridian/poles ≈ π·R; polyline
    monotonicity; `pointAlongPolyline` boundaries.
- `test/splits_boundary_test.dart` — 0.999/1.000/1.001 km thresholds,
    margin-beating the PB flips every delta negative, per-split pacing honesty.
- **UI state coverage** (`test/ui_state_test.dart`, plan Phase 11) — what the
  record flow *shows* at every phase: START disabled + hourglass while
  acquiring, controls flipping running→PAUSE / paused→RESUME, completed showing
  neither pause nor finish, and rapid pause/resume switching converging on a
  coherent state.
- **Lifecycle hygiene** (`test/failure_injection_test.dart`, plan Phase 14) — an
  active run must not leak its 2 Hz ticker into a disposed provider; regression
  guard for the on-device relaunch scenario.
- **Failure injection** (`test/failure_injection_test.dart`, plan Phase 13) —
  a dead storage backend and failing route matching must degrade safely. Fixes
  landed in `persistence/` and the controller:
  - storage reads/writes are best-effort (`_readBestEffort` /
    `_writeBestEffort`): a failed disk write no longer surfaces as an unhandled
    async exception from snapshots, finishes, or dismissals; the in-memory
    repositories stay authoritative.
  - repository `build()`s also catch `TypeError` (valid JSON, wrong shape), so
    malformed-but-parseable documents fall back to seeds instead of exploding.
  - `_persistCompletedRun` catches the whole persist pipeline (including a
    failing engine `matchRoutes` on headless finishes) and re-emits the
    completed summary with `hasUnsavedData` set rather than crashing.
- **Integration tests** — on-device E2E suite (`integration_test/app_test.dart`):
  full run journey (Home → START → pause/resume → finish → result → history),
  route-library browsing, and an interrupted-run restore across app relaunch
  (Phase 12: background snapshot → process death → resumed distance grows and
  completing clears the snapshot). Verified green on a real Samsung device and
  an Android 16 (x86_64) emulator.
- **Android emulator runner** — `app/tool/android_integration_test.sh` boots a
  headless AVD (default `test_phone`) and runs the suite against it; CI gained
  a `flutter analyze`/`flutter test` job and an `android-integration-test` job
  (`reactivecircus/android-emulator-runner`).

---

## 2026-09-14

- Settings → About now shows the real installed app version (via
  `package_info_plus`).

### Changed

- A fresh install opens directly on the Routes screen (the first-launch intro
  flow was removed); the one-time location rationale before a run remains.
- Android/iOS/Linux app identity renamed from the personal
  `dev.neurieder.against_yesterday` namespace to `app.against_yesterday`
  (applicationId/namespace, Kotlin package, platform channel names, iOS bundle
  identifiers, Linux application id).
- Refreshed the launcher/app icon (Android mipmaps, iOS AppIcon set, docs and
  fastlane icons).
- Android builds now produce split-per-ABI APKs (`--split-per-abi`) for smaller,
  per-device artifacts with distinct versionCodes (F-Droid-friendly).
- Release builds are unsigned and the Android NDK is pinned (`28.2.13676358`)
  with the Rust Android engine build preferring the same pinned NDK, improving
  reproducibility for F-Droid; local/distribution signing can be applied to the
  unsigned APKs or via a Gradle signing config.
- `make clean` also removes installed Android Rust engine libraries from
  `app/android/app/src/main/jniLibs/`.
- The Linux desktop no longer persists map tiles/offline regions (on-demand
  rendering only); device/MapLibre offline-map behavior is unchanged.

### Fixed

- Primary action buttons (e.g. “RACE YOUR BEST”, “RACE AGAIN”) render with
  readable foreground contrast instead of white-on-white in the dark theme.
- Native launch/splash screens use a black background in dark system mode on
  Android (including API 31+ `windowSplashScreenBackground`) and adapt on iOS.
- Offline-region availability test aligned with Linux desktop map persistence
  being disabled.

### M14 — Polish

- **Animations** — record-flow phases crossfade and slide between pre-run /
  live / complete; the PAUSED overlay fades in and out; the PB gap color flips
  crossfade instead of snapping; the run-complete headline springs in
  (`easeOutBack`).
- **Haptics** — tactile feedback on START, PAUSE/RESUME, FINISH, VIEW RESULT,
  DONE, and route/activity card taps.
- **Accessibility** — spoken semantic labels for the PB gap and map markers
  (decorative text excluded); raised muted-text contrast to WCAG-AA on both
  surfaces; theme-scaled text on the START button, GPS pill, and map label.
- **Error handling** — engine/preparation failures surface as a real error
  state (previously never emitted) with a `Try again` recovery path.
- **Empty & loading states** — inline empty hints on Home for no activities /
  no routes; an hourglass GPS cue while acquiring a fix.
- **Battery & performance** — `RepaintBoundary` isolates the live map layer so
  2 Hz tick repaints don't bleed into the rest of the UI.

### M13 — Background recording

- Wall-clock (drift-free) elapsed timing via `package:clock`, so throttled or
  suspended background timers can't inflate pace.
- `WidgetsBindingObserver` lifecycle forwarding on `GpsApp`; backgrounding
  snapshots the run immediately, foregrounding resyncs the clock.
- Interrupted-run recovery: `RunSnapshot` (status, started-at, moving time,
  distance, loop, route) is persisted and resumed on next launch.
- Tests: `test/lifecycle_test.dart` (snapshot round-trip, throttled snapshots,
  lifecycle snapshot, resume/dismiss semantics, end-to-end backgrounding).

### M12 — Route library

- Routes tab with course cards (silhouette, runs count, PB) and route detail:
  static map, PB / Average / Last stats, a performance bar chart with a dashed
  PB baseline, and attempt history (`Today` / `Yesterday` / date labels).
- `computeRouteStats` merges seeded counters with real attempt history.
- Tests: `test/route_stats_test.dart`, `test/route_library_test.dart`.

### M11 — Results

- Run-complete interstitial with `NEW PERSONAL BEST` detection, VIEW RESULT
  and DONE actions.
- Result screen with per-km splits — cumulative deltas against the PB — plus
  activity detail from Home history.
- Split logic in `features/result/application/splits.dart`.
- Tests: `test/splits_test.dart`, extended `recording_flow_test.dart`.

### M10 — Persistence

- Repository layer over a pluggable store: `JsonFileStore` (device),
  `MemoryPersistenceStore` (tests), `NoopPersistenceStore` (default).
- Finished runs saved as activities; routes and history loaded reactively.
- Activity icons link to their detail screen from Home.

---

## 2026-09-13

### M9 — Rust integration

- `RustEngineService` FFI bridge over the `gps-engine` crate (`cdylib`).
- `EngineService` abstraction consumed everywhere; build-time switch via
  `--dart-define=USE_RUST_ENGINE=true` and `GPS_ENGINE_LIB`.
- Ghost preparation, route matching, and recording generation work with either
  engine behind the same facade.

### M8 — Map

- Self-contained `RouteMap` painter: route trace, travelled portion, YOU and
  PB-ghost markers, follow camera, pan, and a `Recenter` button.

### M7 — Live run UI

- Live screen: distance, moving time, pace, the hero PB gap, pause/resume and
  finish controls, plus a GPS-quality pill.

### M6 — Recording state machine

- `RecordingController` (Riverpod `Notifier`) implementing
  `preparing → gpsAcquiring → ready → running ⇄ paused → finishing → completed`.

### M5 — Home

- Greeting, "Start a run" primary action, route cards and recent activities.

### M2–M4 — Foundations

- **M4** — deterministic `FakeEngineService` (seeded, reproducible tracks) so
  the UI is fully buildable without the real engine.
- **M3** — local domain models: `Route`, `Activity`, `Attempt`, `Ghost`,
  `GhostState`, `LiveRunState`, `RunStatus`, plus `Distance`/`Elapsed`/`Speed`.
- **M2** — design system: semantic colors (AHEAD/BEHIND/PB/GPS WARNING),
  typography, spacing, cards/buttons, and the `PerformanceGap` component.

### M1 — Shell

- App root, theme, shell navigation (Home / Record / Routes), go_router
  routing, and Riverpod dependency injection.

---

## 2026-09-12 … 2026-09-13 — Rust engine (`gps-engine` v0.1)

Work on the standalone engine that later powers the app (M9):

- **GPX input & matching** — GPX ↔ Track adapter (RFC 3339 times, Garmin speed
  extension), pairwise route matching with structured `MatchScore`
  diagnostics.
- **Route discovery & canonicalization** — cluster recordings into routes and
  derive one robust canonical route per cluster.
- **Performance & ghost** — GPS → route distance → elapsed-time projection
  (`time_at`/`distance_at`), pointwise `ComparisonPoint`s, and the PB-vs-live
  `GhostState` duel.
- **CLI** — `inspect`, `process`, `compare`, `discover`, `evaluate`,
  `benchmark`.
- **Quality** — property-based testing (`proptest`), a synthetic labeled
  corpus (`testdata/synthetic/` + `manifest.json`), an `evaluate` example that
  reports the confusion matrix (precision 1.000, recall 0.778 at defaults), a
  benchmark harness, GPX robustness tests (parser never panics), and 179
  passing tests.