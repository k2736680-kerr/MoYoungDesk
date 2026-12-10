set sh1 to "launchctl bootout system/com.moyoung.desk_service 2>/dev/null || launchctl unload -w /Library/LaunchDaemons/com.moyoung.desk_service.plist 2>/dev/null || true;"
set sh2 to "/bin/rm -f /Library/LaunchDaemons/com.moyoung.desk_service.plist /Library/LaunchDaemons/com.carriez.MoYoungDesk_service.plist;"
set sh3 to "/bin/rm -f /Library/LaunchAgents/com.moyoung.desk_server.plist /Library/LaunchAgents/com.carriez.MoYoungDesk_server.plist;"
set sh4 to "launchctl bootout gui/$(id -u)/com.moyoung.desk_server 2>/dev/null || launchctl remove com.moyoung.desk_server 2>/dev/null || true;"
set sh to sh1 & sh2 & sh3 & sh4
do shell script sh with prompt "MoYoungDesk wants to unload daemon" with administrator privileges
