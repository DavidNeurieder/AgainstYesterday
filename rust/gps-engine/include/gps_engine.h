/* Copyright (C) 2026 David Neurieder
 * SPDX-License-Identifier: AGPL-3.0-or-later
 */

#ifndef GPS_ENGINE_H
#define GPS_ENGINE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Wire format, status codes, ownership and versioning: see docs/capi_v1.md.
 * Check gps_capi_abi_version() == 1 before calling any other entry point.
 * Every gps_* request function has the same four-argument signature below:
 *   input/input_len  - caller-owned request buffer (may be NULL when len == 0)
 *   output/output_len - out-params; on success *output is owned by the library
 *                       and must be released exactly once with gps_free().
 * On failure *output is NULL, *output_len is 0, and gps_last_error() holds a
 * thread-local NUL-terminated message valid until the next failing call.
 */

#define GPS_CAPI_ABI_VERSION 1
#define GPS_STATUS_OK 0
#define GPS_STATUS_INVALID 1
#define GPS_STATUS_ERROR 2

/* Library metadata and thread-local error text. Valid for the process lifetime. */
const char *gps_capi_version(void);
uint32_t gps_capi_abi_version(void);
const char *gps_last_error(void);

/* Releases a buffer returned in *output by any gps_* request. NULL is allowed. */
void gps_free(uint8_t *ptr);

/* Request/response entry points. See docs/capi_v1.md for each request layout. */
#define GPS_ABI_REQUEST(name)                                                  \
  int name(const uint8_t *input, size_t input_len, uint8_t **output,           \
           size_t *output_len)

GPS_ABI_REQUEST(gps_process_track);
GPS_ABI_REQUEST(gps_match_routes);
GPS_ABI_REQUEST(gps_create_attempt);
GPS_ABI_REQUEST(gps_compare_route_segments);
GPS_ABI_REQUEST(gps_ghost_state_at);
GPS_ABI_REQUEST(gps_live_ghost_gap);
GPS_ABI_REQUEST(gps_generate_recording);
GPS_ABI_REQUEST(gps_route_info);
GPS_ABI_REQUEST(gps_analyze_track);
GPS_ABI_REQUEST(gps_route_stats);
GPS_ABI_REQUEST(gps_pace_analysis);
GPS_ABI_REQUEST(gps_route_progression);
GPS_ABI_REQUEST(gps_route_rank);

GPS_ABI_REQUEST(gps_live_new);
GPS_ABI_REQUEST(gps_live_push);
GPS_ABI_REQUEST(gps_live_pause);
GPS_ABI_REQUEST(gps_live_resume);
GPS_ABI_REQUEST(gps_live_finish);
GPS_ABI_REQUEST(gps_live_seed);
GPS_ABI_REQUEST(gps_live_set_ghost);
GPS_ABI_REQUEST(gps_live_snapshot);

GPS_ABI_REQUEST(gps_replay_new);
GPS_ABI_REQUEST(gps_replay_play);
GPS_ABI_REQUEST(gps_replay_pause);
GPS_ABI_REQUEST(gps_replay_seek);
GPS_ABI_REQUEST(gps_replay_set_speed);
GPS_ABI_REQUEST(gps_replay_advance);
GPS_ABI_REQUEST(gps_replay_snapshot);

#undef GPS_ABI_REQUEST

/* Stateful live/replay handles are opaque u64 values returned in the response
 * of gps_live_new / gps_replay_new and consumed by the matching *_free call.
 * A handle belongs to the thread that created it; stale or cross-type handles
 * are ignored by *_free.
 */
void gps_live_free(uint64_t handle);
void gps_replay_free(uint64_t handle);

#ifdef __cplusplus
}
#endif

#endif /* GPS_ENGINE_H */
