#ifndef SAMPLER_FFI_H
#define SAMPLER_FFI_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define SAMPLER_FFI_VERSION 1u
#define SAMPLER_TELEMETRY_MAGIC 0x45503133u

typedef struct SamplerHandle SamplerHandle;

typedef struct SamplerTelemetry {
    uint32_t magic;
    uint32_t version;
    uint32_t transport_state;   /* 0 stopped, 1 playing */
    uint32_t active_group;      /* 0..3 */
    uint32_t active_voices;     /* units used out of 12 */
    uint32_t tempo_centi_bpm;   /* bpm * 100 */
    uint32_t playhead_tick;
    uint32_t bar;
    uint32_t beat;
    uint32_t step;
    float peak_left;
    float peak_right;
    uint32_t pad_led_masks[4];
    uint32_t dropped_events;
    uint32_t sample_count;
    uint32_t midi_input_connected;
    uint32_t midi_output_connected;
    uint32_t audio_running;
    uint32_t reserved;
} SamplerTelemetry;

/* One pattern event for sampler_engine_set_pattern (96 PPQN ticks). */
typedef struct SamplerPatternEvent {
    uint32_t tick;
    uint32_t duration_ticks;
    uint32_t pad;       /* 0..11 within the group */
    uint32_t velocity;  /* 1..127 */
} SamplerPatternEvent;

uint32_t sampler_ffi_version(void);
const char *sampler_engine_version(void);
SamplerHandle *sampler_engine_create(void);
void sampler_engine_destroy(SamplerHandle *handle);
void sampler_engine_free_string(char *ptr);
char *sampler_engine_last_error(SamplerHandle *handle);

int32_t sampler_engine_load_pack(SamplerHandle *handle, const char *pack_dir_utf8);
int32_t sampler_engine_setup_demo(SamplerHandle *handle);
int32_t sampler_engine_start_audio(SamplerHandle *handle);
int32_t sampler_engine_stop_audio(SamplerHandle *handle);
int32_t sampler_engine_pause_audio(SamplerHandle *handle);
int32_t sampler_engine_resume_audio(SamplerHandle *handle);

int32_t sampler_engine_trigger_pad(SamplerHandle *handle, int32_t group, int32_t pad, int32_t velocity, int32_t is_down);
int32_t sampler_engine_set_active_group(SamplerHandle *handle, int32_t group);
int32_t sampler_engine_set_tempo(SamplerHandle *handle, float bpm);
int32_t sampler_engine_set_master_gain(SamplerHandle *handle, float gain);
int32_t sampler_engine_transport(SamplerHandle *handle, int32_t action); /* 0 stop, 1 play, 2 toggle */
int32_t sampler_engine_set_pattern(SamplerHandle *handle, int32_t group, const SamplerPatternEvent *events, int32_t count, uint32_t len_ticks);
int32_t sampler_engine_assign_pad(SamplerHandle *handle, int32_t group, int32_t pad, int32_t sample_id);
int32_t sampler_engine_set_pad_param(SamplerHandle *handle, int32_t group, int32_t pad, int32_t param, float value);
int32_t sampler_engine_set_group_gain(SamplerHandle *handle, int32_t group, float gain);
int32_t sampler_engine_set_claves(SamplerHandle *handle, int32_t enabled, int32_t group, int32_t pad, int32_t octave);
int32_t sampler_engine_set_swing(SamplerHandle *handle, float swing);
int32_t sampler_engine_read_telemetry(SamplerHandle *handle, SamplerTelemetry *out);

char *sampler_engine_midi_status_json(SamplerHandle *handle);
int32_t sampler_engine_midi_connect_input(SamplerHandle *handle, int32_t port_index);
int32_t sampler_engine_midi_connect_output(SamplerHandle *handle, int32_t port_index);
int32_t sampler_engine_midi_disconnect_all(SamplerHandle *handle);
int32_t sampler_engine_midi_disconnect_input(SamplerHandle *handle);
int32_t sampler_engine_midi_disconnect_output(SamplerHandle *handle);
int32_t sampler_engine_midi_set_channel_filter(SamplerHandle *handle, int32_t channel);

#ifdef __cplusplus
}
#endif

#endif
