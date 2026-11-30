//! Leonuesen X2's start window and its settings menu while the game runs (F1 in the game's window).
//!
//! The launcher (packaging/appimage/AppRun.sh) starts it with the settings as arguments (`KEY=VALUE`,
//! the keys of its `menu.conf`) and reads what it prints when it closes: a line `set KEY=VALUE` for each
//! setting changed, then `action ...`. It changes no file itself; the launcher writes the settings and
//! starts, restarts or ends the game. The look follows Leonuesen Dark's menu.
//!
//! Without `--launcher`: the F1 menu over the running game. Actions: `back`, `restart` (end the game
//! and start it again with the settings), `quit`.
//!
//! `--launcher`: the window before the game. It also gets `GAME_DIR`, `TITLE_EXE`, `PROTON`, `REBAR`
//! (`on`, `off` or empty) and `UPDATE` (a newer version, or empty). Actions: `play`, `update`,
//! `folder` (choose the game folder again), `proton` (choose Proton again), `logs`, `quit`.

use std::cell::RefCell;
use std::rc::Rc;

use eframe::egui;
use egui::{Color32, FontId, RichText, Rounding, Stroke, TextStyle};

const PAGE: Color32 = Color32::from_rgb(0x14, 0x16, 0x1A);
const RAISED: Color32 = Color32::from_rgb(0x1C, 0x1F, 0x24);
const RAISED_HOVER: Color32 = Color32::from_rgb(0x23, 0x27, 0x2D);
const LINE: Color32 = Color32::from_rgb(0x2C, 0x30, 0x37);
const LINE_STRONG: Color32 = Color32::from_rgb(0x3D, 0x43, 0x4C);
const INK: Color32 = Color32::from_rgb(0xED, 0xEF, 0xF2);
const INK_SOFT: Color32 = Color32::from_rgb(0xA2, 0xA9, 0xB3);
const INK_FAINT: Color32 = Color32::from_rgb(0x6E, 0x76, 0x81);
const BRAND: Color32 = Color32::from_rgb(0x3D, 0x63, 0xE6);
const BRAND_HOVER: Color32 = Color32::from_rgb(0x4B, 0x70, 0xF0);
const GO: Color32 = Color32::from_rgb(0x5F, 0xB0, 0x8A);
const GO_HOVER: Color32 = Color32::from_rgb(0x70, 0xC0, 0x9A);
const GO_INK: Color32 = Color32::from_rgb(0x06, 0x15, 0x0E);
const WARN: Color32 = Color32::from_rgb(0xE2, 0xB8, 0x6B);
const BAD: Color32 = Color32::from_rgb(0xE2, 0x77, 0x6B);

/// The title's own graphics settings (`LEONUESEN_GRAPHICS`), shown in this order.
const GRAPHICS: [&str; 3] = ["maximal", "performance", "game"];

/// The settings, as the launcher's keys hold them. All take effect at the game's next start: the title
/// reads its console, display and settings when it starts.
#[derive(Clone, PartialEq)]
struct Values {
    /// `LEONUESEN_CONSOLE`: Series X (the full picture of the big console) or Series S (default).
    series_x: bool,
    /// `LEONUESEN_DISPLAY`: the title is told a 3840x2160 display, else 1920x1080 (default).
    display_4k: bool,
    /// `LEONUESEN_FULLSCREEN`: the window as large as the screen, else at most 1600x900.
    fullscreen: bool,
    /// `LEONUESEN_GRAPHICS`: index into [`GRAPHICS`].
    graphics: usize,
    /// `LEONUESEN_HUD`: MangoHud's overlay (on unless 0).
    hud: bool,
}

fn on(value: &str) -> bool {
    !value.is_empty() && value != "0"
}

impl Values {
    fn from_args(values: &[(String, String)]) -> Values {
        let get = |key: &str| values.iter().find(|(k, _)| k == key).map(|(_, v)| v.as_str()).unwrap_or("");
        Values {
            series_x: get("LEONUESEN_CONSOLE") == "series-x",
            display_4k: get("LEONUESEN_DISPLAY") == "4k",
            fullscreen: on(get("LEONUESEN_FULLSCREEN")),
            graphics: GRAPHICS.iter().position(|g| *g == get("LEONUESEN_GRAPHICS")).unwrap_or(0),
            hud: get("LEONUESEN_HUD") != "0",
        }
    }

    fn pairs(&self) -> Vec<(&'static str, String)> {
        vec![
            ("LEONUESEN_CONSOLE", if self.series_x { "series-x" } else { "series-s" }.to_owned()),
            ("LEONUESEN_DISPLAY", if self.display_4k { "4k" } else { "1080p" }.to_owned()),
            ("LEONUESEN_FULLSCREEN", if self.fullscreen { "1" } else { "0" }.to_owned()),
            ("LEONUESEN_GRAPHICS", GRAPHICS[self.graphics.min(GRAPHICS.len() - 1)].to_owned()),
            ("LEONUESEN_HUD", if self.hud { "1" } else { "0" }.to_owned()),
        ]
    }
}

/// What the window tells the launcher when it closes.
#[derive(Default)]
struct Outcome {
    changed: Vec<(&'static str, String)>,
    action: Option<&'static str>,
}

fn theme(ctx: &egui::Context) {
    let mut style = (*ctx.style()).clone();
    style.text_styles.insert(TextStyle::Body, FontId::proportional(15.0));
    style.text_styles.insert(TextStyle::Button, FontId::proportional(15.0));
    style.text_styles.insert(TextStyle::Small, FontId::proportional(12.0));
    style.text_styles.insert(TextStyle::Heading, FontId::proportional(24.0));
    style.spacing.item_spacing = egui::vec2(10.0, 10.0);
    style.spacing.button_padding = egui::vec2(14.0, 8.0);
    style.spacing.interact_size.y = 30.0;
    let v = &mut style.visuals;
    *v = egui::Visuals::dark();
    v.override_text_color = Some(INK);
    v.panel_fill = PAGE;
    v.window_fill = PAGE;
    v.extreme_bg_color = PAGE;
    v.faint_bg_color = RAISED;
    v.selection.bg_fill = BRAND;
    v.selection.stroke = Stroke::new(1.0_f32, INK);
    v.hyperlink_color = BRAND_HOVER;
    let round = Rounding::same(8.0_f32);
    v.widgets.noninteractive.bg_fill = RAISED;
    v.widgets.noninteractive.bg_stroke = Stroke::new(1.0_f32, LINE);
    v.widgets.noninteractive.fg_stroke = Stroke::new(1.0_f32, INK_SOFT);
    v.widgets.noninteractive.rounding = round;
    v.widgets.inactive.bg_fill = RAISED_HOVER;
    v.widgets.inactive.weak_bg_fill = RAISED_HOVER;
    v.widgets.inactive.bg_stroke = Stroke::new(1.0_f32, LINE_STRONG);
    v.widgets.inactive.fg_stroke = Stroke::new(1.0_f32, INK);
    v.widgets.inactive.rounding = round;
    v.widgets.hovered.bg_fill = LINE;
    v.widgets.hovered.weak_bg_fill = LINE;
    v.widgets.hovered.bg_stroke = Stroke::new(1.0_f32, BRAND_HOVER);
    v.widgets.hovered.fg_stroke = Stroke::new(1.5_f32, INK);
    v.widgets.hovered.rounding = round;
    v.widgets.active.bg_fill = BRAND;
    v.widgets.active.weak_bg_fill = BRAND;
    v.widgets.active.bg_stroke = Stroke::new(1.0_f32, BRAND_HOVER);
    v.widgets.active.fg_stroke = Stroke::new(1.5_f32, INK);
    v.widgets.active.rounding = round;
    ctx.set_style(style);
}

/// Several choices side by side; `chosen` is the index of the one chosen.
fn choices(ui: &mut egui::Ui, chosen: &mut usize, labels: &[&str]) {
    ui.spacing_mut().item_spacing.x = 4.0;
    // Right to left: the last first.
    for (index, label) in labels.iter().enumerate().rev() {
        let on = *chosen == index;
        let text = RichText::new(*label).color(if on { INK } else { INK_SOFT });
        let button = egui::Button::new(text)
            .fill(if on { BRAND } else { RAISED_HOVER })
            .stroke(Stroke::new(1.0_f32, if on { BRAND_HOVER } else { LINE_STRONG }))
            .min_size(egui::vec2(96.0, 30.0));
        if ui.add(button).clicked() {
            *chosen = index;
        }
    }
}

/// Two choices; whether the second is chosen.
fn choice(ui: &mut egui::Ui, second: &mut bool, labels: [&str; 2]) {
    let mut chosen = usize::from(*second);
    choices(ui, &mut chosen, &labels);
    *second = chosen == 1;
}

/// A row: a title with a line below it on the left, the control on the right.
fn row(ui: &mut egui::Ui, title: &str, hint: &str, control: impl FnOnce(&mut egui::Ui)) {
    ui.horizontal(|ui| {
        ui.set_min_height(44.0);
        ui.vertical(|ui| {
            ui.spacing_mut().item_spacing.y = 2.0;
            ui.label(RichText::new(title).size(15.5).color(INK));
            ui.label(RichText::new(hint).size(12.0).color(INK_FAINT));
        });
        ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), control);
    });
}

fn card(ui: &mut egui::Ui, add: impl FnOnce(&mut egui::Ui)) {
    egui::Frame::none()
        .fill(RAISED)
        .stroke(Stroke::new(1.0_f32, LINE))
        .rounding(Rounding::same(12.0_f32))
        .inner_margin(egui::Margin::symmetric(16.0_f32, 10.0_f32))
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            add(ui);
        });
}

/// A coloured box with one line of text.
fn note(ui: &mut egui::Ui, text: &str, color: Color32) {
    egui::Frame::none()
        .fill(Color32::from_rgba_unmultiplied(color.r(), color.g(), color.b(), 0x1F))
        .stroke(Stroke::new(1.0_f32, color))
        .rounding(Rounding::same(10.0_f32))
        .inner_margin(egui::Margin::symmetric(14.0_f32, 8.0_f32))
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            ui.label(RichText::new(text).size(13.0).color(color));
        });
}

fn big_button(text: &str, fill: Color32, ink: Color32, line: Color32) -> egui::Button<'static> {
    egui::Button::new(RichText::new(text.to_owned()).size(15.5).strong().color(ink))
        .fill(fill)
        .stroke(Stroke::new(1.0_f32, line))
        .rounding(Rounding::same(10.0_f32))
        .min_size(egui::vec2(150.0, 42.0))
}

fn small_button(text: &str) -> egui::Button<'static> {
    egui::Button::new(RichText::new(text.to_owned()).size(13.5).color(INK))
        .fill(RAISED_HOVER)
        .stroke(Stroke::new(1.0_f32, LINE))
        .rounding(Rounding::same(8.0_f32))
        .min_size(egui::vec2(96.0, 30.0))
}

fn header(ui: &mut egui::Ui, version: &str, line: &str) {
    ui.horizontal(|ui| {
        ui.label(RichText::new("Leonuesen X2").size(26.0).strong().color(INK));
        ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
            ui.label(RichText::new(version).size(12.0).color(INK_FAINT));
        });
    });
    ui.label(RichText::new(line).size(13.0).color(INK_SOFT));
    ui.add_space(6.0);
}

/// The settings, in the F1 menu and in the start window.
fn setting_rows(ui: &mut egui::Ui, now: &mut Values) {
    ui.label(RichText::new("GRAFIK").size(11.5).strong().color(INK_FAINT));
    row(ui, "Konsole", "S: weniger Last und Speicher (8-GB-Karten) · X: volle Grafik", |ui| {
        choice(ui, &mut now.series_x, ["Series S", "Series X"]);
    });
    ui.separator();
    row(ui, "Bildgröße fürs Spiel", "Das Spiel rendert für diese Größe · 4K: viel mehr Last, mit Series S nicht sinnvoll", |ui| {
        choice(ui, &mut now.display_4k, ["1080p", "4K"]);
    });
    ui.separator();
    row(ui, "Spielgrafik", "Weniger Objekte und Gras in der Ferne = mehr fps", |ui| {
        choices(ui, &mut now.graphics, &["Minimal", "Niedrig", "Wie im Spiel"]);
    });
    ui.add_space(4.0);
    ui.label(RichText::new("ANZEIGE").size(11.5).strong().color(INK_FAINT));
    row(ui, "Fenster", "Fenster bis 1600×900 oder so groß wie der Bildschirm", |ui| {
        choice(ui, &mut now.fullscreen, ["Fenster", "Vollbild"]);
    });
    ui.separator();
    row(ui, "Leistungsanzeige", "MangoHud: fps, Bildzeit, Auslastung von Karte und Prozessor", |ui| {
        choice(ui, &mut now.hud, ["Aus", "An"]);
    });
}

/// The F1 menu over the running game.
struct Menu {
    before: Values,
    now: Values,
    version: String,
    outcome: Rc<RefCell<Outcome>>,
    closing: bool,
}

/// The window before the game.
struct Launcher {
    before: Values,
    now: Values,
    version: String,
    game_dir: String,
    title_exe: String,
    proton: String,
    rebar: String,
    update: String,
    outcome: Rc<RefCell<Outcome>>,
    closing: bool,
}

/// Fills `outcome` with what changed and the action, once.
fn finish(outcome: &Rc<RefCell<Outcome>>, closing: &mut bool, before: &Values, now: &Values, action: &'static str) {
    if *closing {
        return;
    }
    *closing = true;
    let before = before.pairs();
    let mut outcome = outcome.borrow_mut();
    outcome.changed = now.pairs().into_iter().filter(|pair| !before.contains(pair)).collect();
    outcome.action = Some(action);
}

impl Menu {
    fn finish(&mut self, ctx: &egui::Context, action: &'static str) {
        finish(&self.outcome, &mut self.closing, &self.before, &self.now, action);
        ctx.send_viewport_cmd(egui::ViewportCommand::Close);
    }
}

impl Launcher {
    fn finish(&mut self, ctx: &egui::Context, action: &'static str) {
        finish(&self.outcome, &mut self.closing, &self.before, &self.now, action);
        ctx.send_viewport_cmd(egui::ViewportCommand::Close);
    }
}

impl eframe::App for Menu {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        if ctx.input(|i| i.key_pressed(egui::Key::Escape) || i.key_pressed(egui::Key::F1)) {
            self.finish(ctx, "back");
        }
        if ctx.input(|i| i.viewport().close_requested()) {
            // The window's own close button: back to the game, with what was changed.
            finish(&self.outcome, &mut self.closing, &self.before, &self.now, "back");
        }
        egui::CentralPanel::default()
            .frame(egui::Frame::none().fill(PAGE).inner_margin(egui::Margin::same(22.0_f32)))
            .show(ctx, |ui| {
                header(ui, &self.version, "Einstellungen · Das Spiel läuft im Hintergrund weiter.  (F1 / Esc: zurück)");
                card(ui, |ui| setting_rows(ui, &mut self.now));
                ui.add_space(4.0);
                let changed = self.now != self.before;
                if changed {
                    note(ui, "Änderungen wirken nach „Neu starten“: das Spiel startet dann mit ihnen neu (ungesicherter Fortschritt geht verloren).", WARN);
                } else {
                    ui.label(RichText::new("Alle Einstellungen wirken beim nächsten Start des Spiels.").size(13.0).color(INK_FAINT));
                }
                ui.add_space(8.0);
                ui.horizontal(|ui| {
                    if ui.add(big_button("Zurück zum Spiel", BRAND, INK, BRAND_HOVER)).clicked() {
                        self.finish(ctx, "back");
                    }
                    let restart = if changed { "Neu starten ✔" } else { "Neu starten" };
                    if ui.add(big_button(restart, GO, GO_INK, GO_HOVER)).clicked() {
                        self.finish(ctx, "restart");
                    }
                    ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                        let quit = big_button("Beenden", RAISED_HOVER, BAD, BAD).min_size(egui::vec2(110.0, 42.0));
                        if ui.add(quit).clicked() {
                            self.finish(ctx, "quit");
                        }
                    });
                });
            });
    }
}

/// The last part of a path, or all of it.
fn file_name(path: &str) -> &str {
    path.rsplit('/').find(|part| !part.is_empty()).unwrap_or(path)
}

impl eframe::App for Launcher {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        if ctx.input(|i| i.viewport().close_requested()) {
            // The window's own close button: nothing starts, what was changed is kept.
            finish(&self.outcome, &mut self.closing, &self.before, &self.now, "quit");
        }
        let ready = !self.game_dir.is_empty();
        if ready && ctx.input(|i| i.key_pressed(egui::Key::Enter)) {
            self.finish(ctx, "play");
        }
        let mut action = None;
        egui::TopBottomPanel::bottom("start")
            .frame(egui::Frame::none().fill(PAGE).inner_margin(egui::Margin::symmetric(22.0_f32, 14.0_f32)))
            .show(ctx, |ui| {
                let hint = if ready { "Im Spiel öffnet F1 die Einstellungen." } else { "Zuerst den Ordner mit deinen Spieldateien wählen." };
                ui.label(RichText::new(hint).size(12.5).color(INK_FAINT));
                ui.add_space(4.0);
                ui.horizontal(|ui| {
                    if ui.add_enabled(ready, big_button("▶  Spielen", GO, GO_INK, GO_HOVER)).clicked() {
                        action = Some("play");
                    }
                    ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                        let quit = big_button("Beenden", RAISED_HOVER, BAD, BAD).min_size(egui::vec2(110.0, 42.0));
                        if ui.add(quit).clicked() {
                            action = Some("quit");
                        }
                        if ui.add(small_button("Logs").min_size(egui::vec2(80.0, 42.0))).clicked() {
                            action = Some("logs");
                        }
                    });
                });
            });
        egui::CentralPanel::default()
            .frame(egui::Frame::none().fill(PAGE).inner_margin(egui::Margin::same(22.0_f32)))
            .show(ctx, |ui| {
                header(ui, &self.version, "Start · der direkte Vulkan-Renderer (VKtory) mit Proton");
                egui::ScrollArea::vertical().auto_shrink([false, false]).show(ui, |ui| {
                    if !self.update.is_empty() {
                        card(ui, |ui| {
                            row(ui, &format!("Update verfügbar: {}", self.update), "Einstellungen, Spielstände, Shader und Logs bleiben", |ui| {
                                if ui.add(big_button("Aktualisieren", BRAND, INK, BRAND_HOVER)).clicked() {
                                    action = Some("update");
                                }
                            });
                        });
                    }
                    if self.rebar == "off" {
                        note(
                            ui,
                            "Resizable BAR ist aus: Der Spielspeicher, den die Karte ständig liest, liegt dann im RAM statt im VRAM. \
                             Einschalten im BIOS: „Above 4G Decoding“ und „Re-Size BAR Support“ (CSM aus).",
                            WARN,
                        );
                    }
                    card(ui, |ui| {
                        ui.label(RichText::new("SPIEL").size(11.5).strong().color(INK_FAINT));
                        let folder = if ready { self.game_dir.as_str() } else { "noch nicht gewählt" };
                        row(ui, "Spielordner", folder, |ui| {
                            if ui.add(small_button(if ready { "Ändern …" } else { "Wählen …" })).clicked() {
                                action = Some("folder");
                            }
                        });
                        if !self.title_exe.is_empty() {
                            ui.separator();
                            row(ui, "Programm", file_name(&self.title_exe), |_| {});
                        }
                        ui.separator();
                        let proton = if self.proton.is_empty() { "wird beim Start gewählt" } else { file_name(&self.proton) };
                        row(ui, "Proton", proton, |ui| {
                            if ui.add(small_button("Ändern …")).clicked() {
                                action = Some("proton");
                            }
                        });
                    });
                    card(ui, |ui| setting_rows(ui, &mut self.now));
                });
            });
        if let Some(action) = action {
            self.finish(ctx, action);
        }
    }
}

fn main() -> eframe::Result<()> {
    let mut version = String::new();
    let mut values = Vec::new();
    let mut launcher = false;
    let mut args = std::env::args().skip(1);
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--version" => version = args.next().unwrap_or_default(),
            "--launcher" => launcher = true,
            _ => {
                if let Some((key, value)) = arg.split_once('=') {
                    values.push((key.to_owned(), value.to_owned()));
                }
            }
        }
    }
    let get = |key: &str| values.iter().find(|(k, _)| k == key).map(|(_, v)| v.clone()).unwrap_or_default();
    let before = Values::from_args(&values);
    let outcome = Rc::new(RefCell::new(Outcome::default()));
    let shared = outcome.clone();
    if launcher {
        let options = eframe::NativeOptions {
            viewport: egui::ViewportBuilder::default()
                .with_title("Leonuesen X2 – Start")
                .with_app_id("leonuesen-x2-menu")
                .with_inner_size([720.0, 780.0])
                .with_min_inner_size([640.0, 600.0]),
            centered: true,
            ..Default::default()
        };
        let launcher = Launcher {
            now: before.clone(),
            before,
            version,
            game_dir: get("GAME_DIR"),
            title_exe: get("TITLE_EXE"),
            proton: get("PROTON"),
            rebar: get("REBAR"),
            update: get("UPDATE"),
            outcome: shared,
            closing: false,
        };
        eframe::run_native(
            "leonuesen-x2-launcher",
            options,
            Box::new(move |cc| {
                theme(&cc.egui_ctx);
                Ok(Box::new(launcher))
            }),
        )?;
    } else {
        let options = eframe::NativeOptions {
            viewport: egui::ViewportBuilder::default()
                .with_title("Leonuesen X2 – Einstellungen")
                .with_app_id("leonuesen-x2-menu")
                .with_inner_size([700.0, 640.0])
                .with_min_inner_size([640.0, 600.0])
                .with_always_on_top(),
            centered: true,
            ..Default::default()
        };
        let menu = Menu { now: before.clone(), before, version, outcome: shared, closing: false };
        eframe::run_native(
            "leonuesen-x2-menu",
            options,
            Box::new(move |cc| {
                theme(&cc.egui_ctx);
                Ok(Box::new(menu))
            }),
        )?;
    }
    let outcome = outcome.borrow();
    for (key, value) in &outcome.changed {
        println!("set {key}={value}");
    }
    let fallback = if launcher { "quit" } else { "back" };
    println!("action {}", outcome.action.unwrap_or(fallback));
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn args(pairs: &[(&str, &str)]) -> Vec<(String, String)> {
        pairs.iter().map(|(k, v)| (k.to_string(), v.to_string())).collect()
    }

    #[test]
    fn defaults_are_the_launchers() {
        let v = Values::from_args(&[]);
        assert!(!v.series_x && !v.display_4k && !v.fullscreen && v.hud);
        assert_eq!(v.graphics, 0);
        assert_eq!(
            v.pairs(),
            vec![
                ("LEONUESEN_CONSOLE", "series-s".to_owned()),
                ("LEONUESEN_DISPLAY", "1080p".to_owned()),
                ("LEONUESEN_FULLSCREEN", "0".to_owned()),
                ("LEONUESEN_GRAPHICS", "maximal".to_owned()),
                ("LEONUESEN_HUD", "1".to_owned()),
            ]
        );
    }

    #[test]
    fn values_round_trip() {
        let given = args(&[
            ("LEONUESEN_CONSOLE", "series-x"),
            ("LEONUESEN_DISPLAY", "4k"),
            ("LEONUESEN_FULLSCREEN", "1"),
            ("LEONUESEN_GRAPHICS", "game"),
            ("LEONUESEN_HUD", "0"),
        ]);
        let v = Values::from_args(&given);
        let back: Vec<(String, String)> = v.pairs().into_iter().map(|(k, v)| (k.to_owned(), v)).collect();
        assert_eq!(back, given);
    }

    #[test]
    fn only_changes_are_told() {
        let outcome = Rc::new(RefCell::new(Outcome::default()));
        let before = Values::from_args(&[]);
        let mut now = before.clone();
        now.series_x = true;
        let mut closing = false;
        finish(&outcome, &mut closing, &before, &now, "restart");
        finish(&outcome, &mut closing, &before, &before, "quit");
        let o = outcome.borrow();
        assert_eq!(o.changed, vec![("LEONUESEN_CONSOLE", "series-x".to_owned())]);
        assert_eq!(o.action, Some("restart"));
    }
}
