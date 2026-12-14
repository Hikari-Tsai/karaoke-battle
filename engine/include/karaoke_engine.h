/*
 * karaoke_engine.h — C API of the Karaoke Battle native engine.
 *
 * The engine is a shared library (libkaraoke_engine.dylib / karaoke_engine.dll)
 * loaded by the Flutter app through dart:ffi. Everything heavy lives here:
 * ONNX Runtime sessions (GAME, MDX-Net, SwiftF0), real-time audio I/O,
 * pitch detection, STFT, resampling and pitch shifting.
 *
 * Conventions
 * -----------
 * - All functions return 0 on success and a negative KE_ERR_* code on failure.
 *   ke_last_error() returns a thread-local, human readable message for the
 *   most recent failure on the calling thread.
 * - Strings are UTF-8. JSON strings are used for structured data so the
 *   Dart side never has to mirror C structs.
 * - Output buffers of unknown size follow the "query then fill" pattern:
 *   pass NULL/0 to get the required size (including the NUL terminator).
 * - Long running calls (separate, transcribe, f0_extract) are blocking.
 *   Call them from a worker isolate/thread. They report progress through
 *   ke_progress_cb and can be cancelled by returning non-zero from it.
 * - The live audio object (ke_audio) is real-time safe inside its callbacks;
 *   all ke_audio_* functions are safe to call from the UI thread.
 */
#ifndef KARAOKE_ENGINE_H
#define KARAOKE_ENGINE_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#  if defined(KE_BUILD_SHARED)
#    define KE_API __declspec(dllexport)
#  else
#    define KE_API __declspec(dllimport)
#  endif
#else
#  define KE_API __attribute__((visibility("default")))
#endif

/* ------------------------------------------------------------------ */
/* Errors, logging, version                                            */
/* ------------------------------------------------------------------ */

enum {
    KE_OK                 = 0,
    KE_ERR_INVALID_ARG    = -1,
    KE_ERR_IO             = -2,   /* file not found / unreadable / unwritable */
    KE_ERR_ORT_LOAD       = -3,   /* onnxruntime library could not be loaded  */
    KE_ERR_ORT            = -4,   /* onnxruntime reported an error            */
    KE_ERR_EP_UNAVAILABLE = -5,   /* requested execution provider not usable  */
    KE_ERR_MODEL          = -6,   /* model file missing / wrong shape         */
    KE_ERR_AUDIO_DEVICE   = -7,   /* miniaudio device error                   */
    KE_ERR_STATE          = -8,   /* call not valid in the current state      */
    KE_ERR_CANCELLED      = -9,   /* progress callback asked to stop          */
    KE_ERR_BUFFER_TOO_SMALL = -10,
    KE_ERR_INTERNAL       = -99
};

enum {
    KE_LOG_DEBUG = 0,
    KE_LOG_INFO  = 1,
    KE_LOG_WARN  = 2,
    KE_LOG_ERROR = 3
};

typedef void (*ke_log_cb)(int level, const char* message, void* user);

/* Progress: fraction in [0,1], stage is a short machine-readable id
 * ("decode", "stft", "model", "istft", "encoder", "segmenter", ...).
 * Return 0 to continue, non-zero to cancel the running job. */
typedef int (*ke_progress_cb)(float fraction, const char* stage, void* user);

KE_API const char* ke_version(void);
/* Synchronous callback, invoked on whatever engine thread produced the line.
 * The message pointer is only valid during the call (hosts that process logs
 * asynchronously should use the queue below instead). */
KE_API void        ke_set_log_callback(ke_log_cb cb, void* user);
KE_API const char* ke_last_error(void);

/* Log queue: when enabled, log lines are buffered (capped at ~1000 lines) and
 * ke_log_drain returns the pending ones as "<level>\t<message>\n" records using
 * the query-then-fill pattern. Safe to call from any thread. */
KE_API void        ke_log_set_queue(int enabled, int min_level);
KE_API int         ke_log_drain(char* out, size_t cap, size_t* needed);

/* ------------------------------------------------------------------ */
/* Runtime: dynamically loaded ONNX Runtime + execution provider       */
/* ------------------------------------------------------------------ */

typedef struct ke_runtime ke_runtime;

enum {
    KE_EP_CPU      = 0,
    KE_EP_CUDA     = 1,   /* Windows: needs the CUDA pack (ORT gpu build + NVIDIA runtime DLLs) */
    KE_EP_DIRECTML = 2,   /* Windows: ORT DirectML build */
    KE_EP_COREML   = 3    /* macOS: CoreML EP, falls back to CPU per node */
};

/*
 * ort_library_path: full path to libonnxruntime.dylib / onnxruntime.dll.
 *   The directory of that file is also used to locate provider libraries
 *   (onnxruntime_providers_cuda.dll, DirectML.dll, ...).
 * ep: KE_EP_*; device_id: GPU index (ignored for CPU).
 * num_threads: intra-op threads for the CPU EP (0 = ORT default).
 */
KE_API int  ke_runtime_create(const char* ort_library_path, int ep, int device_id,
                              int num_threads, ke_runtime** out);
KE_API void ke_runtime_destroy(ke_runtime* rt);

/* Which EP is actually active (may differ from the request if ORT fell back). */
KE_API int  ke_runtime_active_ep(const ke_runtime* rt);

/* JSON: {"ort_version":"1.23.2","ep":"cuda","ep_available":true,"error":"..."} */
KE_API int  ke_runtime_info_json(const ke_runtime* rt, char* out, size_t cap, size_t* needed);

/*
 * Self test: builds a tiny in-memory graph and runs it on the requested EP,
 * then (optionally) runs a short dummy inference through model_path.
 * Returns KE_OK when the EP really works. ms_out receives the model run time.
 */
KE_API int  ke_runtime_selftest(ke_runtime* rt, const char* model_path_or_null, double* ms_out);

/*
 * System GPU inventory (no ORT needed). JSON array:
 * [{"vendor":"nvidia","name":"...","vram_mb":8192,"cuda_driver_version":12080,
 *   "compute_capability":"8.6","adapter_index":0}]
 * On macOS returns the Apple GPU with vendor "apple".
 */
KE_API int  ke_system_gpu_info_json(char* out, size_t cap, size_t* needed);

/* ------------------------------------------------------------------ */
/* Offline jobs                                                        */
/* ------------------------------------------------------------------ */

/*
 * Source separation with a UVR MDX-Net ONNX model.
 * params_json: {"n_fft":7680,"hop_length":1024,"dim_f":3072,"dim_t_log2":8,
 *               "compensate":1.009,"primary_stem":"Vocals","overlap":0.25,
 *               "batch_size":1}
 *   (same keys as aaatmy/uvr-mdx-net-onnx manifest.json)
 * input_wav: any WAV (dr_wav decodable); resampled to 44.1 kHz stereo inside.
 * primary_out_wav / secondary_out_wav: 32-bit float stereo 44.1 kHz WAV.
 *   secondary = mixture - primary * compensate (UVR behaviour). Either may be NULL.
 */
KE_API int  ke_separate(ke_runtime* rt, const char* model_path, const char* params_json,
                        const char* input_wav, const char* primary_out_wav,
                        const char* secondary_out_wav,
                        ke_progress_cb progress, void* user);

/*
 * Singing transcription with GAME (openvpi). model_dir contains
 * encoder/segmenter/estimator/dur2bd/bd2dur.onnx + config.json.
 * options_json (all optional):
 *   {"language":"zh","seg_threshold":0.2,"seg_radius_seconds":0.02,
 *    "t0":0.0,"nsteps":8,"est_threshold":0.2,
 *    "slicer":{"threshold_db":-40,"min_length_ms":1000,"min_interval_ms":200,
 *              "hop_ms":20,"max_sil_kept_ms":100},
 *    "max_chunk_seconds":40}
 * Output JSON written to notes_out_json:
 *   {"timestep":0.01,"language":"zh","model":"game-large",
 *    "notes":[{"onset":1.23,"offset":1.80,"pitch":62.4}, ...]}  (pitch = MIDI, float)
 * Notes are sorted, non-overlapping, rests removed, times in seconds from file start.
 */
KE_API int  ke_transcribe(ke_runtime* rt, const char* model_dir, const char* input_wav,
                          const char* options_json, const char* notes_out_json,
                          ke_progress_cb progress, void* user);

/*
 * Offline F0 curve with SwiftF0. Input is resampled to 16 kHz mono inside.
 * Output JSON: {"hop":0.016,"sample_rate":16000,"fmin":..,"fmax":..,
 *               "times":[...],"f0":[...],"confidence":[...]}
 * f0 is in Hz (0 where unvoiced i.e. confidence < 0.5).
 */
/*
 * Beat / downbeat tracking with Beat This! (final0 ONNX). model_dir holds
 * beat-this-final0.onnx and frontend.json. Input is mixed to mono and
 * resampled to 22.05 kHz inside.
 * Output JSON: {"fps":50,"model":"beat-this-final0","bpm":120.0|null,
 *               "signature_beats":4|null,"tempo_mode":"constant|variable|average|unavailable",
 *               "beats":[s,...],"downbeats":[s,...]}
 */
KE_API int  ke_beats(ke_runtime* rt, const char* model_dir, const char* input_wav, const char* beats_out_json,
                     ke_progress_cb progress, void* user);

/*
 * Speech recognition with Whisper (onnx-community export: onnx/encoder_model.onnx
 * and onnx/decoder_model_merged.onnx with their .onnx_data, plus
 * generation_config.json, in model_dir). Input is mixed to mono and
 * resampled to 16 kHz inside; silent stretches are skipped.
 * options_json: {"language_token":50260 (0/absent: detect),"task_token":50360,
 *                "prompt_tokens":[..],"prompt_by_language":{"<token>":[..]},
 *                "condition_on_previous":true,
 *                "no_speech_threshold":0.6,"logprob_threshold":-1.0}
 * Output JSON: {"segments":[{"start":s,"end":s,"avg_logprob":x,"tokens":[ids]}],
 *               "windows":n,"duration":s,"seconds":s,"language_token":id}  (text tokens only)
 */
KE_API int  ke_whisper(ke_runtime* rt, const char* model_dir, const char* input_wav,
                       const char* options_json, const char* out_json,
                       ke_progress_cb progress, void* user);

KE_API int  ke_f0_extract(ke_runtime* rt, const char* swiftf0_model_path, const char* input_wav,
                          float fmin, float fmax, const char* f0_out_json,
                          ke_progress_cb progress, void* user);

/*
 * Renders a voice recording through the hall reverb (offline, for replays).
 * Input of any channel count is mixed to mono (above 48 kHz it is resampled
 * to 48 kHz). mix in [0, 1]: 0 = dry, 1 = reverb only. Writes a stereo
 * 32-bit float WAV, tail_seconds (0..10) longer than the input.
 */
KE_API int  ke_reverb_render_wav(const char* input_wav, const char* output_wav, float mix, float tail_seconds);

/* Aligns a backing track (an official instrumental or karaoke track) with a
 * song and writes the result as JSON to out_json. reference_wav is best the
 * song's separated accompaniment (same timeline as its mix, without vocal
 * onsets to blur the match); the mix itself also works. The JSON has the delay to
 * apply to the backing (seconds; positive = pad its start), a verdict
 * (aligned / drift / mismatch), confidence, speed drift (ppm), the scatter
 * of the per-window delays, residual (cancellation) level, gain and key
 * difference, the per-window measurements, and a per-band check (bands
 * whose offsets disagree by more than 2 ms set band_warning: the two were
 * mixed differently). WAV inputs, any rate. */
KE_API int  ke_align_backing_wav(const char* reference_wav, const char* backing_wav, const char* out_json);

/* ------------------------------------------------------------------ */
/* Live audio: capture + pitch tracking + playback with one clock      */
/* ------------------------------------------------------------------ */

typedef struct ke_audio ke_audio;

/* JSON: {"capture":[{"id":"...","name":"...","default":true}],"playback":[...]} */
KE_API int  ke_audio_list_devices_json(char* out, size_t cap, size_t* needed);

/*
 * Creates a duplex audio engine at sample_rate (44100 or 48000 recommended).
 * Device ids come from ke_audio_list_devices_json; NULL = system default.
 */
KE_API int  ke_audio_create(const char* capture_device_id, const char* playback_device_id,
                            int sample_rate, ke_audio** out);

/*
 * Like ke_audio_create, with the device period (buffer size) in frames
 * (samples per channel). 0 = miniaudio's low-latency default: 10 ms, i.e.
 * sample_rate / 100 (480 at 48 kHz). The device uses 3 periods; the OS may
 * round the size. The log line "period N x 3" shows what was granted.
 */
KE_API int  ke_audio_create_ex(const char* capture_device_id, const char* playback_device_id,
                               int sample_rate, int period_frames, ke_audio** out);
KE_API void ke_audio_destroy(ke_audio* a);

/* Measured device latencies in seconds (input + output), best effort. */
KE_API int  ke_audio_get_latency(ke_audio* a, double* input_seconds, double* output_seconds);

/* ---- playback track (the accompaniment or the original mix) ---- */
KE_API int    ke_audio_load_track(ke_audio* a, const char* wav_path);   /* decoded fully into memory */
KE_API int    ke_audio_unload_track(ke_audio* a);
/* Replays: the track plus a voice WAV on the same timeline (mono or mixed to
 * mono, padded or cut to the track's length). The voice is mixed in through
 * the hall reverb, which follows ke_audio_set_reverb while it plays. The
 * voice is skipped while a pitch shift is set. */
KE_API int    ke_audio_load_track_with_voice(ke_audio* a, const char* wav_path, const char* voice_wav_path);
/* Two stems on the same timeline (accompaniment and original mix), both
 * decoded and resampled up front (in parallel); alt_wav may be NULL. Playback
 * starts on the stem chosen by ke_audio_select_track (kept across loads). */
KE_API int    ke_audio_load_tracks(ke_audio* a, const char* main_wav, const char* alt_wav);
/* Replays: both stems plus a voice WAV on the same timeline, as in
 * ke_audio_load_track_with_voice; voice_wav_path may be NULL. */
KE_API int    ke_audio_load_tracks_with_voice(ke_audio* a, const char* main_wav, const char* alt_wav,
                                              const char* voice_wav_path);
/* 0 = main stem, 1 = alt stem: a 20 ms crossfade at the playing position, no
 * reload and no gap, so it is safe while recording. Ignored without an alt. */
KE_API int    ke_audio_select_track(ke_audio* a, int index);
/* How much of the alt stem's difference from the main stem is heard while the
 * alt stem plays, in [0, 2] (1 by default: the alt stem as it is; 0: the main
 * stem). With the accompaniment as main and a mix with a voice on it as alt,
 * that difference is the voice: this is its level. Faded like a switch. */
KE_API int    ke_audio_set_alt_voice_gain(ke_audio* a, float gain);
/* MIDI guide: the melody notes (seconds, MIDI pitch) rendered with a soft lead
 * synth on the loaded track's timeline, levelled against the main stem. Call
 * after loading the track and again when the notes change; count 0 clears.
 * It goes through the pitch shift with the track. */
KE_API int    ke_audio_set_guide_notes(ke_audio* a, const double* onsets, const double* offsets, const double* midi, int count);
/* Mixes the MIDI guide onto the track (on != 0) with a 20 ms fade. */
KE_API int    ke_audio_set_guide(ke_audio* a, int on);
/* Linear levels of the track and of the voice (replay balance), each in
 * [0, 4], on top of ke_audio_set_volume; both 1 by default. Ramped per block. */
KE_API int    ke_audio_set_stem_gains(ke_audio* a, float track, float voice);
KE_API double ke_audio_track_duration(ke_audio* a);
KE_API int    ke_audio_play(ke_audio* a);
KE_API int    ke_audio_pause(ke_audio* a);
KE_API int    ke_audio_seek(ke_audio* a, double seconds);
KE_API int    ke_audio_is_playing(ke_audio* a);
/* Sample-accurate playback position in seconds (track time), monotonic while playing. */
KE_API double ke_audio_position(ke_audio* a);
KE_API int    ke_audio_set_volume(ke_audio* a, float gain);            /* linear, 1.0 = unity */
/* Pitch shift of the playback track in semitones (signalsmith-stretch), 0 = bypass. */
KE_API int    ke_audio_set_pitch_shift(ke_audio* a, float semitones);
/* Metronome: click times in track seconds (any order; accents[i] != 0 marks a
 * bar start, accents may be NULL). Clicks are mixed into the playback output
 * sample-accurately and follow seeks and pitch shift. Replaces previous clicks. */
KE_API int    ke_audio_set_clicks(ke_audio* a, const double* times, const int* accents, int n);
/* Metronome level (linear, 0 = off). */
KE_API int    ke_audio_set_click_gain(ke_audio* a, float gain);
/* Vocal return: mixes the microphone into the output (off by default).
 * Recording and pitch tracking always use the dry input. Use headphones:
 * through speakers the return feeds back. */
KE_API int    ke_audio_set_vocal_return(ke_audio* a, int on);
/* Level of the vocal return (linear, [0, 4], 1 by default). */
KE_API int    ke_audio_set_vocal_return_gain(ke_audio* a, float gain);
/* Hall reverb on the vocal return. mix in [0, 1]: 0 = dry, 1 = reverb only.
 * Not available above 48 kHz (the return stays dry). */
KE_API int    ke_audio_set_reverb(ke_audio* a, int on, float mix);
/* Preview tone: a sine at hz mixed into the output (e.g. while a note is
 * dragged in the editor); hz = 0 or gain = 0 fades it out. gain is linear
 * peak amplitude in [0, 1]. Pitch changes glide over ~10 ms. */
KE_API int    ke_audio_set_tone(ke_audio* a, float hz, float gain);

/* ---- capture + real-time F0 ---- */

/*
 * Start capturing the microphone. If rt and swiftf0_model_path are given the
 * SwiftF0 model runs on a worker thread fed from the capture ring buffer;
 * otherwise (or additionally, see mode) a DSP pitch tracker (MPM) runs
 * directly in the capture thread.
 *   mode: 0 = DSP only, 1 = SwiftF0 only, 2 = both (DSP frames flagged source=0, model frames source=1)
 * Frames are produced every ~10 ms (DSP) / 16 ms (SwiftF0).
 */
/* mode | KE_CAPTURE_MONITOR: pitch (and onset) frames only; the audio is not
 * kept, so it can run for as long as the screen is open (no save_capture). */
#define KE_CAPTURE_MONITOR 4
KE_API int  ke_audio_start_capture(ke_audio* a, ke_runtime* rt_or_null,
                                   const char* swiftf0_model_path_or_null, int mode);
KE_API int  ke_audio_stop_capture(ke_audio* a);
KE_API int  ke_audio_is_capturing(ke_audio* a);

/*
 * Drain pitch frames produced since the last call. Each frame is 5 floats:
 *   [time_seconds, f0_hz (0 = unvoiced), confidence 0..1, rms_db, source]
 * Onset frames (source 2, every ~5 ms with any mode): f0 = 1 at a detected
 * onset (else 0) and confidence = the level in dBFS the output was playing
 * into that window (track + clicks, one round trip earlier; -140 = silent),
 * so the app can tell the singer from the track leaking into the mic.
 * time_seconds is on the playback clock when a track is playing
 * (i.e. directly comparable with ke_audio_position), otherwise capture time.
 * Returns the number of frames written (>= 0) or an error code.
 */
KE_API int  ke_audio_read_f0(ke_audio* a, float* out, int max_frames);

/* Set the latency compensation applied to frame timestamps (seconds, default = measured output latency). */
KE_API int  ke_audio_set_latency_compensation(ke_audio* a, double seconds);

/* Time since capture start in seconds. */
KE_API double ke_audio_capture_elapsed(ke_audio* a);

/* Write everything captured since ke_audio_start_capture to a mono float WAV
 * (sample rate = engine sample rate) together with a sidecar JSON
 * ("<wav_path>.json": {"track_start_offset":..., "latency":...}). */
KE_API int  ke_audio_save_capture(ke_audio* a, const char* wav_path);

/*
 * Latency calibration: plays a soft wake-up tone and six short chirps
 * (dsp/latency_probe.h) through the playback device while recording, finds
 * them with a matched filter, and returns the round-trip latency in seconds
 * (the median over the chirps heard). Requires no track to be playing.
 * Blocks for ~3 seconds.
 */
KE_API int  ke_audio_calibrate_latency(ke_audio* a, double* roundtrip_seconds);

/* Current input level (RMS dBFS) for a mic meter. */
KE_API float ke_audio_input_level_db(ke_audio* a);

/* Seconds since the device last called back (since it started, if it never
 * did). A duplex device is driven by its capture side: when the microphone
 * delivers nothing (in use by another program, a stuck USB device) there
 * are no callbacks at all, so playback and capture both stop. Normally a
 * few milliseconds; the app reports a device that stays silent. */
KE_API double ke_audio_silent_seconds(ke_audio* a);

#ifdef __cplusplus
}
#endif

#endif /* KARAOKE_ENGINE_H */
