//! Deterministic host privacy decisions for MoYoungDesk scenario policy.
//! ACTIVE never auto-enters privacy and never locks. AWAY may auto-enter privacy.

/// Idle longer than this (~2 min) means the unlocked host is AWAY.
pub const ACTIVE_IDLE_SECS: u64 = 120;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HostState {
    Active,
    Away,
}

impl HostState {
    pub fn as_str(self) -> &'static str {
        match self {
            HostState::Active => "ACTIVE",
            HostState::Away => "AWAY",
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct HostSignals {
    pub locked: bool,
    pub login_window: bool,
    pub screensaver: bool,
    pub console_user_desktop: bool,
    pub idle_secs: u64,
    pub idle_threshold_secs: u64,
}

/// ACTIVE = unlocked, not on the login window or screensaver, console session
/// on the user desktop, and local input within the idle threshold.
pub fn classify_host(s: HostSignals) -> HostState {
    if s.locked
        || s.login_window
        || s.screensaver
        || !s.console_user_desktop
        || s.idle_secs > s.idle_threshold_secs
    {
        HostState::Away
    } else {
        HostState::Active
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PrivacyEvent {
    /// Incoming remote desktop session.
    Connect { password_auth: bool },
    ControllerPrivacyOn,
    ControllerPrivacyOff,
    HostLocalReturn,
    HostAllowPrivacy,
    HostReject,
    Disconnect,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PrivacyAction {
    /// Shared mirrored session, host prompt, never privacy, never lock.
    SharedPrompt,
    /// Blackout + input block. Caller locks only for this AWAY path.
    AutoPrivacy,
    /// Controller asked for privacy while the host is ACTIVE.
    AskConsent,
    /// Host explicitly allowed privacy. Do not lock an ACTIVE host.
    EnterPrivacy,
    /// Restore the host display. No lock side effects.
    RestoreDisplay,
    /// Leave privacy, keep the peer, notify.
    SharedKeepPeer,
    /// Host rejected the session.
    Reject,
    /// Restore display and lock again because the host was locked at connect.
    RestoreAndRelock,
    /// Restore display and leave the lock state unchanged.
    RestoreNoLock,
}

impl PrivacyAction {
    pub fn as_str(self) -> &'static str {
        match self {
            PrivacyAction::SharedPrompt => "shared-prompt",
            PrivacyAction::AutoPrivacy => "auto-privacy",
            PrivacyAction::AskConsent => "ask-consent",
            PrivacyAction::EnterPrivacy => "enter-privacy",
            PrivacyAction::RestoreDisplay => "restore-display",
            PrivacyAction::SharedKeepPeer => "shared-keep-peer",
            PrivacyAction::Reject => "reject",
            PrivacyAction::RestoreAndRelock => "restore-and-relock",
            PrivacyAction::RestoreNoLock => "restore-no-lock",
        }
    }
}

/// One decision for connect, controller toggles, host return, and disconnect.
///
/// `locked_at_connect` is the lock sample taken before password unlock.
/// Password connect on an already-unlocked host is Shared. The same connect
/// on a host that was locked (even if the password has since unlocked it) is
/// AutoPrivacy, so the desktop is blanked again and disconnect can re-lock.
pub fn decide_privacy(
    state: HostState,
    event: PrivacyEvent,
    locked_at_connect: bool,
) -> PrivacyAction {
    match event {
        PrivacyEvent::Connect { password_auth } => {
            if password_auth && (state == HostState::Away || locked_at_connect) {
                PrivacyAction::AutoPrivacy
            } else if state == HostState::Active {
                PrivacyAction::SharedPrompt
            } else {
                // A local accept means someone is at the host. Stay Shared.
                PrivacyAction::SharedPrompt
            }
        }
        PrivacyEvent::ControllerPrivacyOn => PrivacyAction::EnterPrivacy,
        PrivacyEvent::ControllerPrivacyOff => PrivacyAction::RestoreDisplay,
        PrivacyEvent::HostLocalReturn => PrivacyAction::SharedKeepPeer,
        PrivacyEvent::HostAllowPrivacy => PrivacyAction::EnterPrivacy,
        PrivacyEvent::HostReject => PrivacyAction::Reject,
        PrivacyEvent::Disconnect => {
            if locked_at_connect {
                PrivacyAction::RestoreAndRelock
            } else {
                PrivacyAction::RestoreNoLock
            }
        }
    }
}

/// True when entering privacy may lock the workstation.
/// ACTIVE never locks. AWAY auto privacy may lock so the host stays protected.
pub fn privacy_may_lock(state: HostState, action: PrivacyAction) -> bool {
    state == HostState::Away
        && matches!(
            action,
            PrivacyAction::AutoPrivacy | PrivacyAction::EnterPrivacy
        )
}

#[cfg(test)]
mod tests {
    use super::*;

    fn signals(
        locked: bool,
        login_window: bool,
        screensaver: bool,
        console_user_desktop: bool,
        idle_secs: u64,
    ) -> HostSignals {
        HostSignals {
            locked,
            login_window,
            screensaver,
            console_user_desktop,
            idle_secs,
            idle_threshold_secs: ACTIVE_IDLE_SECS,
        }
    }

    #[test]
    fn classify_active_and_away() {
        assert_eq!(
            classify_host(signals(false, false, false, true, 0)),
            HostState::Active
        );
        assert_eq!(
            classify_host(signals(false, false, false, true, 120)),
            HostState::Active
        );
        assert_eq!(
            classify_host(signals(false, false, false, true, 121)),
            HostState::Away
        );
        assert_eq!(
            classify_host(signals(true, false, false, true, 0)),
            HostState::Away
        );
        assert_eq!(
            classify_host(signals(false, true, false, true, 0)),
            HostState::Away
        );
        assert_eq!(
            classify_host(signals(false, false, true, true, 0)),
            HostState::Away
        );
        assert_eq!(
            classify_host(signals(false, false, false, false, 0)),
            HostState::Away
        );
    }

    #[test]
    fn decision_table() {
        let cases: &[(HostState, PrivacyEvent, bool, PrivacyAction)] = &[
            (
                HostState::Active,
                PrivacyEvent::Connect {
                    password_auth: true,
                },
                false,
                PrivacyAction::SharedPrompt,
            ),
            (
                HostState::Active,
                PrivacyEvent::Connect {
                    password_auth: false,
                },
                false,
                PrivacyAction::SharedPrompt,
            ),
            (
                HostState::Away,
                PrivacyEvent::Connect {
                    password_auth: true,
                },
                true,
                PrivacyAction::AutoPrivacy,
            ),
            // Password already unlocked the desktop, but the session started locked.
            (
                HostState::Active,
                PrivacyEvent::Connect {
                    password_auth: true,
                },
                true,
                PrivacyAction::AutoPrivacy,
            ),
            (
                HostState::Away,
                PrivacyEvent::Connect {
                    password_auth: false,
                },
                true,
                PrivacyAction::SharedPrompt,
            ),
            (
                HostState::Active,
                PrivacyEvent::ControllerPrivacyOn,
                false,
                PrivacyAction::EnterPrivacy,
            ),
            (
                HostState::Away,
                PrivacyEvent::ControllerPrivacyOn,
                true,
                PrivacyAction::EnterPrivacy,
            ),
            (
                HostState::Active,
                PrivacyEvent::ControllerPrivacyOff,
                false,
                PrivacyAction::RestoreDisplay,
            ),
            (
                HostState::Away,
                PrivacyEvent::ControllerPrivacyOff,
                true,
                PrivacyAction::RestoreDisplay,
            ),
            (
                HostState::Active,
                PrivacyEvent::HostLocalReturn,
                false,
                PrivacyAction::SharedKeepPeer,
            ),
            (
                HostState::Away,
                PrivacyEvent::HostLocalReturn,
                true,
                PrivacyAction::SharedKeepPeer,
            ),
            (
                HostState::Active,
                PrivacyEvent::HostAllowPrivacy,
                false,
                PrivacyAction::EnterPrivacy,
            ),
            (
                HostState::Active,
                PrivacyEvent::HostReject,
                false,
                PrivacyAction::Reject,
            ),
            (
                HostState::Away,
                PrivacyEvent::Disconnect,
                true,
                PrivacyAction::RestoreAndRelock,
            ),
            (
                HostState::Active,
                PrivacyEvent::Disconnect,
                false,
                PrivacyAction::RestoreNoLock,
            ),
            (
                HostState::Away,
                PrivacyEvent::Disconnect,
                false,
                PrivacyAction::RestoreNoLock,
            ),
        ];
        for (state, event, locked, expect) in cases {
            assert_eq!(
                decide_privacy(*state, *event, *locked),
                *expect,
                "state={:?} event={:?} locked={}",
                state,
                event,
                locked
            );
        }
    }

    /// Password connect that started locked must auto-privacy even after the
    /// password has already unlocked the desktop, and disconnect must re-lock.
    #[test]
    fn locked_then_unlocked_connect_blacks_out_and_relocks() {
        let action = decide_privacy(
            HostState::Active,
            PrivacyEvent::Connect {
                password_auth: true,
            },
            true,
        );
        assert_eq!(action, PrivacyAction::AutoPrivacy);
        assert_eq!(
            decide_privacy(HostState::Active, PrivacyEvent::Disconnect, true),
            PrivacyAction::RestoreAndRelock
        );
        // An attended password connect still stays shared and does not re-lock.
        assert_eq!(
            decide_privacy(
                HostState::Active,
                PrivacyEvent::Connect {
                    password_auth: true,
                },
                false,
            ),
            PrivacyAction::SharedPrompt
        );
        assert_eq!(
            decide_privacy(HostState::Active, PrivacyEvent::Disconnect, false),
            PrivacyAction::RestoreNoLock
        );
    }

    /// ask-consent is not "entered privacy". Only the desktop Allow does that.
    #[test]
    fn controller_privacy_on_enters_without_asking() {
        assert_eq!(
            decide_privacy(
                HostState::Active,
                PrivacyEvent::ControllerPrivacyOn,
                false
            ),
            PrivacyAction::EnterPrivacy
        );
        assert_eq!(
            decide_privacy(HostState::Active, PrivacyEvent::HostAllowPrivacy, false),
            PrivacyAction::EnterPrivacy
        );
        assert_eq!(
            decide_privacy(HostState::Active, PrivacyEvent::HostReject, false),
            PrivacyAction::Reject
        );
    }

    #[test]
    fn active_never_locks() {
        assert!(!privacy_may_lock(
            HostState::Active,
            PrivacyAction::SharedPrompt
        ));
        assert!(!privacy_may_lock(
            HostState::Active,
            PrivacyAction::EnterPrivacy
        ));
        assert!(!privacy_may_lock(
            HostState::Active,
            PrivacyAction::AutoPrivacy
        ));
        assert!(!privacy_may_lock(
            HostState::Active,
            PrivacyAction::RestoreDisplay
        ));
        assert!(privacy_may_lock(
            HostState::Away,
            PrivacyAction::AutoPrivacy
        ));
        assert!(!privacy_may_lock(
            HostState::Away,
            PrivacyAction::RestoreDisplay
        ));
    }
}
