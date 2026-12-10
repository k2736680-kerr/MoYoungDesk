//! Unit tests for MO YOUNG force-secure-privacy helpers.
//! These compile on all desktop targets; Windows-only branches are cfg-gated.

#[cfg(test)]
mod tests {
    use hbb_common::config::{option2bool, Config};

    #[test]
    fn force_secure_privacy_defaults_on_when_unset() {
        // Mirrors privacy_mode::is_force_secure_privacy_enabled default.
        let key = "force-secure-privacy";
        assert!(option2bool(key, ""));
        assert!(option2bool(key, "Y"));
        assert!(!option2bool(key, "N"));
    }

    #[test]
    fn force_secure_privacy_option_key_is_registered() {
        // Ensure the option name stays stable for Flutter + Rust.
        assert_eq!(
            base::config::keys::OPTION_FORCE_SECURE_PRIVACY,
            "force-secure-privacy"
        );
        // Reading an unset option must not panic.
        let _ = Config::get_option(base::config::keys::OPTION_FORCE_SECURE_PRIVACY);
    }
}
