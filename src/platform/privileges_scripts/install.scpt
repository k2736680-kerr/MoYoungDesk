on run {daemon_file, agent_file, user}

  -- MoYoungDesk templates: paths/labels use com.moyoung.desk (rewritten at
  -- runtime by correct_app_name to the live CFBundleIdentifier). Prefs use
  -- MoYoungDesk (rewritten to APP_NAME). Never write com.carriez.* for this fork.

  set prefs_dir to "/Users/" & user & "/Library/Preferences/com.moyoung.MoYoungDesk/"
  set prefs_toml to quoted form of (prefs_dir & "MoYoungDesk.toml")
  set prefs2_toml to quoted form of (prefs_dir & "MoYoungDesk2.toml")

  set sh1 to "echo " & quoted form of daemon_file & " > /Library/LaunchDaemons/com.moyoung.desk_service.plist && chown root:wheel /Library/LaunchDaemons/com.moyoung.desk_service.plist;"

  set sh2 to "echo " & quoted form of agent_file & " > /Library/LaunchAgents/com.moyoung.desk_server.plist && chown root:wheel /Library/LaunchAgents/com.moyoung.desk_server.plist;"

  set sh3 to "mkdir -p /var/root/Library/Preferences/com.moyoung.MoYoungDesk; cp -rf " & prefs_toml & " /var/root/Library/Preferences/com.moyoung.MoYoungDesk/ 2>/dev/null || true;"

  set sh4 to "cp -rf " & prefs2_toml & " /var/root/Library/Preferences/com.moyoung.MoYoungDesk/ 2>/dev/null || true;"

  set sh5 to "launchctl bootout system/com.moyoung.desk_service 2>/dev/null || launchctl unload -w /Library/LaunchDaemons/com.moyoung.desk_service.plist 2>/dev/null || true; launchctl bootstrap system /Library/LaunchDaemons/com.moyoung.desk_service.plist 2>/dev/null || launchctl load -w /Library/LaunchDaemons/com.moyoung.desk_service.plist;"

  -- Remove mistaken earlier installs that used com.carriez.MoYoungDesk_* filenames.
  set sh6 to "launchctl bootout system/com.carriez.MoYoungDesk_service 2>/dev/null || true; launchctl bootout system/com.moyoung.desk_service 2>/dev/null || true; /bin/rm -f /Library/LaunchDaemons/com.carriez.MoYoungDesk_service.plist /Library/LaunchAgents/com.carriez.MoYoungDesk_server.plist /Library/LaunchDaemons/com.carriez.MoYoungDesk_server.plist 2>/dev/null || true;"

  set sh to sh6 & sh1 & sh2 & sh3 & sh4 & sh5

  do shell script sh with prompt "MoYoungDesk wants to install daemon and agent" with administrator privileges
end run
