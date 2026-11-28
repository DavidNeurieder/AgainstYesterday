// Copyright (C) 2026 David Neurieder
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Additive uncertainty contracts: estimates attach without changing behavior.

use gps_engine::analytics::TrackAnalytics;
use gps_engine::attempt::AttemptSample;
use gps_engine::geo::Coordinate;
use gps_engine::ghost::live_ghost_snapshot;
use gps_engine::gps::{GpsFix, GpsTrace};
use gps_engine::live::{LiveConfig, LiveRecorder, LiveSnapshot};
use gps_engine::route::{ContinuityConfig, Route, RouteMatcher, RouteObservation};
use gps_engine::track::{FilterConfig, MovingConfig, Track, TrackPoint};
use gps_engine::units::{Distance, Duration, Speed, Timestamp};
use gps_engine::{
    Attempt, Confidence, DistanceBreakdown, GhostSnapshot, MatchStep, MotionState,
    PositionEstimate, ProcessedSample, VelocityEstimate,
};

fn coordinate() -> Coordinate {
    Coordinate::new(52.5, 13.4).expect("valid coordinate")
}

fn timestamp(seconds: f64) -> Timestamp {
    Timestamp::from_unix_secs(seconds)
}

fn position() -> PositionEstimate {
    PositionEstimate::new(
        timestamp(0.0),
        coordinate(),
        Distance::from_meters(6.0),
        Confidence::new(0.8),
    )
}

fn velocity() -> VelocityEstimate {
    VelocityEstimate::new(Speed::from_mps(3.0), None, Confidence::new(0.6))
}

fn breakdown() -> DistanceBreakdown {
    DistanceBreakdown::new()
        .with_raw(Distance::from_meters(100.0))
        .with_filtered(Distance::from_meters(98.0))
        .with_route(Distance::from_meters(97.0))
}

fn trace() -> GpsTrace {
    GpsTrace::new(vec![
        GpsFix::new(timestamp(0.0), coordinate()),
        GpsFix::new(timestamp(2.0), coordinate()),
    ])
    .expect("two fixes")
}

fn processed_sample() -> ProcessedSample {
    trace()
        .process(&FilterConfig::matching())
        .expect("process")
        .samples
        .into_iter()
        .next()
        .expect("one audit per fix")
}

fn legacy_processed_sample() -> ProcessedSample {
    trace()
        .process_legacy(&FilterConfig::matching())
        .expect("process")
        .samples
        .into_iter()
        .next()
        .expect("one audit per fix")
}

fn match_step() -> MatchStep {
    let route = Route::new(vec![
        coordinate(),
        Coordinate::new(52.500_5, 13.4).expect("valid coordinate"),
    ])
    .expect("route");
    let mut matcher = RouteMatcher::new(ContinuityConfig::default());
    matcher.update_observation(
        &route,
        &RouteObservation {
            coordinate: coordinate(),
            timestamp: timestamp(0.0),
            accuracy: None,
            speed: None,
            bearing: None,
        },
    )
}

fn live_snapshot() -> LiveSnapshot {
    LiveRecorder::new(LiveConfig::default(), None).snapshot()
}

fn ghost_snapshot() -> GhostSnapshot {
    let attempt = Attempt::from_samples(vec![
        AttemptSample {
            distance: Distance::ZERO,
            elapsed: Duration::ZERO,
        },
        AttemptSample {
            distance: Distance::from_meters(1000.0),
            elapsed: Duration::from_secs(200.0),
        },
    ])
    .expect("attempt");
    live_ghost_snapshot(
        &attempt,
        Distance::from_meters(100.0),
        Duration::from_secs(20.0),
    )
}

#[test]
fn unestimated_host_types_start_without_estimates() {
    let sample = legacy_processed_sample();
    assert_eq!(sample.position_estimate(), None);
    assert_eq!(sample.velocity_estimate(), None);
    assert_eq!(sample.motion_state(), None);

    let point = TrackPoint::new(timestamp(0.0), coordinate());
    assert_eq!(point.position_estimate(), None);
    assert_eq!(point.velocity_estimate(), None);
    assert_eq!(point.motion_state(), None);

    let step = match_step();
    assert_eq!(step.position_estimate(), None);
    assert_eq!(step.velocity_estimate(), None);
    assert_eq!(step.motion_state(), None);

    let snapshot = live_snapshot();
    assert_eq!(snapshot.position_estimate(), None);
    assert_eq!(snapshot.velocity_estimate(), None);
    assert_eq!(snapshot.motion_state(), None);
    assert_eq!(snapshot.distance_breakdown(), None);

    let ghost = ghost_snapshot();
    assert_eq!(ghost.position_confidence(), None);
    assert_eq!(ghost.match_confidence(), None);
}

#[test]
fn production_paths_attach_estimates_without_replacing_raw_fields() {
    let sample = processed_sample();
    assert_eq!(sample.sample.coordinate, coordinate());
    assert!(sample.position_estimate().is_some());
    assert!(sample.velocity_estimate().is_some());
    assert!(sample.motion_state().is_some());

    let mut recorder = LiveRecorder::new(LiveConfig::default(), None);
    assert_eq!(recorder.snapshot().position_estimate(), None);
    let fix = GpsFix::new(timestamp(0.0), coordinate());
    recorder.push(fix);
    let snapshot = recorder.snapshot();
    assert_eq!(snapshot.position, Some(fix.coordinate));
    assert!(snapshot.position_estimate().is_some());
    assert!(snapshot.velocity_estimate().is_some());
    assert!(snapshot.motion_state().is_some());
}

#[test]
fn builders_attach_estimates_without_touching_existing_fields() {
    let sample = legacy_processed_sample();
    let raw_fix = sample.sample;
    let attached = sample
        .with_position_estimate(position())
        .with_velocity_estimate(velocity())
        .with_motion_state(MotionState::Stationary(Confidence::new(0.9)));
    assert_eq!(attached.sample, raw_fix);
    assert_eq!(attached.position_estimate(), Some(position()));
    assert_eq!(attached.velocity_estimate(), Some(velocity()));
    assert_eq!(
        attached.motion_state(),
        Some(MotionState::Stationary(Confidence::new(0.9)))
    );

    let point = TrackPoint::new(timestamp(0.0), coordinate())
        .with_position_estimate(position())
        .with_velocity_estimate(velocity())
        .with_motion_state(MotionState::Moving(Confidence::ONE));
    assert_eq!(point.coordinate(), coordinate());
    assert_eq!(point.position_estimate(), Some(position()));
    assert_eq!(point.velocity_estimate(), Some(velocity()));
    assert!(point.motion_state().is_some_and(|state| state.is_moving()));

    let step = match_step();
    let reliable = step.projection.distance;
    let step = step
        .with_position_estimate(position())
        .with_velocity_estimate(velocity())
        .with_motion_state(MotionState::Unknown(Confidence::ZERO));
    assert_eq!(step.projection.distance, reliable);
    assert_eq!(step.position_estimate(), Some(position()));
    assert_eq!(step.velocity_estimate(), Some(velocity()));
    assert!(step.motion_state().is_some_and(|state| state.is_unknown()));

    let snapshot = live_snapshot();
    let distance = snapshot.distance;
    let snapshot = snapshot
        .with_position_estimate(position())
        .with_velocity_estimate(velocity())
        .with_motion_state(MotionState::Moving(Confidence::ONE))
        .with_distance_breakdown(breakdown());
    assert_eq!(snapshot.distance, distance);
    assert_eq!(snapshot.position_estimate(), Some(position()));
    assert_eq!(snapshot.velocity_estimate(), Some(velocity()));
    assert_eq!(snapshot.distance_breakdown(), Some(breakdown()));

    let ghost = ghost_snapshot();
    let original_confidence = ghost.confidence;
    let ghost = ghost
        .with_position_confidence(Confidence::new(0.4))
        .with_match_confidence(Confidence::new(0.7));
    assert_eq!(ghost.confidence, original_confidence);
    assert_eq!(ghost.position_confidence(), Some(Confidence::new(0.4)));
    assert_eq!(ghost.match_confidence(), Some(Confidence::new(0.7)));
}

#[test]
fn attaching_estimates_does_not_change_analytics() {
    let plain = Track::new(vec![
        TrackPoint::new(timestamp(0.0), coordinate()),
        TrackPoint::new(
            timestamp(2.0),
            Coordinate::new(52.500_5, 13.4).expect("valid coordinate"),
        ),
    ])
    .expect("track");
    let annotated = Track::new(
        plain
            .points()
            .iter()
            .map(|point| {
                point
                    .with_position_estimate(position())
                    .with_velocity_estimate(velocity())
                    .with_motion_state(MotionState::Moving(Confidence::ONE))
            })
            .collect(),
    )
    .expect("annotated track");
    assert_eq!(
        TrackAnalytics::from_track(&plain, &MovingConfig::default()),
        TrackAnalytics::from_track(&annotated, &MovingConfig::default())
    );
}

#[test]
fn analytics_exposes_robust_elevation_additively() {
    let altitudes = [
        0.0, 2.0, 0.0, 2.0, 0.0, 2.0, 0.0, 2.0, 10.0, 20.0, 30.0, 40.0, 40.0, 40.0, 30.0, 20.0,
        10.0, 0.0, 0.0, 0.0,
    ];
    let points = altitudes
        .iter()
        .enumerate()
        .map(|(index, altitude)| {
            let latitude = 52.5 + index as f64 / 111_195.0;
            TrackPoint::new(
                timestamp(index as f64),
                Coordinate::new(latitude, 13.4).expect("valid coordinate"),
            )
            .with_altitude(*altitude)
            .expect("valid altitude")
        })
        .collect();
    let track = Track::new(points).expect("valid track");
    let analytics = TrackAnalytics::from_track(&track, &MovingConfig::default());

    let raw_gain = analytics.elevation_gain_m.expect("raw gain");
    let robust_gain = analytics.robust_elevation_gain_m.expect("robust gain");
    assert!(
        raw_gain > robust_gain,
        "raw {raw_gain}, robust {robust_gain}"
    );
    assert!(robust_gain > 0.0);
    let robust_loss = analytics.robust_elevation_loss_m.expect("robust loss");
    assert!(robust_loss > 0.0);

    // Replay reads these series by distance; the last sample must land on the
    // same total the summary panel prints.
    assert_eq!(analytics.elevation_gain_samples.len(), altitudes.len() - 1);
    assert_eq!(analytics.elevation_loss_samples.len(), altitudes.len() - 1);
    let (last_gain_distance, last_gain) = *analytics
        .elevation_gain_samples
        .last()
        .expect("gain samples");
    let (_, last_loss) = *analytics
        .elevation_loss_samples
        .last()
        .expect("loss samples");
    assert!(last_gain_distance > 0.0);
    assert!((last_gain - robust_gain).abs() < 1e-9);
    assert!((last_loss - robust_loss).abs() < 1e-9);
    assert!(
        analytics
            .elevation_gain_samples
            .iter()
            .any(|(distance, gain)| *distance > 0.0 && *gain > 0.0 && *gain < robust_gain),
        "replay needs a partial gain before the finish"
    );

    let json = analytics.to_json();
    assert!(json.contains("\"robust_elevation_gain_m\":"));
    assert!(json.contains("\"robust_elevation_loss_m\":"));
    assert!(json.contains("\"elevation_gain_samples\":[{\"distance_m\":"));
    assert!(json.contains("\"elevation_loss_samples\":[{\"distance_m\":"));
}

#[test]
fn analytics_without_altitude_reports_elevation_as_absent() {
    let points = (0..20)
        .map(|index| TrackPoint::new(timestamp(index as f64), coordinate()))
        .collect();
    let track = Track::new(points).expect("track");
    let analytics = TrackAnalytics::from_track(&track, &MovingConfig::default());

    assert!(!analytics.quality.has_elevation_data);
    assert_eq!(analytics.elevation_gain_m, None);
    assert_eq!(analytics.elevation_loss_m, None);
    assert_eq!(analytics.robust_elevation_gain_m, None);
    assert_eq!(analytics.robust_elevation_loss_m, None);

    let json = analytics.to_json();
    assert!(json.contains("\"elevation_gain_m\":null"));
    assert!(json.contains("\"elevation_loss_m\":null"));
    assert!(json.contains("\"robust_elevation_gain_m\":null"));
    assert!(json.contains("\"robust_elevation_loss_m\":null"));
}

#[test]
fn analytics_exposes_rolling_best_pace_additively() {
    let points = (0..80)
        .map(|index| {
            // A constant 2 m/s run (500_000 ms/km) with one corrupt fix. The
            // legacy minimum treats that jump as a sprint; rolling medians do not.
            let offset = if index == 40 { 500.0 } else { 0.0 };
            let latitude = 52.5 + (index as f64 * 2.0 + offset) / 111_195.0;
            TrackPoint::new(
                timestamp(index as f64),
                Coordinate::new(latitude, 13.4).expect("valid coordinate"),
            )
        })
        .collect();
    let track = Track::new(points).expect("valid track");
    let analytics = TrackAnalytics::from_track(&track, &MovingConfig::default());

    let legacy = analytics.best_pace_ms_per_km.expect("legacy best pace");
    let rolling = analytics
        .rolling_best_pace_ms_per_km
        .expect("rolling best pace");
    assert!(legacy * 10 < rolling, "legacy {legacy}, rolling {rolling}");
    assert!(
        (rolling as f64 - 500_000.0).abs() < 10_000.0,
        "rolling {rolling}"
    );

    let json = analytics.to_json();
    assert!(json.contains("\"rolling_best_pace_ms_per_km\":"));
    assert!(json.contains(&format!("\"rolling_best_pace_ms_per_km\":{rolling}")));
}
