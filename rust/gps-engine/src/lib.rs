// Copyright (C) 2026 David Neurieder
// SPDX-License-Identifier: AGPL-3.0-or-later

//! A standalone GPS engine for track processing, route matching, and ghost
//! racing.
//!
//! The crate is intentionally pure and deterministic: the same input always
//! produces the same output, with no platform, network, or database
//! dependencies.
//!
//! The conceptual pipeline is:
//!
//! ```text
//! GPX → Track → process (filter / simplify / resample) → Route
//!     → Attempt → Performance → Ghost
//! ```
//!
//! For C consumers, `include/gps_engine.h` and `docs/capi_v1.md` document the
//! ABI v1 wire format; check `gps_capi_abi_version()` before making requests.
//!
//! ```rust
//! use gps_engine::prelude::*;
//!
//! let points: Vec<TrackPoint> = (0..40)
//!     .map(|i| {
//!         let timestamp = Timestamp::from_unix_ms(1_700_000_000_000 + i * 1_000);
//!         let coord = Coordinate::new(52.5 + i as f64 * 0.0001, 13.4).expect("valid coordinate");
//!         TrackPoint::new(timestamp, coord)
//!     })
//!     .collect();
//! let track = Track::new(points).expect("valid track");
//! let (filtered, _report) = filter(&track, &FilterConfig::default());
//! let simplified = simplify(&filtered, &SimplifyConfig::default());
//! let geometry = simplified.points().iter().map(|p| p.coordinate()).collect();
//! let route = Route::new(geometry).expect("valid route");
//! let reference = Attempt::from_track(&simplified, &route);
//! let current = Attempt::from_track(&filtered, &route);
//! let ghost = Ghost::new(reference, current);
//! assert!(ghost.state_at_distance(Distance::from_meters(50.0)).is_some());
//! ```

#![deny(unsafe_code)]
#![deny(clippy::undocumented_unsafe_blocks)]
#![warn(missing_docs)]
#![warn(rust_2018_idioms)]

// Safety policy: the crate core is `unsafe`-free (denied). The single
// exception is the [`capi`] module, which must touch raw pointers at the
// FFI boundary; every unsafe block there carries a documented SAFETY note,
// enforced by `clippy::undocumented_unsafe_blocks`.

/// Convenient re-exports for the standard `GPX → Track → Route → Attempt → Ghost`
/// pipeline. Import with `use gps_engine::prelude::*;`.
pub mod prelude {
    pub use crate::attempt::{Attempt, AttemptAxis, AttemptSample};
    pub use crate::geo::Coordinate;
    pub use crate::ghost::{Ghost, GhostSnapshot, GhostState};
    pub use crate::gpx::{parse_gpx, read_gpx, read_gpx_file, write_gpx, write_gpx_file};
    pub use crate::route::{MatchConfig, MatchScore, Route, compare, compare_either_direction};
    pub use crate::track::{
        FilterConfig, MovingConfig, SimplifyConfig, Track, TrackPoint, filter,
        resample_by_distance, simplify,
    };
    pub use crate::units::{Distance, Duration, Speed, Timestamp};
}

/// Uncertainty-aware estimation contracts (additive, no behavior change).
pub mod estimate;

/// Typed errors produced by the engine.
pub mod error;

/// Optional constant-velocity estimation and shadow-mode outlier gating.
pub mod filtering;

/// Raw GPS ingestion and per-sample quality (M15).
pub mod gps;

/// Geographic primitives: coordinates, distance, bearing, interpolation,
/// polylines, and projection.
pub mod geo;

/// GPS activity model: [`TrackPoint`] and validated [`Track`], plus track
/// statistics and processing (filtering, simplification, resampling).
pub mod track;

/// Track analytics derived from a validated [`Track`].
pub mod analytics;

/// Stateful live-run recording driven by raw fixes.
pub mod live;

/// GPX track input: adapter from GPX XML documents to validated [`Track`]s.
pub mod gpx;

/// Canonical polyline routes with a stable distance axis.
pub mod route;

/// A recording reduced to the route axis: distance ↔ elapsed time, plus
/// pointwise performance comparison between two attempts.
pub mod attempt;

/// Race a live attempt against a reference (PB) attempt.
pub mod ghost;

/// `#[no_mangle] extern "C"` bridge for the Flutter app's FFI layer (M9).
#[allow(unsafe_code)]
#[cfg(not(doc))]
pub mod capi;

/// Synthetic GPS generation: deterministic test tracks from clean routes.
pub mod synthetic;

/// Standard processing pipeline and labeled-corpus evaluation (§33/§38–40).
pub mod evaluate;

/// Quantitative GPS quality metrics scored against synthetic ground truth.
pub mod quality_metrics;

/// Deterministic replay of recorded GPS traces.
pub mod replay;

/// Self-contained HTML map rendering for inspecting tracks in a browser.
pub mod viz;

/// Domain value types: [`Distance`], [`Duration`], [`Speed`], [`Timestamp`].
pub mod units;

pub use attempt::{
    Attempt, AttemptAxis, AttemptError, AttemptSample, MovingAxisConfig,
    performance::{
        ComparisonConfig, ComparisonPoint, PerformanceComparison, compare as compare_performances,
    },
};
pub use error::{GeoError, GpxError, RouteError, TrackError, TrackField};
pub use estimate::{
    Confidence, DistanceBreakdown, MotionState, PositionEstimate, TangentCovariance,
    VelocityEstimate,
};
pub use evaluate::{ConfusionMatrix, LabeledPair, evaluate, parse_manifest, standard_pipeline};
pub use filtering::{
    AdaptiveCursor, AdaptiveEstimator, AdaptiveReport, AdaptiveResult, EstimatedFix,
    EstimatorConfig,
};
pub use geo::{Bearing, Coordinate, PolylineBounds, Projection};
pub use ghost::{
    Ghost, GhostSnapshot, GhostState, confidence_for_spacing, live_ghost_gap, live_ghost_snapshot,
    sample_spacing_at,
};
pub use gps::{
    Fixture, GpsFix, GpsQuality, GpsTrace, ProcessedSample, RejectionReason, TrackProcessing,
};
pub use gpx::{parse_gpx, read_gpx, read_gpx_file, write_gpx, write_gpx_file};
pub use live::{
    LiveConfig, LiveGhost, LiveGhostSnapshot, LiveMatchStatus, LiveRecorder, LiveSnapshot,
};
pub use quality_metrics::{
    QualityMetrics, QualityReport, QualityScenario, ShadowQualityMetrics, benchmark_scenarios,
    score as score_quality,
};
pub use replay::{ReplaySession, ReplaySnapshot, ReplayState};
pub use route::{
    CanonicalError, CanonicalizeConfig, ContinuityConfig, ContinuousProjection, DiscoveredRoute,
    MatchConfidence, MatchConfig, MatchScore, MatchStatus, MatchStep, PreparedTrack, Route,
    RouteCatalog, RouteMatcher, RouteObservation, RoutePoint, TrackAddition, canonicalize, compare,
    compare_either_direction, compare_either_direction_prepared, compare_prepared, compare_with,
};
pub use synthetic::{GroundTruthSample, SyntheticResult};
pub use track::{
    CursorConfig, ElevationBreakdown, ElevationConfig, FilterConfig, FilterCursor, FilterReason,
    MovingConfig, ProcessingReport, RollingPace, RollingPaceConfig, RollingPaceSample,
    RouteSegment, RouteSegmentComparison, SegmentComparison, SegmentError, SimplifyConfig, Track,
    TrackPoint, TrackSegment, compare_route_segments, compare_segments, filter, filter_detailed,
    resample_by_distance, route_segments, segments, simplify,
};
// Common aliases for the sectionwise comparison API.
pub use track::segments::compare_segments as compare_sectionwise;
pub use track::segments::compare_segments as compare_sections;
pub use track::segments::compare_segments as section_compare;
pub use track::segments::compare_segments as sectionwise_compare;
pub use track::segments::segments as segment_track;
pub use track::segments::segments as track_segments;
pub use units::{Distance, Duration, Speed, Timestamp};
pub use viz::{DEFAULT_MAP_STYLE_URL, MapOptions, MapTrack, render_map_html};
