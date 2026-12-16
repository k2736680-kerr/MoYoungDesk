import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'mz_auth.dart';
import 'mz_home_view.dart';
import 'mz_login_page.dart';
import 'mz_native.dart';
import 'mz_settings_view.dart';
import 'mz_theme.dart';
import 'mz_ui.dart';

/// Mobile (Android) shell: same brand system as desktop, bottom navigation
/// instead of the left rail.
class MzMobileShell extends StatefulWidget {
  const MzMobileShell({super.key});

  @override
  State<MzMobileShell> createState() => _MzMobileShellState();
}

class _MzMobileShellState extends State<MzMobileShell> {
  int _tab = 0;

  MzAuth get _auth => MzAuth.instance;

  @override
  void initState() {
    super.initState();
    MzNative.applyBundledServerConfig().whenComplete(_auth.load);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final overlay = dark
        ? SystemUiOverlayStyle.light.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: MzPalette.dark.canvas,
          )
        : SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: MzPalette.light.canvas,
          );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Obx(() {
        if (!_auth.ready.value) return _Splash();
        if (!_auth.signedIn.value) {
          return Scaffold(
            body: MzLoginPage(onDone: () => setState(() {})),
          );
        }
        final p = MzPalette.of(context);
        return Scaffold(
          backgroundColor: p.canvas,
          body: SafeArea(
            bottom: false,
            child: IndexedStack(
              index: _tab,
              children: [
                MzHomeView(onOpenSettings: () => setState(() => _tab = 1)),
                MzSettingsView(
                    onSignedOut: () => setState(() => _tab = 0)),
              ],
            ),
          ),
          bottomNavigationBar: _bar(context, p),
        );
      }),
    );
  }

  Widget _bar(BuildContext context, MzPalette p) {
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.stroke)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              _item(context, 0, Icons.cast_connected_rounded, '远控'),
              _item(context, 1, Icons.tune_rounded, '设置'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int index, IconData icon, String label) {
    final p = MzPalette.of(context);
    final active = _tab == index;
    final color = active ? p.accent : p.muted;
    return Expanded(
      child: InkResponse(
        onTap: () => setState(() => _tab = index),
        radius: 44,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                height: 1.1,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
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
    return Scaffold(
      backgroundColor: p.canvas,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MzMark(size: 46, tile: true),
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
      ),
    );
  }
}
