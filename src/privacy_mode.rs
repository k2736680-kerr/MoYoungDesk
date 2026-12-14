use crate::ui_interface::get_option;
use base::config::keys;
#[cfg(windows)]
use crate::{
    display_service,
    ipc::{connect, Data},
    platform::is_installed,
};
#[cfg(windows)]
use hbb_common::tokio;
use hbb_common::{anyhow::anyhow, bail, lazy_static, tokio::sync::oneshot, ResultType};
use serde_derive::{Deserialize, Serialize};
use std::{
    collections::HashMap,
    sync::{Arc, Mutex},
};

#[cfg(windows)]
pub mod win_exclude_from_capture;
#[cfg(windows)]
mod win_input;
#[cfg(windows)]
pub mod win_mag;
#[cfg(windows)]
pub mod win_topmost_window;

#[cfg(target_os = "macos")]
pub mod macos;

#[cfg(test)]
mod force_secure_tests;

pub mod scenario_decision;

#[cfg(windows)]
mod win_virtual_display;
#[cfg(windows)]
pub use win_virtual_display::{check_privacy_mode, restore_reg_connectivity};

pub const INVALID_PRIVACY_MODE_CONN_ID: i32 = 0;
pub const OCCUPIED: &'static str = "Privacy occupied by another one.";
pub const TURN_OFF_OTHER_ID: &'static str =
    "Failed to turn off privacy mode that belongs to someone else.";
pub const NO_PHYSICAL_DISPLAYS: &'static str = "no_need_privacy_mode_no_physical_displays_tip";

pub const PRIVACY_MODE_IMPL_WIN_MAG: &str = "privacy_mode_impl_mag";
pub const PRIVACY_MODE_IMPL_WIN_EXCLUDE_FROM_CAPTURE: &str =
    "privacy_mode_impl_exclude_from_capture";
pub const PRIVACY_MODE_IMPL_WIN_VIRTUAL_DISPLAY: &str = "privacy_mode_impl_virtual_display";

#[derive(Debug, Serialize, Deserialize, Clone)]
#[serde(tag = "t", content = "c")]
pub enum PrivacyModeState {
    OffSucceeded,
    OffByPeer,
    OffUnknown,
}

pub trait PrivacyMode: Sync + Send {
    fn is_async_privacy_mode(&self) -> bool;

    fn init(&self) -> ResultType<()>;
    fn clear(&mut self);
    fn turn_on_privacy(&mut self, conn_id: i32) -> ResultType<bool>;
    fn turn_off_privacy(&mut self, conn_id: i32, state: Option<PrivacyModeState>)
        -> ResultType<()>;

    fn pre_conn_id(&self) -> i32;

    fn get_impl_key(&self) -> &str;

    #[cfg(windows)]
    fn add_prepared_virtual_display(&mut self, _index: u32) -> ResultType<()> {
        bail!(
            "Prepared virtual displays are unsupported for {}",
            self.get_impl_key()
        );
    }

    #[inline]
    fn check_on_conn_id(&self, conn_id: i32) -> ResultType<bool> {
        let pre_conn_id = self.pre_conn_id();
        if pre_conn_id == conn_id {
            return Ok(true);
        }
        if pre_conn_id != INVALID_PRIVACY_MODE_CONN_ID {
            bail!(OCCUPIED);
        }
        Ok(false)
    }

    /// `INVALID_PRIVACY_MODE_CONN_ID` deliberately bypasses the ownership check, meaning
    /// "turn it off whoever owns it": shutdown (`ipc::Data::Close`), `reset_all`, and
    /// `TurnOnGuard`, which undoes a half-finished turn-on however far it got. A caller
    /// acting for one connection must pass that connection's own id, or it can turn off
    /// privacy mode belonging to another.
    #[inline]
    fn check_off_conn_id(&self, conn_id: i32) -> ResultType<()> {
        let pre_conn_id = self.pre_conn_id();
        if pre_conn_id != INVALID_PRIVACY_MODE_CONN_ID
            && conn_id != INVALID_PRIVACY_MODE_CONN_ID
            && pre_conn_id != conn_id
        {
            bail!(TURN_OFF_OTHER_ID)
        }
        Ok(())
    }
}

/// MO YOUNG: master switch (force-secure-privacy) is on unless explicitly "N".
#[inline]
pub fn is_force_secure_privacy_enabled() -> bool {
    use hbb_common::config::{option2bool, Config};
    option2bool(
        keys::OPTION_FORCE_SECURE_PRIVACY,
        &Config::get_option(keys::OPTION_FORCE_SECURE_PRIVACY),
    )
}

/// Scenario privacy policy active: master switch on AND privacy-policy != "off".
/// Default policy value is "scenario".
#[inline]
pub fn is_scenario_privacy_policy_enabled() -> bool {
    if !is_force_secure_privacy_enabled() {
        return false;
    }
    use hbb_common::config::Config;
    let v = Config::get_option(keys::OPTION_PRIVACY_POLICY);
    v.is_empty() || v.eq_ignore_ascii_case("scenario")
}

/// Idle threshold (seconds) for treating an unlocked host as unattended.
/// Default is ~2 minutes. A persisted value is used only when it is positive.
pub fn scenario_idle_secs() -> u64 {
    use hbb_common::config::Config;
    Config::get_option(keys::OPTION_SCENARIO_IDLE_SECS)
        .parse::<u64>()
        .ok()
        .filter(|v| *v > 0)
        .unwrap_or(scenario_decision::ACTIVE_IDLE_SECS)
}

/// Current host classification plus the signals used for the decision log.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub fn current_host_signals() -> scenario_decision::HostSignals {
    let idle_secs = {
        #[cfg(windows)]
        {
            crate::platform::windows::idle_seconds()
        }
        #[cfg(target_os = "macos")]
        {
            crate::platform::macos::idle_seconds()
        }
        #[cfg(target_os = "linux")]
        {
            crate::platform::linux::idle_seconds()
        }
        #[cfg(not(any(windows, target_os = "macos", target_os = "linux")))]
        {
            0
        }
    };
    let locked = crate::platform::is_locked();
    let login_window = crate::platform::is_prelogin();
    #[cfg(windows)]
    let login_window = login_window || crate::platform::is_logon_ui().unwrap_or(false);
    let screensaver = {
        #[cfg(windows)]
        {
            crate::platform::windows::is_screensaver()
        }
        #[cfg(target_os = "macos")]
        {
            crate::platform::macos::is_screensaver()
        }
        #[cfg(not(any(windows, target_os = "macos")))]
        {
            false
        }
    };
    let console_user_desktop = {
        #[cfg(windows)]
        {
            crate::platform::windows::console_session_on_user_desktop()
        }
        #[cfg(target_os = "macos")]
        {
            crate::platform::macos::console_session_on_user_desktop()
        }
        #[cfg(not(any(windows, target_os = "macos")))]
        {
            !login_window
        }
    };
    scenario_decision::HostSignals {
        locked,
        login_window,
        screensaver,
        console_user_desktop,
        idle_secs,
        idle_threshold_secs: scenario_idle_secs(),
    }
}

#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub fn current_host_state() -> scenario_decision::HostState {
    scenario_decision::classify_host(current_host_signals())
}

/// Drop persisted options that used to force privacy or lock on connect.
/// The scenario decision ignores them; this removes them from disk.
pub fn migrate_stale_privacy_options() {
    use hbb_common::config::Config;
    const STALE: &[&str] = &[
        "force-lock",
        "force-lock-on-connect",
        "lock-on-connect",
        "enable-privacy-on-connect",
        "privacy-on-connect",
        "privacy-mode-on-connect",
        "enable-privacy-mode-on-connect",
    ];
    let mut opts = Config::get_options();
    let mut changed = false;
    for key in STALE {
        if opts.remove(*key).is_some() {
            changed = true;
        }
    }
    if changed {
        Config::set_options(opts);
        hbb_common::log::info!("privacy-decision: migrated stale force privacy/lock options");
    }
    // Unknown keys may not be loaded into the option map. Strip them from the config files.
    let config_dir = Config::path("");
    let config_dir = if config_dir.is_file() {
        config_dir.parent().map(|p| p.to_path_buf()).unwrap_or(config_dir)
    } else {
        config_dir
    };
    let dirs = [
        config_dir.clone(),
        config_dir.parent().map(|p| p.to_path_buf()).unwrap_or(config_dir),
    ];
    for dir in dirs {
        let Ok(entries) = std::fs::read_dir(&dir) else {
            continue;
        };
        for entry in entries.flatten() {
            let path = entry.path();
            if path.extension().and_then(|e| e.to_str()) != Some("toml") {
                continue;
            }
            let Ok(text) = std::fs::read_to_string(&path) else {
                continue;
            };
            if !STALE.iter().any(|k| text.contains(k)) {
                continue;
            }
            let filtered = text
                .lines()
                .filter(|line| {
                    let trimmed = line.trim_start();
                    !STALE.iter().any(|k| trimmed.starts_with(k))
                })
                .collect::<Vec<_>>()
                .join("\n");
            let _ = std::fs::write(&path, filtered + "\n");
            hbb_common::log::info!(
                "privacy-decision: removed stale force keys from {}",
                path.display()
            );
        }
    }
    // Per-peer saved privacy is a controller option. Clear force keys if a peer
    // file still carries them, so an old saved choice cannot force the host.
    let peers = Config::path("peers");
    if let Ok(entries) = std::fs::read_dir(&peers) {
        for entry in entries.flatten() {
            let path = entry.path();
            if path.extension().and_then(|e| e.to_str()) != Some("toml") {
                continue;
            }
            let Ok(text) = std::fs::read_to_string(&path) else {
                continue;
            };
            if !STALE.iter().any(|k| text.contains(k)) && !text.contains("force-lock") {
                continue;
            }
            let filtered: String = text
                .lines()
                .filter(|line| {
                    let trimmed = line.trim_start();
                    !STALE.iter().any(|k| trimmed.starts_with(k))
                })
                .collect::<Vec<_>>()
                .join("\n");
            let _ = std::fs::write(&path, filtered);
        }
    }
}

pub const PRIVACY_SWITCH_ALLOW: &str = "allow-controller-privacy-screen";
pub const PRIVACY_SWITCH_AUTO_AWAY: &str = "auto-privacy-when-away";
pub const PRIVACY_SWITCH_LOCK_DISCONNECT: &str = "lock-after-disconnect";

fn privacy_switch_path() -> std::path::PathBuf {
    hbb_common::config::Config2::file().with_file_name("privacy-switches.toml")
}

fn read_privacy_switch(key: &str) -> bool {
    if let Ok(text) = std::fs::read_to_string(privacy_switch_path()) {
        for line in text.lines() {
            if let Some((k, v)) = line.split_once('=') {
                if k.trim() == key {
                    return v.trim().trim_matches('\'').trim_matches('"') != "N";
                }
            }
        }
    }
    hbb_common::config::Config::get_option(key) != "N"
}

/// Controller may turn the privacy screen on.
pub fn allow_controller_privacy() -> bool {
    read_privacy_switch(PRIVACY_SWITCH_ALLOW)
}

/// Away host auto-enters privacy on password connect.
pub fn auto_privacy_when_away() -> bool {
    read_privacy_switch(PRIVACY_SWITCH_AUTO_AWAY)
}

/// Re-lock after disconnect when the host was away or locked at connect.
pub fn lock_after_disconnect() -> bool {
    read_privacy_switch(PRIVACY_SWITCH_LOCK_DISCONNECT)
}

/// Persist one host privacy switch so the server process sees it without restart.
pub fn persist_privacy_switch(key: &str, value: &str) {
    if key != PRIVACY_SWITCH_ALLOW
        && key != PRIVACY_SWITCH_AUTO_AWAY
        && key != PRIVACY_SWITCH_LOCK_DISCONNECT
    {
        return;
    }
    let mut allow = allow_controller_privacy();
    let mut auto_away = auto_privacy_when_away();
    let mut lock_disc = lock_after_disconnect();
    let on = value != "N";
    if key == PRIVACY_SWITCH_ALLOW {
        allow = on;
    } else if key == PRIVACY_SWITCH_AUTO_AWAY {
        auto_away = on;
    } else {
        lock_disc = on;
    }
    let body = format!(
        "{} = '{}'\n{} = '{}'\n{} = '{}'\n",
        PRIVACY_SWITCH_ALLOW,
        if allow { "Y" } else { "N" },
        PRIVACY_SWITCH_AUTO_AWAY,
        if auto_away { "Y" } else { "N" },
        PRIVACY_SWITCH_LOCK_DISCONNECT,
        if lock_disc { "Y" } else { "N" },
    );
    let path = privacy_switch_path();
    if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    let _ = std::fs::write(&path, body);
    hbb_common::log::info!(
        "privacy-decision: switch {}={} allow={} auto-away={} lock-disconnect={}",
        key,
        value,
        allow,
        auto_away,
        lock_disc
    );
}

static CONSENT_RESULT: Mutex<Option<(i32, bool)>> = Mutex::new(None);
static CONSENT_OPEN: Mutex<Option<i32>> = Mutex::new(None);

/// Desktop UI writes this when Allow/Deny is shown or answered.
/// The server process reads it; a log line alone is not a dialog.
pub fn privacy_consent_ui_path() -> std::path::PathBuf {
    let mut path = hbb_common::config::Config::log_path();
    path.push("privacy-consent-ui.log");
    path
}

pub fn note_privacy_consent_ui(conn_id: i32, event: &str) {
    let mut path = hbb_common::config::Config::log_path();
    let _ = std::fs::create_dir_all(&path);
    path.push("privacy-consent-ui.log");
    if let Ok(mut f) = std::fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(&path)
    {
        use std::io::Write;
        let _ = writeln!(
            f,
            "[{}] privacy-consent-ui: conn={} event={}",
            chrono::Local::now().format("%Y-%m-%d %H:%M:%S"),
            conn_id,
            event
        );
    }
    hbb_common::log::info!(
        "privacy-consent-ui: conn={} event={}",
        conn_id,
        event
    );
}

/// Show a host Allow/Deny dialog that does not depend on the minimized CM window.
pub fn request_privacy_consent(conn_id: i32) {
    {
        let mut open = CONSENT_OPEN.lock().unwrap();
        if *open == Some(conn_id) {
            return;
        }
        *open = Some(conn_id);
    }
    std::thread::spawn(move || {
        // The logged-in desktop UI, not the server process. `launchctl asuser`
        // puts the dialog on the console session; a bare osascript from
        // `--server` does not.
        #[cfg(target_os = "macos")]
        let allowed = macos_desktop_consent_dialog();
        #[cfg(not(target_os = "macos"))]
        let allowed = false;
        *CONSENT_RESULT.lock().unwrap() = Some((conn_id, allowed));
        *CONSENT_OPEN.lock().unwrap() = None;
    });
}

pub fn take_privacy_consent(conn_id: i32) -> Option<bool> {
    if let Some(allowed) = take_privacy_consent_file(conn_id) {
        return Some(allowed);
    }
    let mut slot = CONSENT_RESULT.lock().unwrap();
    match *slot {
        Some((id, allowed)) if id == conn_id => {
            *slot = None;
            Some(allowed)
        }
        _ => None,
    }
}

/// System Allow/Deny on the logged-in desktop. Returns false on deny or failure.
#[cfg(target_os = "macos")]
fn macos_desktop_consent_dialog() -> bool {
    let uid = crate::platform::macos::get_active_userid();
    let script = "display dialog \"控制端请求开启隐私屏\" buttons {\"拒绝\", \"允许\"} default button \"允许\" with title \"MoYoungDesk\"";
    let output = if uid.is_empty() || uid == "0" {
        std::process::Command::new("osascript")
            .args(["-e", script])
            .output()
    } else {
        std::process::Command::new("launchctl")
            .args(["asuser", &uid, "osascript", "-e", script])
            .output()
    };
    match output {
        Ok(out) => {
            let text = format!(
                "{}{}",
                String::from_utf8_lossy(&out.stdout),
                String::from_utf8_lossy(&out.stderr)
            );
            hbb_common::log::info!(
                "privacy-decision: consent dialog result {}",
                text.trim()
            );
            text.contains("允许")
        }
        Err(e) => {
            hbb_common::log::error!("privacy-decision: consent dialog failed: {}", e);
            false
        }
    }
}

/// Desktop UI answer. `allow` / `deny` for `conn_id`, one line, then removed.
fn privacy_consent_answer_path() -> std::path::PathBuf {
    let mut path = hbb_common::config::Config::log_path();
    path.push("privacy-consent-answer");
    path
}

fn take_privacy_consent_file(conn_id: i32) -> Option<bool> {
    let path = privacy_consent_answer_path();
    let text = std::fs::read_to_string(&path).ok()?;
    let mut parts = text.split_whitespace();
    let id = parts.next()?.parse::<i32>().ok()?;
    let answer = parts.next()?;
    if id != conn_id {
        return None;
    }
    let _ = std::fs::remove_file(&path);
    match answer {
        "allow" => Some(true),
        "deny" => Some(false),
        _ => None,
    }
}

/// Append the decision line even if the server file logger is not writing.
pub fn log_privacy_decision(state: &str, idle_secs: u64, locked: bool, action: &str) {
    #[cfg(target_os = "macos")]
    let extra = format!(" {}", crate::platform::macos::lock_debug());
    #[cfg(not(target_os = "macos"))]
    let extra = String::new();
    let line = format!(
        "privacy-decision: state={}, idle={}s, locked={}, action={}{}",
        state, idle_secs, locked, action, extra
    );
    hbb_common::log::info!("{}", line);
    let mut path = hbb_common::config::Config::log_path();
    let _ = std::fs::create_dir_all(&path);
    path.push("privacy-decision.log");
    if let Ok(mut f) = std::fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(&path)
    {
        use std::io::Write;
        let _ = writeln!(
            f,
            "[{}] {}",
            chrono::Local::now().format("%Y-%m-%d %H:%M:%S"),
            line
        );
    }
}

/// Host is unattended (AWAY): locked / login window / screensaver / idle past threshold.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub fn host_is_unattended() -> bool {
    current_host_state() == scenario_decision::HostState::Away
}

/// Mode 1 fallback (exclude-from-capture / magnifier overlay).
#[cfg(windows)]
pub fn mode1_privacy_impl() -> String {
    let supported = get_supported_privacy_mode_impl();
    for (k, _) in supported {
        if k != PRIVACY_MODE_IMPL_WIN_VIRTUAL_DISPLAY {
            return (*k).to_owned();
        }
    }
    String::new()
}

/// Preferred impl for auto secure privacy.
/// Windows: Mode 2 first only when Amyuni driver files are present (or already
/// installed); otherwise Mode 1. Never silently pick Mode 2 without a driver.
/// Empty = OS-lock only. macOS: single gamma privacy impl. Other: empty.
pub fn preferred_secure_privacy_impl() -> String {
    #[cfg(windows)]
    {
        let supported = get_supported_privacy_mode_impl();
        let mode2_listed = supported
            .iter()
            .any(|(k, _)| *k == PRIVACY_MODE_IMPL_WIN_VIRTUAL_DISPLAY);
        let mode2_ready = mode2_listed
            && is_installed()
            && crate::platform::windows::is_self_service_running()
            && (crate::virtual_display_manager::amyuni_idd::driver_files_present()
                || crate::virtual_display_manager::amyuni_idd::is_driver_installed());
        if mode2_ready {
            return PRIVACY_MODE_IMPL_WIN_VIRTUAL_DISPLAY.to_owned();
        }
        if mode2_listed
            && !crate::virtual_display_manager::amyuni_idd::driver_files_present()
            && !crate::virtual_display_manager::amyuni_idd::is_driver_installed()
        {
            hbb_common::log::warn!(
                "scenario-privacy: Mode 2 selected but usbmmidd_v2 missing next to exe; falling back to Mode 1"
            );
        }
        // Fallback blackout when IDD/Mode 2 is missing: Mode 1 overlay + OS lock.
        let m1 = mode1_privacy_impl();
        if !m1.is_empty() {
            return m1;
        }
        return String::new();
    }
    #[cfg(target_os = "macos")]
    {
        return macos::PRIVACY_MODE_IMPL.to_owned();
    }
    #[cfg(not(any(windows, target_os = "macos")))]
    {
        String::new()
    }
}

/// Before OS lock: stop *blocking* local keys so the password UI works, but keep a
/// presence hook so we can tell local unlock (host) from remote-typed unlock.
#[cfg(windows)]
pub fn unhook_input_before_lock() {
    if let Err(e) = win_input::hook_presence() {
        hbb_common::log::warn!("unhook_input_before_lock→presence: {}", e);
        if let Err(e2) = win_input::unhook() {
            hbb_common::log::warn!("unhook_input_before_lock: {}", e2);
        }
    }
}

#[cfg(windows)]
pub fn take_local_host_return() -> bool {
    win_input::take_local_host_return()
}

#[cfg(windows)]
pub fn clear_local_host_return() {
    win_input::clear_local_host_return();
}

#[cfg(target_os = "macos")]
pub fn take_local_host_return() -> bool {
    macos::take_local_host_return()
}

#[cfg(target_os = "macos")]
pub fn clear_local_host_return() {
    macos::clear_local_host_return();
}

#[cfg(target_os = "macos")]
pub fn start_local_presence() {
    macos::start_local_presence();
}

#[cfg(windows)]
pub fn start_local_presence() {
    // The privacy hook already latches local (non-enigo) input while blocking it.
    // Do not replace that hook with presence mode, or local input would no longer be blocked.
}

/// Best-effort full unhook (used on disconnect before LockWorkStation).
#[cfg(windows)]
pub fn win_input_unhook_quiet() {
    if let Err(e) = win_input::unhook() {
        hbb_common::log::warn!("win_input_unhook_quiet: {}", e);
    }
}

/// On session end under scenario privacy: restore displays (turn privacy off) but
/// leave the workstation locked. Callers must already be on the disconnect path.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub fn restore_privacy_keep_locked(conn_id: i32) {
    if !is_scenario_privacy_policy_enabled() {
        return;
    }
    #[cfg(target_os = "macos")]
    macos::turn_off_before_lock(conn_id);
    #[cfg(not(target_os = "macos"))]
    {
        if get_privacy_mode_conn_id() == Some(conn_id)
            || get_privacy_mode_conn_id() == Some(INVALID_PRIVACY_MODE_CONN_ID)
            || is_in_privacy_mode()
        {
            if let Some(Err(e)) = turn_off_privacy(conn_id, None) {
                hbb_common::log::warn!(
                    "scenario-privacy: turn_off with conn_id failed ({}); trying INVALID",
                    e
                );
                let _ = turn_off_privacy(INVALID_PRIVACY_MODE_CONN_ID, None);
            }
        }
    }
}

lazy_static::lazy_static! {
    pub static ref DEFAULT_PRIVACY_MODE_IMPL: String = {
        #[cfg(windows)]
        {
            // MO YOUNG fork: prefer Mode 2 (virtual display) when the host is
            // installed + service is running — physical blackout, not Mode 1 overlay.
            if is_installed() && crate::platform::windows::is_self_service_running() {
                PRIVACY_MODE_IMPL_WIN_VIRTUAL_DISPLAY
            } else if win_exclude_from_capture::is_supported() {
                PRIVACY_MODE_IMPL_WIN_EXCLUDE_FROM_CAPTURE
            } else if display_service::is_privacy_mode_mag_supported() {
                PRIVACY_MODE_IMPL_WIN_MAG
            } else {
                ""
            }.to_owned()
        }
        #[cfg(not(windows))]
        {
            #[cfg(target_os = "macos")]
            {
                macos::PRIVACY_MODE_IMPL.to_owned()
            }
            #[cfg(not(target_os = "macos"))]
            {
                "".to_owned()
            }
        }
    };

    static ref PRIVACY_MODE: Arc<Mutex<Option<Box<dyn PrivacyMode>>>> = {
        let mut cur_impl = get_option("privacy-mode-impl-key".to_owned());
        if !get_supported_privacy_mode_impl().iter().any(|(k, _)| k == &cur_impl) {
            cur_impl = DEFAULT_PRIVACY_MODE_IMPL.to_owned();
        }

        let privacy_mode = match PRIVACY_MODE_CREATOR.lock().unwrap().get(&(&cur_impl as &str)) {
            Some(creator) => Some(creator(&cur_impl)),
            None => None,
        };
        Arc::new(Mutex::new(privacy_mode))
    };
}

pub type PrivacyModeCreator = fn(impl_key: &str) -> Box<dyn PrivacyMode>;
lazy_static::lazy_static! {
    static ref PRIVACY_MODE_CREATOR: Arc<Mutex<HashMap<&'static str, PrivacyModeCreator>>> = {
        #[cfg(not(windows))]
        let mut map: HashMap<&'static str, PrivacyModeCreator> = HashMap::new();
        #[cfg(target_os = "macos")]
        {
            map.insert(macos::PRIVACY_MODE_IMPL, |impl_key: &str| {
                Box::new(macos::PrivacyModeImpl::new(impl_key))
            });
        }
        #[cfg(windows)]
        let mut map: HashMap<&'static str, PrivacyModeCreator> = HashMap::new();
        #[cfg(windows)]
        {
            if win_exclude_from_capture::is_supported() {
                map.insert(win_exclude_from_capture::PRIVACY_MODE_IMPL, |impl_key: &str| {
                    Box::new(win_exclude_from_capture::PrivacyModeImpl::new(impl_key))
                });
            } else {
                map.insert(win_mag::PRIVACY_MODE_IMPL, |impl_key: &str| {
                    Box::new(win_mag::PrivacyModeImpl::new(impl_key))
                });
            }

            map.insert(win_virtual_display::PRIVACY_MODE_IMPL, |impl_key: &str| {
                    Box::new(win_virtual_display::PrivacyModeImpl::new(impl_key))
                });
        }
        Arc::new(Mutex::new(map))
    };
}

#[inline]
pub fn init() -> Option<ResultType<()>> {
    Some(PRIVACY_MODE.lock().unwrap().as_ref()?.init())
}

#[inline]
pub fn clear() -> Option<()> {
    Some(PRIVACY_MODE.lock().unwrap().as_mut()?.clear())
}

#[inline]
pub fn switch(impl_key: &str) {
    let mut privacy_mode_lock = PRIVACY_MODE.lock().unwrap();
    if let Some(privacy_mode) = privacy_mode_lock.as_ref() {
        if privacy_mode.get_impl_key() == impl_key {
            return;
        }
    }

    if let Some(creator) = PRIVACY_MODE_CREATOR.lock().unwrap().get(impl_key) {
        *privacy_mode_lock = Some(creator(impl_key));
    }
}

fn get_supported_impl(impl_key: &str) -> String {
    let supported_impls = get_supported_privacy_mode_impl();
    if supported_impls.iter().any(|(k, _)| k == &impl_key) {
        return impl_key.to_owned();
    };
    // TODO: Is it a good idea to use fallback here? Because user do not know the fallback.
    // fallback
    let mut cur_impl = get_option("privacy-mode-impl-key".to_owned());
    if !get_supported_privacy_mode_impl()
        .iter()
        .any(|(k, _)| k == &cur_impl)
    {
        // fallback
        cur_impl = DEFAULT_PRIVACY_MODE_IMPL.to_owned();
    }
    cur_impl
}

#[cfg(windows)]
pub fn prepare_virtual_display(
    impl_key: &str,
    conn_id: i32,
) -> ResultType<Option<oneshot::Receiver<ResultType<Option<u32>>>>> {
    const LOG_INTERVAL: std::time::Duration = std::time::Duration::from_secs(1);
    if get_supported_impl(impl_key) != PRIVACY_MODE_IMPL_WIN_VIRTUAL_DISPLAY
        || !crate::virtual_display_manager::is_amyuni_idd()
        || !crate::virtual_display_manager::is_virtual_display_supported()
        || get_privacy_mode_conn_id()
            .is_some_and(|owner| owner != INVALID_PRIVACY_MODE_CONN_ID && owner != conn_id)
    {
        return Ok(None);
    }
    let (tx, rx) = oneshot::channel();
    std::thread::Builder::new()
        .name("privacy-prepare".to_owned())
        .spawn(move || {
            let result =
                crate::virtual_display_manager::amyuni_idd::prepare_privacy_monitor(|| {
                    tx.is_closed()
                });
            if let Err(Err(error)) = tx.send(result) {
                hbb_common::throttled_log!(
                    LOG_INTERVAL,
                    debug,
                    "Privacy mode preparation ended after cancellation: {}",
                    error
                );
            }
        })?;
    Ok(Some(rx))
}

pub async fn turn_on_privacy(
    impl_key: &str,
    conn_id: i32,
    #[cfg(windows)] prepared_display: Option<u32>,
) -> Option<ResultType<bool>> {
    #[cfg(windows)]
    if get_supported_impl(impl_key) == PRIVACY_MODE_IMPL_WIN_VIRTUAL_DISPLAY
        && crate::virtual_display_manager::is_amyuni_idd()
    {
        return turn_on_privacy_async(impl_key.to_string(), conn_id, prepared_display).await;
    }
    if is_async_privacy_mode() {
        turn_on_privacy_async(
            impl_key.to_string(),
            conn_id,
            #[cfg(windows)]
            prepared_display,
        )
        .await
    } else {
        turn_on_privacy_sync(
            impl_key,
            conn_id,
            #[cfg(windows)]
            prepared_display,
        )
    }
}

#[inline]
fn is_async_privacy_mode() -> bool {
    PRIVACY_MODE
        .lock()
        .unwrap()
        .as_ref()
        .map_or(false, |m| m.is_async_privacy_mode())
}

#[inline]
async fn turn_on_privacy_async(
    impl_key: String,
    conn_id: i32,
    #[cfg(windows)] prepared_display: Option<u32>,
) -> Option<ResultType<bool>> {
    let (tx, rx) = oneshot::channel();
    std::thread::spawn(move || {
        let res = turn_on_privacy_sync(
            &impl_key,
            conn_id,
            #[cfg(windows)]
            prepared_display,
        );
        let _ = tx.send(res);
    });
    // Wait at most 7.5 seconds for the result.
    // Because it may take a long time to turn on the privacy mode with amyuni idd.
    // Some laptops may take time to plug in a virtual display.
    match hbb_common::timeout(7500, rx).await {
        Ok(res) => match res {
            Ok(res) => res,
            Err(e) => Some(Err(anyhow!(e.to_string()))),
        },
        Err(e) => Some(Err(anyhow!(e.to_string()))),
    }
}

fn turn_on_privacy_sync(
    impl_key: &str,
    conn_id: i32,
    #[cfg(windows)] prepared_display: Option<u32>,
) -> Option<ResultType<bool>> {
    // Check if privacy mode is already on or occupied by another one
    let mut privacy_mode_lock = PRIVACY_MODE.lock().unwrap();

    // Check or switch privacy mode implementation
    let impl_key = get_supported_impl(impl_key);

    let mut cur_impl_key = "".to_string();
    if let Some(privacy_mode) = privacy_mode_lock.as_ref() {
        cur_impl_key = privacy_mode.get_impl_key().to_string();
        let check_on_conn_id = privacy_mode.check_on_conn_id(conn_id);
        match check_on_conn_id.as_ref() {
            Ok(true) => {
                if cur_impl_key == impl_key {
                    // Same peer, same implementation.
                    return Some(Ok(true));
                } else {
                    // Same peer, switch to new implementation.
                }
            }
            Err(_) => return Some(check_on_conn_id),
            _ => {}
        }
    }

    if cur_impl_key != impl_key {
        if let Some(creator) = PRIVACY_MODE_CREATOR
            .lock()
            .unwrap()
            .get(&(&impl_key as &str))
        {
            if let Some(privacy_mode) = privacy_mode_lock.as_mut() {
                privacy_mode.clear();
            }

            *privacy_mode_lock = Some(creator(&impl_key));
        } else {
            return Some(Err(anyhow!("Unsupported privacy mode: {}", impl_key)));
        }
    }

    let privacy_mode = privacy_mode_lock.as_mut()?;
    #[cfg(windows)]
    if let Some(index) = prepared_display {
        if let Err(error) = privacy_mode.add_prepared_virtual_display(index) {
            return Some(Err(error));
        }
    }

    // turn on privacy mode
    Some(privacy_mode.turn_on_privacy(conn_id))
}

#[cfg(not(target_os = "ios"))]
pub(crate) fn close_other_remote_connections_for_privacy(owner_id: i32) {
    use crate::server::{AuthConnType, AUTHED_CONNS};

    let privacy_mode_lock = PRIVACY_MODE.lock().unwrap();
    // Ownership can change while the caller validates the capturer.
    if privacy_mode_lock.as_ref().map(|mode| mode.pre_conn_id()) != Some(owner_id) {
        return;
    }
    for connection in AUTHED_CONNS.lock().unwrap().iter() {
        if connection.conn_type != AuthConnType::Remote || connection.conn_id == owner_id {
            continue;
        }
        if let Err(err) = connection.sender.send(crate::ipc::Data::Close) {
            hbb_common::log::debug!(
                "Failed to close connection {} for privacy mode: {}",
                connection.conn_id,
                err
            );
        }
    }
}

#[inline]
pub fn turn_off_privacy(conn_id: i32, state: Option<PrivacyModeState>) -> Option<ResultType<()>> {
    Some(
        PRIVACY_MODE
            .lock()
            .unwrap()
            .as_mut()?
            .turn_off_privacy(conn_id, state),
    )
}

#[inline]
pub fn check_on_conn_id(conn_id: i32) -> Option<ResultType<bool>> {
    Some(
        PRIVACY_MODE
            .lock()
            .unwrap()
            .as_ref()?
            .check_on_conn_id(conn_id),
    )
}

#[cfg(windows)]
#[tokio::main(flavor = "current_thread")]
async fn set_privacy_mode_state(
    conn_id: i32,
    state: PrivacyModeState,
    impl_key: String,
    ms_timeout: u64,
) -> ResultType<()> {
    let mut c = connect(ms_timeout, "_cm").await?;
    c.send(&Data::PrivacyModeState((conn_id, state, impl_key)))
        .await
}

pub fn get_supported_privacy_mode_impl() -> Vec<(&'static str, &'static str)> {
    #[cfg(target_os = "windows")]
    {
        let mut vec_impls = Vec::new();

        if win_exclude_from_capture::is_supported() {
            vec_impls.push((
                PRIVACY_MODE_IMPL_WIN_EXCLUDE_FROM_CAPTURE,
                "privacy_mode_impl_mag_tip",
            ));
        } else {
            if display_service::is_privacy_mode_mag_supported() {
                vec_impls.push((PRIVACY_MODE_IMPL_WIN_MAG, "privacy_mode_impl_mag_tip"));
            }
        }

        if is_installed() && crate::platform::windows::is_self_service_running() {
            vec_impls.push((
                PRIVACY_MODE_IMPL_WIN_VIRTUAL_DISPLAY,
                "privacy_mode_impl_virtual_display_tip",
            ));
        }

        vec_impls
    }
    #[cfg(target_os = "macos")]
    {
        // No translation is intended for privacy_mode_impl_macos_tip as it is a 
        // placeholder for macOS specific privacy mode implementation which currently
        // doesn't provide multiple modes like Windows does.
        vec![(macos::PRIVACY_MODE_IMPL, "privacy_mode_impl_macos_tip")]
    }
    #[cfg(not(any(target_os = "windows", target_os = "macos")))]
    {
        Vec::new()
    }
}

#[inline]
pub fn get_cur_impl_key() -> Option<String> {
    PRIVACY_MODE
        .lock()
        .unwrap()
        .as_ref()
        .map(|pm| pm.get_impl_key().to_owned())
}

#[inline]
pub fn is_current_privacy_mode_impl(impl_key: &str) -> bool {
    PRIVACY_MODE
        .lock()
        .unwrap()
        .as_ref()
        .map(|pm| pm.get_impl_key() == impl_key)
        .unwrap_or(false)
}

#[inline]
#[cfg(not(windows))]
pub fn check_privacy_mode_err(
    _privacy_mode_id: i32,
    _display_idx: usize,
    _timeout_millis: u64,
) -> String {
    "".to_owned()
}

#[inline]
#[cfg(windows)]
pub fn check_privacy_mode_err(
    privacy_mode_id: i32,
    display_idx: usize,
    timeout_millis: u64,
) -> String {
    // win magnifier implementation requires a test of creating a capturer.
    if is_current_privacy_mode_impl(PRIVACY_MODE_IMPL_WIN_MAG) {
        crate::video_service::test_create_capturer(privacy_mode_id, display_idx, timeout_millis)
    } else {
        "".to_owned()
    }
}

#[inline]
pub fn is_privacy_mode_supported() -> bool {
    !DEFAULT_PRIVACY_MODE_IMPL.is_empty()
}

#[inline]
pub fn get_privacy_mode_conn_id() -> Option<i32> {
    PRIVACY_MODE
        .lock()
        .unwrap()
        .as_ref()
        .map(|pm| pm.pre_conn_id())
}

#[inline]
pub fn is_in_privacy_mode() -> bool {
    PRIVACY_MODE
        .lock()
        .unwrap()
        .as_ref()
        .map(|pm| pm.pre_conn_id() != INVALID_PRIVACY_MODE_CONN_ID)
        .unwrap_or(false)
}

fn privacy_log_dir() -> std::path::PathBuf {
    let mut path = hbb_common::config::Config::log_path();
    let _ = std::fs::create_dir_all(&path);
    path
}

fn screenshot_mean(path: &std::path::Path) -> Option<f64> {
    let bmp = path.with_extension("bmp");
    let status = std::process::Command::new("sips")
        .args(["-s", "format", "bmp", path.to_str()?, "--out", bmp.to_str()?])
        .output()
        .ok()?;
    if !status.status.success() {
        return None;
    }
    let bytes = std::fs::read(&bmp).ok()?;
    if bytes.len() < 64 {
        return None;
    }
    let offset = u32::from_le_bytes(bytes.get(10..14)?.try_into().ok()?) as usize;
    let pixels = bytes.get(offset..)?;
    if pixels.is_empty() {
        return None;
    }
    let sum: u64 = pixels.iter().map(|b| *b as u64).sum();
    Some(sum as f64 / pixels.len() as f64)
}

fn capture_screen(name: &str) -> Option<(std::path::PathBuf, f64)> {
    let path = privacy_log_dir().join(name);
    let status = std::process::Command::new("screencapture")
        .args(["-x", path.to_str()?])
        .status()
        .ok()?;
    if !status.success() {
        return None;
    }
    let mean = screenshot_mean(&path)?;
    Some((path, mean))
}

/// Runs inside the real --server process. Triggered by privacy-self-test.request.
#[cfg(target_os = "macos")]
pub fn run_privacy_self_test() {
    let signals = current_host_signals();
    let state = scenario_decision::classify_host(signals);
    log_privacy_decision(
        state.as_str(),
        signals.idle_secs,
        signals.locked,
        "self-test-start",
    );
    let before = capture_screen("privacy-self-test-before.png");
    let impl_key = preferred_secure_privacy_impl();
    let on = turn_on_privacy_sync(
        &impl_key,
        900001,
        #[cfg(windows)]
        None,
    );
    std::thread::sleep(std::time::Duration::from_millis(900));
    let overlay = macos::privacy_overlay_count();
    let during = capture_screen("privacy-self-test-blackout.png");
    let in_privacy = is_in_privacy_mode();
    let off = turn_off_privacy(900001, None);
    std::thread::sleep(std::time::Duration::from_millis(500));
    let overlay_after = macos::privacy_overlay_count();
    let after = capture_screen("privacy-self-test-after.png");

    // Consent dialog visibility: show it, capture, then let it expire by killing osascript.
    request_privacy_consent(900002);
    std::thread::sleep(std::time::Duration::from_millis(1200));
    let dialog = capture_screen("privacy-self-test-consent.png");
    let _ = std::process::Command::new("pkill").args(["-f", "osascript"]).status();
    std::thread::sleep(std::time::Duration::from_millis(400));
    let _ = take_privacy_consent(900002);

    let lock_path = "/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession";
    let lock_ready = std::path::Path::new(lock_path).exists();
    let result = format!(
        "self-test state={} locked={} idle={} impl={} on={:?} in_privacy={} overlay={} overlay_after={} off={:?} before={:?} during={:?} after={:?} dialog={:?} lock_cmd_present={} lock_after_disconnect={} auto_privacy={} allow_controller={}\n",
        state.as_str(),
        signals.locked,
        signals.idle_secs,
        impl_key,
        on.as_ref().map(|r| r.as_ref().ok().copied()),
        in_privacy,
        overlay,
        overlay_after,
        off.as_ref().map(|r| r.is_ok()),
        before.as_ref().map(|(_, m)| *m),
        during.as_ref().map(|(_, m)| *m),
        after.as_ref().map(|(_, m)| *m),
        dialog.as_ref().map(|(_, m)| *m),
        lock_ready,
        lock_after_disconnect(),
        auto_privacy_when_away(),
        allow_controller_privacy(),
    );
    let _ = std::fs::write(privacy_log_dir().join("privacy-self-test.result"), &result);
    log_privacy_decision(
        state.as_str(),
        signals.idle_secs,
        signals.locked,
        "self-test-done",
    );
    hbb_common::log::info!("privacy-self-test: {}", result.trim());
}

#[cfg(target_os = "macos")]
pub fn start_privacy_self_test_watcher() {
    std::thread::spawn(|| loop {
        let req = privacy_log_dir().join("privacy-self-test.request");
        if req.exists() {
            let _ = std::fs::remove_file(&req);
            run_privacy_self_test();
        }
        std::thread::sleep(std::time::Duration::from_millis(400));
    });
}
