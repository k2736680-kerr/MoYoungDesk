import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../models/platform_model.dart';
import 'mz_auth.dart';
import 'mz_native.dart';
import 'mz_devices_view.dart';
import 'mz_home_view.dart';
import 'mz_login_page.dart';
import 'mz_settings_view.dart';
import 'mz_theme.dart';
import 'mz_ui.dart';

enum MzTab { home, devices, settings }

/// Lets other windows (remote session toolbar, settings shortcuts) ask the
/// main window to show a specific section.
final ValueNotifier<MzTab> mzTabRequest = ValueNotifier<MzTab>(MzTab.home);

/// Root of the redesigned main window: rail navigation + one focused section.
class MzAppShell extends StatefulWidget {
  const MzAppShell({super.key});

  @override
  State<MzAppShell> createState() => _MzAppShellState();
}

class _MzAppShellState extends State<MzAppShell> {
  MzTab _tab = MzTab.home;
  Timer? _onlineTimer;

  MzAuth get _auth => MzAuth.instance;

  @override
  void initState() {
    super.initState();
    MzNative.applyBundledServerConfig().whenComplete(_auth.load);
    mzTabRequest.addListener(_onTabRequest);
    _onlineTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      MzNative.refreshOnline(
          MzNative.cloudPeers.map((peer) => peer.id).toList());
    });
  }

  void _onTabRequest() {
    if (!mounted) return;
    setState(() => _tab = mzTabRequest.value);
  }

  @override
  void dispose() {
    _onlineTimer?.cancel();
    mzTabRequest.removeListener(_onTabRequest);
    super.dispose();
  }

  void _go(MzTab tab) {
    mzTabRequest.value = tab;
    if (_tab != tab) setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (!_auth.ready.value) return _Splash();
      if (!_auth.signedIn.value) {
        return MzLoginPage(onDone: () => setState(() {}));
      }
      return _shell(context);
    });
  }

  Widget _shell(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MzRail(
          tab: _tab,
          showDevices: !bind.isIncomingOnly(),
          account: _auth.account.value,
          onSelect: _go,
          onSignOut: () => _auth.signOut().then((_) {
            if (mounted) setState(() => _tab = MzTab.home);
          }),
        ),
        Expanded(
          child: ColoredBox(
            color: MzPalette.of(context).canvas,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_auth.needsCloudLogin) _CloudLoginBanner(
                  onLogin: () => _auth.reopenLogin().then((_) {
                    if (mounted) setState(() => _tab = MzTab.home);
                  }),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: _tab == MzTab.home
                        ? MzHomeView(
                            key: const ValueKey('mz-home'),
                            onOpenSettings: () => _go(MzTab.settings),
                            onRequireCloudLogin: () => _auth.reopenLogin().then((_) {
                              if (mounted) setState(() => _tab = MzTab.home);
                            }),
                          )
                        : _tab == MzTab.devices
                            ? MzDevicesView(account: _auth.account.value)
                            : MzSettingsView(
                                key: const ValueKey('mz-settings'),
                                onSignedOut: () =>
                                    setState(() => _tab = MzTab.home),
                              ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Left rail: brand mark, section switcher, account + sign out.
class MzRail extends StatelessWidget {
  final MzTab tab;
  final bool showDevices;
  final String account;
  final ValueChanged<MzTab> onSelect;
  final VoidCallback onSignOut;

  const MzRail({
    super.key,
    required this.tab,
    this.showDevices = true,
    required this.account,
    required this.onSelect,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return Container(
      width: MzSize.railWidth,
      decoration: BoxDecoration(gradient: p.railGradient),
      child: Column(
        children: [
          const SizedBox(height: 18),
          const MzMark(size: 30, onDark: true),
          const SizedBox(height: 26),
          MzRailItem(
            icon: Icons.cast_connected_rounded,
            label: '远控',
            selected: tab == MzTab.home,
            onTap: () => onSelect(MzTab.home),
          ),
          if (showDevices) ...[
            const SizedBox(height: 16),
            MzRailItem(
              icon: Icons.devices_rounded,
              label: '设备',
              selected: tab == MzTab.devices,
              onTap: () => onSelect(MzTab.devices),
            ),
          ],
          const SizedBox(height: 16),
          MzRailItem(
            icon: Icons.tune_rounded,
            label: '设置',
            selected: tab == MzTab.settings,
            onTap: () => onSelect(MzTab.settings),
          ),
          const Spacer(),
          Tooltip(
            message: account.isEmpty ? '本地模式' : account,
            child: MzAvatar(name: account.isEmpty ? '魔样用户' : account, size: 32),
          ),
          const SizedBox(height: 14),
          _RailIcon(
            icon: Icons.logout_rounded,
            tooltip: '退出登录',
            onTap: onSignOut,
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _RailIcon extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _RailIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  State<_RailIcon> createState() => _RailIconState();
}

class _RailIconState extends State<_RailIcon> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _hover
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              widget.icon,
              size: 16,
              color: Colors.white.withValues(alpha: _hover ? 0.95 : 0.55),
            ),
          ),
        ),
      ),
    );
  }
}

class _CloudLoginBanner extends StatelessWidget {
  final VoidCallback onLogin;
  const _CloudLoginBanner({required this.onLogin});

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return Material(
      color: p.warn.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, size: 18, color: p.warn),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '当前未登录账号，无法同步手机里的设备列表。请使用与手机相同的魔样账号登录后再连接。',
                style: MzType.small(context).copyWith(color: p.ink),
              ),
            ),
            TextButton(onPressed: onLogin, child: const Text('去登录')),
          ],
        ),
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return Container(
      color: p.canvas,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MzMark(size: 44, tile: true),
          const SizedBox(height: 18),
          MzWordmark(onDark: Theme.of(context).brightness == Brightness.dark),
          const SizedBox(height: 14),
          SizedBox(
            width: 110,
            child: LinearProgressIndicator(
              minHeight: 2.5,
              borderRadius: BorderRadius.circular(4),
              backgroundColor: p.surfaceSoft,
            ),
          ),
        ],
      ),
    );
  }
}
