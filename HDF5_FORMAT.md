# Titta session files

A `.h5` file stores one recording session. Use `Titta.saveData` for a MATLAB workspace representation, including arbitrary MATLAB objects.

```matlab
data = EThndl.collectSessionData();
data.expt.resolution = [1920 1080];
file = Titta.saveDataToHDF5(data,fullfile(pwd,'subject01'),true);

session = Titta.loadDataFromHDF5(file);
part = Titta.loadDataFromHDF5(file,{'data/gaze','messages','validation_summary'});
left = part.data.gaze.left.gazePoint.onDisplayArea;

% Read 50 samples directly from a long recording, starting at sample 101.
xy = h5read(file,'/data/gaze/left/gaze_point/on_display_area',[1 101],[2 50]);
```

The third save argument enables automatic filename numbering (off by default). The fourth selects gzip level 0–9 (default 1). The writer builds a temporary file in the same directory and replaces the destination after closing it. The loader accepts paths through scalar structures in either MATLAB spelling or snake_case. Select entire tables, indexed collections and image groups. Use `h5read` to read individual columns or slices. The loader restores MATLAB field names and array orientations.

## Hierarchy

Names on disk use snake_case. Fields are present when supplied by the session. Absence, an empty array, and an array containing invalid samples have different meanings. An empty recording alone does not establish whether the stream was started.

| Path | Contents |
| --- | --- |
| `/data/gaze` | Device and system times, plus per-eye gaze measurements |
| `/data/eye_images` | Frame data and matching metadata |
| `/data/external_signals` | `device_time_stamp`, `system_time_stamp`, `change_type`, `value` |
| `/data/time_sync` | `system_request_time_stamp`, `device_time_stamp`, `system_response_time_stamp` |
| `/data/notifications` | `system_time_stamp`, `notification`, `explanation`, indexed `value` |
| `/messages` | Parallel `system_time_stamp` and `message` vectors in recording order |
| `/tobii_log` | `type`, `machine_serial_number`, `system_time_stamp`, `source`, `level_or_error`, `message` |
| `/system_info` | Tracker identity, SDK, frequency in Hz, tracking mode, capabilities and supported configurations |
| `/software_info` | Platform, software versions and file identifiers. `tobii_sdk_version` and `lsl_version` record the Titta SDK and LSL wrapper releases (TittaPy and TittaLSLPy in Python). |
| `/geometry` | `display_area` and available `track_box` information |
| `/settings` | Nested settings snapshot, including calibration and UI settings |
| `/calibration` | Original sessions, attempts, actions, results, recordings and validation data |
| `/validation_summary` | Derived table from `Titta.getValidationSummary` whenever `calibration` is supplied |
| `/expt`, `/trials`, other fields | Experimenter-supplied data, including `/expt/resolution` if provided |

SDK timestamps are signed 64-bit microseconds. Device and system timestamps belong to different clocks. Presentation timings and user data keep their original units. The display area uses normalized coordinates with (0,0) at top left. Tobii user coordinates and pupil and eye opening diameters are in millimetres.

### Gaze

One sample per row on disk. `device_time_stamp` and `system_time_stamp` are vectors. `left` and `right` each contain the following groups when available.

| Group | Measurements |
| --- | --- |
| `gaze_point` | `on_display_area` (N × 2), `in_user_coords` (N × 3) |
| `gaze_origin` | `in_user_coords` (N × 3), optional `in_track_box_coords` |
| `pupil` | `diameter` (N) |
| `eye_openness` | `diameter` (N) |

Each group also carries `valid` and `available` flags. Check these independently of the numeric values. Coordinates appear as 2 × N or 3 × N in MATLAB. SDK measurements use float32, including observations in calibration gaze windows. Computed metrics and arbitrary experiment measurements keep their precision.

### Eye images

`image/data` is a uint8 byte stream. `image/offsets` holds N+1 zero-based uint64 offsets, starting at 0. For zero-based frame i, read bytes in [offsets[i], offsets[i+1]). The same row i of every metadata column describes that frame. No sorting by timestamp or camera is required.

Metadata includes `device_time_stamp`, `system_time_stamp`, `camera_id`, `region_id`, `region_top`, `region_left`, `type` and `is_gif`. Preserve `width`, `height`, `bits_per_pixel` and `padding_per_pixel` when supplied. Raw SDK bytes are in scanline order. For ordinary 8-bit unpadded frames, reshape to height × width in C order. GIF bytes are already encoded. Resolution and byte length can change independently. MATLAB reconstructs a matrix with one column per equal-length frame or a cell array of byte vectors for unequal lengths.

### Calibration

For example, `/calibration/1/attempt/1/val/2` holds the second validation in the first attempt of the first session. Follow indexed children numerically. Calibration histories retain standard and advanced records, including failed attempts, raw samples, point timings, binary calibration data and associated streams where present.

Each new session in `/calibration` includes `calibrated_eyes`, the final `system_time_stamp` and `eye_history`. In MATLAB, column k of `eye_history/calibrated_eyes` is the logical left/right mask effective from `eye_history/system_time_stamp(k)` in system microseconds. The first column records the starting state. Neither eye marked means no confirmed calibration. Saved calibration snapshots retain their own `calibrated_eyes`. Validation results distinguish the full applied mask from `validated_eyes`, the subset used to compute quality.

`/validation_summary` has one row per eye per completed validation. Columns are `session`, `type`, `attempt`, `calibration`, `validation`, `selected`, `skipped`, `discarded`, `requested_eye`, `calibrated_eyes`, `eye`, `timestamp`, `points`, `accuracy`, `offset_x`, `offset_y`, `rms`, `std` and `data_loss`. Angles are degrees and data loss is a percentage. The summary uses the original session indices. `selected` identifies the final usable validation for the chosen calibration. A full history can include attempts with no summary rows.

## Representation for independent writers

- The root and each structured group have a `fields` attribute containing the ordered original field names as a vector of variable-length UTF-8 strings. The sentinel for no fields is one empty string. Child keys follow `@Titta/private/tittaH5Names.m`. For example, `cameraID` is stored as `camera_id`, `acc1D` as `acc_1d` and `availableSDKs` as `available_sdks`. Names that collide or become empty are rejected.
- Each serialized child carries a one-element UTF-8 attribute `kind`. Raw byte payload `image/data` is the exception. `shape`, where present, is a uint64 vector of original MATLAB dimensions. Preserve singleton and zero dimensions. These attributes enable reconstruction of heterogeneous MATLAB containers.
- Files written by Python have an attribute `python_dimensions` of 2 on numeric datasets for arrays of 1×N, N×1 or 0×0. Python restores these as matrices, and other vectors as arrays of one dimension. MATLAB ignores it.
- `struct` is a scalar group. `struct_array` and `cell` have `shape` and one-based indexed children in MATLAB linear order. Struct arrays also have `fields`. Each notification payload is a child of `value`, including empty values.
- `records` stores a struct array by column with `fields` and `shape`. `messages` and `images` use the special layouts above. `table` stores named columns, `fields`, `shape` and `row_names` (one empty string if absent). Save table contents rather than custom MATLAB table properties.
- `numeric` stores real, dense native values. Numeric scalars use scalar datasets. Vectors and single-row stream and table columns use rank one. Other arrays use the original dimension order on disk except `coordinates`, which reverses the two axes. `logical` uses uint8 values 0 and 1. Large numeric datasets are chunked and optionally shuffled and deflated.
- `char`, `string` and `cellstr` are rank-one variable-length UTF-8 datasets in MATLAB linear order. A character vector is one string. A `string_missing` dataset stores empty text at missing entries and marks their one-based linear indices in its `missing` attribute. Function handles become descriptions and are never executed on load. Embedded NUL, sparse or complex arrays and unsupported objects produce a save error with the field path.
