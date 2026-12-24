<!--
Copyright (C) 2026 David Neurieder
SPDX-License-Identifier: AGPL-3.0-or-later
-->

# C API v1 (cdylib wire contract)

`rust/gps-engine` builds a `cdylib` (`libgps_engine.so` / `libgps_engine.dylib` /
`gps_engine.dll`) exposing the C symbols declared in
[`include/gps_engine.h`](../include/gps_engine.h). The Flutter client binds them
in `app/lib/engine/gps_ffi.dart`; the Rust side lives in
[`src/capi.rs`](../src/capi.rs), which is the authoritative definition of each
individual request and response layout (every handler is preceded by an
`In: ...` / `Out: ...` comment and pinned by a v1-layout test).

## Versioning

- `gps_capi_abi_version()` returns `1` for this wire format. Call it at library
  load time and refuse an unexpected version rather than decoding a buffer with
  the wrong layout.
- `gps_capi_version()` returns the crate's `<major>.<minor>.<patch>` version as
  a process-lifetime C string. It is informational (diagnostics and release
  notes), not the protocol version.
- Responses are **append-only** within a major ABI version. New fields are
  appended at the end; a v1 reader may stop after the fields it knows and
  ignore trailing bytes (`live_snapshot` uses this to append ghost evidence).
  Never reorder, widen, or remove an existing field in v1.

## Call convention

Every request entry point has the same signature:

```c
int gps_*(const uint8_t *input, size_t input_len,
          uint8_t **output, size_t *output_len);
```

Status codes:

| Code | Meaning |
| --- | --- |
| `0` (`GPS_STATUS_OK`) | Success; `*output` points to a heap buffer of `*output_len` bytes. |
| `1` (`GPS_STATUS_INVALID`) | Malformed request (null out-param, truncated buffer, count above a limit). |
| `2` (`GPS_STATUS_ERROR`) | Engine error or panic caught at the boundary. |

On any failure `*output` is `NULL` and `*output_len` is `0` (out-params are
cleared before validation so a caller never frees a stale pointer twice). Both
failure codes set a thread-local, NUL-terminated message readable via
`gps_last_error()`, valid until the next failing call on that thread. No
`gps_*` function unwinds across the FFI boundary.

## Ownership

- The caller owns `input` for the duration of the call.
- On success the library owns `*output`; release it **exactly once** with
  `gps_free(*output)` (NULL is a no-op). Do not pass it to `free()`, `malloc`'s
  allocator, or Dart's GC.
- `gps_live_new` and `gps_replay_new` return an opaque `u64` handle in their
  response. Release it with `gps_live_free(handle)` / `gps_replay_free(handle)`
  on the thread that created it. These functions ignore NULL, stale, and
  cross-type handles.
- Request/response buffers and `gps_last_error()` are thread-local in their
  error state but carry no other shared mutable state; stateful sessions must
  stay on one thread.

## Primitive encodings

All multi-byte numbers are **little-endian**; `f64` is IEEE 754 binary64;
`i64`/`u64` are two's complement. Every buffer is read strictly in order and
trailing bytes are rejected with `GPS_STATUS_INVALID` (except where documented
as append-only response fields).

| Type | Encoding |
| --- | --- |
| `u8` | 1 byte; booleans are `0` or `1`; optional fields are `1` + value or `0`. |
| `u32` | 4 bytes; also used as an element count before a sequence. |
| `i64`, `u64`, `f64` | 8 bytes. Non-finite floats are rejected in request fields. |
| `str` | `u32` byte length followed by that many UTF-8 bytes (max 1 MiB per string). |
| `[T]` | `u32` element count followed by that many encoded `T`s. Counts are checked against limits before allocation. |
| `[points]` | `[TrackPoint]`: `f64 lat, f64 lon, u8 has_altitude, [f64 altitude], i64 timestamp_ms`. |
| `[coordinates]` | `[Coordinate]`: `f64 lat, f64 lon`. |
| `[samples]` | `[AttemptSample]`: `f64 distance_m, f64 elapsed_s`. |
| `[fixes]` | `[GpsFix]`: `f64 lat, f64 lon, i64 timestamp_ms, u8 sensor_mask`, then present sensor values in bit order `0x01 accuracy_m, 0x02 altitude_m, 0x04 speed_mps, 0x08 bearing_deg`. |

Request buffers are capped at 64 MiB; point/fix/coordinate collections at
1,000,000 elements; attempts and samples per attempt at 100,000. Exceeding a
limit returns `GPS_STATUS_INVALID` with a descriptive `gps_last_error()`.

## Example: `gps_process_track`

Request:

```
str       id            (echoed by the caller; ignored by the engine)
[points]  points        (f64 lat, f64 lon, u8 has_altitude, [f64 altitude], i64 timestamp_ms)
```

Response:

```
u32  input_points
u32  output_points
f64  original_distance_m
f64  processed_distance_m
f64  duration_s
f64  moving_time_s
```

```c
#include "gps_engine.h"
#include <stdio.h>
#include <string.h>

static void put_u32(uint8_t **p, uint32_t v) { memcpy(*p, &v, 4); *p += 4; }
static void put_i64(uint8_t **p, int64_t v)  { memcpy(*p, &v, 8); *p += 8; }
static void put_f64(uint8_t **p, double v)   { memcpy(*p, &v, 8); *p += 8; }

int main(void) {
    if (gps_capi_abi_version() != GPS_CAPI_ABI_VERSION) return 1;

    /* id = "", two points without altitude (timestamp_ms = 0 and 1000). */
    uint8_t request[4 + 4 + 2 * 25] = {0};
    uint8_t *p = request;
    put_u32(&p, 0);      /* empty string id */
    put_u32(&p, 2);      /* point count */
    put_f64(&p, 52.5); put_f64(&p, 13.4); *p++ = 0; put_i64(&p, 0);
    put_f64(&p, 52.5002); put_f64(&p, 13.4002); *p++ = 0; put_i64(&p, 1000);

    uint8_t *response = NULL;
    size_t response_len = 0;
    int status = gps_process_track(request, sizeof request, &response, &response_len);
    if (status != GPS_STATUS_OK) {
        fprintf(stderr, "gps_process_track(%d): %s\n", status, gps_last_error());
        return 1;
    }
    /* Decode the six response fields from `response` here. */
    gps_free(response);
    return 0;
}
```

## Verifying the contract

`cargo test --all-features` runs the `capi` test module in `src/capi.rs`,
including v1-layout tests for `process_track` and `live_snapshot`, malformed
input and OOM-guard checks, and panic containment. `cargo doc --no-deps`
publishes the Rust-level API reference; this document and `include/gps_engine.h`
publish the C-level contract.
