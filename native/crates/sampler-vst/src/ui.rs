use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::Duration;

use crossbeam_queue::ArrayQueue;
use egui::{Align, Color32, FontId, Layout, RichText, Stroke, Vec2};
use nice_plug::context::gui::{GuiContext, ParamSetter};
use nice_plug::editor::dpi::LogicalSize;
use nice_plug::params::BoolParam;
use nice_plug::prelude::*;
use nice_plug_egui::{Frame, NiceEguiApp, widgets};
use sampler_engine::SharedState;

use crate::SamplerParams;

pub const MIN_WINDOW_SIZE: LogicalSize<f32> = LogicalSize::new(680.0, 510.0);

const BG: Color32 = Color32::from_rgb(0x10, 0x26, 0x1F);
const PANEL: Color32 = Color32::from_rgb(0x17, 0x3B, 0x2F);
const ACCENT: Color32 = Color32::from_rgb(0xE1, 0x48, 0x2B);
const GOLD: Color32 = Color32::from_rgb(0xFF, 0xC8, 0x57);
const TEXT: Color32 = Color32::from_rgb(0xF7, 0xEF, 0xDD);
const MUTED: Color32 = Color32::from_rgb(0x9D, 0xB9, 0xAC);
const BORDER: Color32 = Color32::from_rgb(0x3E, 0x84, 0x67);

const GROUP_COLORS: [Color32; 4] = [
    Color32::from_rgb(0xE1, 0x48, 0x2B),
    Color32::from_rgb(0xFF, 0xC8, 0x57),
    Color32::from_rgb(0x7F, 0xD4, 0xF0),
    Color32::from_rgb(0xF7, 0xEF, 0xDD),
];
const PAD_LABELS: [&str; 12] = [
    "7", "8", "9", "4", "5", "6", "1", "2", "3", ".", "0", "intra",
];

pub struct SamplerEditor {
    open_state: Option<OpenState>,
    params: Arc<SamplerParams>,
    shared: Arc<SharedState>,
    triggers: Arc<ArrayQueue<(u8, u8, u8)>>,
}

struct OpenState {
    _egui_ctx: egui::Context,
    nice_gui_ctx: GuiContext,
}

impl SamplerEditor {
    pub fn new(
        params: Arc<SamplerParams>,
        shared: Arc<SharedState>,
        triggers: Arc<ArrayQueue<(u8, u8, u8)>>,
    ) -> Self {
        Self {
            open_state: None,
            params,
            shared,
            triggers,
        }
    }
}

impl NiceEguiApp for SamplerEditor {
    fn build(
        &mut self,
        egui_ctx: egui::Context,
        nice_gui_ctx: GuiContext,
        _frame: &mut Frame,
    ) -> Result<(), nice_plug_egui::baseview::HandlerError> {
        let mut visuals = egui::Visuals::dark();
        visuals.override_text_color = Some(TEXT);
        visuals.panel_fill = BG;
        visuals.window_fill = BG;
        visuals.extreme_bg_color = PANEL;
        visuals.selection.bg_fill = GOLD;
        visuals.selection.stroke = Stroke::new(1.0, BG);
        visuals.widgets.inactive.bg_fill = PANEL;
        visuals.widgets.inactive.weak_bg_fill = PANEL;
        visuals.widgets.hovered.bg_fill = PANEL;
        visuals.widgets.active.bg_fill = ACCENT;
        egui_ctx.set_visuals(visuals);
        self.open_state = Some(OpenState {
            _egui_ctx: egui_ctx,
            nice_gui_ctx,
        });
        Ok(())
    }

    fn editor_closed(&mut self) {
        self.open_state = None;
    }

    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut Frame) {
        let Some(state) = self.open_state.as_ref() else {
            return;
        };
        let setter = state.nice_gui_ctx.param_setter();
        ui.ctx().request_repaint_after(Duration::from_millis(60));

        let full = ui.max_rect();
        ui.painter().rect_filled(full, 0.0, BG);
        egui::Frame::new().inner_margin(18.0).show(ui, |ui| {
            ui.set_min_width(644.0);
            header(ui, &self.shared);
            ui.add_space(4.0);
            ui.separator();
            ui.add_space(6.0);

            section_label(ui, "MIXER");
            ui.columns(5, |cols| {
                float_param_col(&mut cols[0], "VOLUME", &self.params.volume, &setter, 112.0);
                float_param_col(&mut cols[1], "GROUP A", &self.params.gain_a, &setter, 112.0);
                float_param_col(&mut cols[2], "GROUP B", &self.params.gain_b, &setter, 112.0);
                float_param_col(&mut cols[3], "GROUP C", &self.params.gain_c, &setter, 112.0);
                float_param_col(&mut cols[4], "GROUP D", &self.params.gain_d, &setter, 112.0);
            });
            ui.add_space(8.0);

            section_label(ui, "PERFORMANCE");
            ui.columns(3, |cols| {
                float_param_col(&mut cols[0], "SWING", &self.params.swing, &setter, 190.0);
                float_param_col(&mut cols[1], "TEMPO (FREE)", &self.params.tempo, &setter, 190.0);
                bool_param_checkbox(&mut cols[2], "Sync to host tempo", &self.params.sync_tempo, &setter);
                bool_param_checkbox(
                    &mut cols[2],
                    "Sequencer follows transport",
                    &self.params.sequencer,
                    &setter,
                );
            });
            ui.add_space(8.0);

            section_label(ui, "PADS  ·  MIDI NOTES 36–83");
            ui.add_space(4.0);
            ui.horizontal(|ui| {
                for group in 0..4u8 {
                    let accent = GROUP_COLORS[group as usize];
                    ui.vertical(|ui| {
                        ui.label(
                            RichText::new(format!("GROUP {}", ["A", "B", "C", "D"][group as usize]))
                                .font(FontId::monospace(11.0))
                                .color(accent)
                                .strong(),
                        );
                        let led = self.shared.pad_led_masks[group as usize].load(Ordering::Relaxed);
                        for row in 0..4u8 {
                            ui.horizontal(|ui| {
                                for col in 0..3u8 {
                                    let pad = row * 3 + col;
                                    let lit = (led >> pad) & 1 != 0;
                                    let fill = if lit { accent } else { PANEL };
                                    let text_color = if lit { BG } else { TEXT };
                                    let button = egui::Button::new(
                                        RichText::new(PAD_LABELS[pad as usize])
                                            .font(FontId::proportional(13.0))
                                            .color(text_color),
                                    )
                                    .fill(fill)
                                    .stroke(Stroke::new(1.0, accent))
                                    .min_size(Vec2::new(42.0, 26.0));
                                    if ui.add(button).clicked() {
                                        let _ = self.triggers.push((group, pad, 112));
                                    }
                                }
                            });
                        }
                    });
                    ui.add_space(8.0);
                }
            });
            ui.add_space(6.0);
            ui.label(
                RichText::new(
                    "Click pads or send MIDI 36–83 (36–47 = A … 72–83 = D). Host transport drives the groove.",
                )
                .font(FontId::proportional(11.0))
                .color(MUTED),
            );
        });
    }
}

fn header(ui: &mut egui::Ui, shared: &SharedState) {
    ui.horizontal(|ui| {
        ui.vertical(|ui| {
            ui.label(
                RichText::new("Noel")
                    .font(FontId::proportional(34.0))
                    .color(GOLD)
                    .strong(),
            );
            ui.label(
                RichText::new("festive sampler  ·  VST3 instrument")
                    .font(FontId::proportional(13.0))
                    .color(MUTED),
            );
        });
        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
            let playing = shared.transport_state.load(Ordering::Relaxed) != 0;
            let bpm = shared.tempo_centi_bpm.load(Ordering::Relaxed) as f32 / 100.0;
            let voices = shared.active_voices.load(Ordering::Relaxed);
            ui.label(
                RichText::new(format!(
                    "{}  ·  {:.1} BPM  ·  voices {}",
                    if playing { "PLAYING" } else { "STOPPED" },
                    bpm,
                    voices
                ))
                .font(FontId::monospace(12.0))
                .color(if playing { GOLD } else { MUTED }),
            );
        });
    });
}

fn section_label(ui: &mut egui::Ui, text: &str) {
    ui.label(
        RichText::new(text)
            .font(FontId::monospace(11.0))
            .color(GOLD)
            .strong(),
    );
}

fn float_param_col(
    ui: &mut egui::Ui,
    label: &str,
    param: &FloatParam,
    setter: &ParamSetter,
    width: f32,
) {
    ui.label(
        RichText::new(label)
            .font(FontId::monospace(10.0))
            .color(MUTED),
    );
    ui.add(widgets::ParamSlider::for_param(param, setter).with_width(width));
}

fn bool_param_checkbox(ui: &mut egui::Ui, label: &str, param: &BoolParam, setter: &ParamSetter) {
    let mut value = param.value();
    if ui
        .checkbox(&mut value, RichText::new(label).color(TEXT))
        .changed()
    {
        setter.begin_set_parameter(param);
        setter.set_parameter(param, value);
        setter.end_set_parameter(param);
    }
}

// Silence unused import warning if BORDER is only used by the palette later.
#[allow(dead_code)]
const _BORDER: Color32 = BORDER;
