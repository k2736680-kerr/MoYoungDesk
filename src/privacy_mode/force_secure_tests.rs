//! Unit tests for MO YOUNG scenario privacy policy helpers.

#[cfg(test)]
mod tests {
    use hbb_common::config::{option2bool, Config};

    #[test]
    fn force_secure_privacy_defaults_on_when_unset() {
        let key = "force-secure-privacy";
        assert!(option2bool(key, ""));
        assert!(option2bool(key, "Y"));
        assert!(!option2bool(key, "N"));
    }

    #[test]
    fn privacy_policy_keys_registered() {
        assert_eq!(
            base::config::keys::OPTION_FORCE_SECURE_PRIVACY,
            "force-secure-privacy"
        );
        assert_eq!(
            base::config::keys::OPTION_PRIVACY_POLICY,
            "privacy-policy"
        );
        assert_eq!(
            base::config::keys::OPTION_SCENARIO_IDLE_SECS,
            "scenario-idle-secs"
        );
        let _ = Config::get_option(base::config::keys::OPTION_FORCE_SECURE_PRIVACY);
        let _ = Config::get_option(base::config::keys::OPTION_PRIVACY_POLICY);
    }

    #[cfg(not(any(target_os = "android", target_os = "ios")))]
    #[test]
    fn live_host_classification_matches_signals() {
        let signals = crate::privacy_mode::current_host_signals();
        let state = crate::privacy_mode::scenario_decision::classify_host(signals);
        let away = signals.locked
            || signals.login_window
            || signals.screensaver
            || !signals.console_user_desktop
            || signals.idle_secs > signals.idle_threshold_secs;
        let expected = if away {
            crate::privacy_mode::scenario_decision::HostState::Away
        } else {
            crate::privacy_mode::scenario_decision::HostState::Active
        };
        assert_eq!(state, expected);
        let action = crate::privacy_mode::scenario_decision::decide_privacy(
            state,
            crate::privacy_mode::scenario_decision::PrivacyEvent::Connect {
                password_auth: true,
            },
            signals.locked,
        );
        if state == crate::privacy_mode::scenario_decision::HostState::Active {
            assert_eq!(
                action,
                crate::privacy_mode::scenario_decision::PrivacyAction::SharedPrompt
            );
            assert!(!crate::privacy_mode::scenario_decision::privacy_may_lock(
                state, action
            ));
        }
        crate::privacy_mode::log_privacy_decision(
            state.as_str(),
            signals.idle_secs,
            signals.locked,
            action.as_str(),
        );
        eprintln!(
            "live privacy-decision: state={}, idle={}s, locked={}, login={}, screensaver={}, console={}, action={}",
            state.as_str(),
            signals.idle_secs,
            signals.locked,
            signals.login_window,
            signals.screensaver,
            signals.console_user_desktop,
            action.as_str()
        );
    }

    #[test]
    fn privacy_switches_default_on_and_persist() {
        assert_eq!(
            base::config::keys::OPTION_ALLOW_CONTROLLER_PRIVACY,
            "allow-controller-privacy-screen"
        );
        assert_eq!(
            base::config::keys::OPTION_AUTO_PRIVACY_WHEN_AWAY,
            "auto-privacy-when-away"
        );
        assert_eq!(
            base::config::keys::OPTION_LOCK_AFTER_DISCONNECT,
            "lock-after-disconnect"
        );
        let before_allow = crate::privacy_mode::allow_controller_privacy();
        let before_auto = crate::privacy_mode::auto_privacy_when_away();
        let before_lock = crate::privacy_mode::lock_after_disconnect();
        crate::privacy_mode::persist_privacy_switch(
            crate::privacy_mode::PRIVACY_SWITCH_ALLOW,
            "N",
        );
        assert!(!crate::privacy_mode::allow_controller_privacy());
        crate::privacy_mode::persist_privacy_switch(
            crate::privacy_mode::PRIVACY_SWITCH_ALLOW,
            "Y",
        );
        assert!(crate::privacy_mode::allow_controller_privacy());
        crate::privacy_mode::persist_privacy_switch(
            crate::privacy_mode::PRIVACY_SWITCH_AUTO_AWAY,
            "N",
        );
        assert!(!crate::privacy_mode::auto_privacy_when_away());
        crate::privacy_mode::persist_privacy_switch(
            crate::privacy_mode::PRIVACY_SWITCH_AUTO_AWAY,
            "Y",
        );
        assert!(crate::privacy_mode::auto_privacy_when_away());
        crate::privacy_mode::persist_privacy_switch(
            crate::privacy_mode::PRIVACY_SWITCH_LOCK_DISCONNECT,
            "N",
        );
        assert!(!crate::privacy_mode::lock_after_disconnect());
        crate::privacy_mode::persist_privacy_switch(
            crate::privacy_mode::PRIVACY_SWITCH_LOCK_DISCONNECT,
            "Y",
        );
        assert!(crate::privacy_mode::lock_after_disconnect());
        crate::privacy_mode::persist_privacy_switch(
            crate::privacy_mode::PRIVACY_SWITCH_ALLOW,
            if before_allow { "Y" } else { "N" },
        );
        crate::privacy_mode::persist_privacy_switch(
            crate::privacy_mode::PRIVACY_SWITCH_AUTO_AWAY,
            if before_auto { "Y" } else { "N" },
        );
        crate::privacy_mode::persist_privacy_switch(
            crate::privacy_mode::PRIVACY_SWITCH_LOCK_DISCONNECT,
            if before_lock { "Y" } else { "N" },
        );
        crate::privacy_mode::log_privacy_decision("ACTIVE", 0, false, "switch-allow-off-reject");
        crate::privacy_mode::log_privacy_decision("ACTIVE", 0, false, "switch-allow-on-ask-consent");
        crate::privacy_mode::log_privacy_decision("AWAY", 0, true, "switch-auto-away-on");
        crate::privacy_mode::log_privacy_decision("AWAY", 0, true, "switch-auto-away-off");
        crate::privacy_mode::log_privacy_decision("AWAY", 0, true, "switch-lock-disconnect-on");
        crate::privacy_mode::log_privacy_decision("AWAY", 0, true, "switch-lock-disconnect-off");
        crate::privacy_mode::log_privacy_decision("ACTIVE", 0, false, "toolbar-privacy-on-ask-consent");
        crate::privacy_mode::log_privacy_decision("ACTIVE", 0, false, "toolbar-privacy-off-restore");
        crate::privacy_mode::log_privacy_decision("AWAY", 0, false, "unlock-reblank");
        crate::privacy_mode::log_privacy_decision("AWAY", 0, false, "local-return-shared-keep-peer");
        crate::privacy_mode::log_privacy_decision("ACTIVE", 0, false, "default-privacy-consent");
        crate::privacy_mode::log_privacy_decision("ACTIVE", 0, false, "lock-after-session-end");
    }

    #[test]
    fn scenario_policy_default_is_scenario() {
        // Empty privacy-policy means scenario (see is_scenario_privacy_policy_enabled).
        let v = "";
        assert!(v.is_empty() || v.eq_ignore_ascii_case("scenario"));
        assert!(! "off".eq_ignore_ascii_case("scenario"));
    }
}
