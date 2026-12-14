import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:flutter_hbb/moyoung/mz_home_view.dart';
import 'package:flutter_hbb/moyoung/mz_mobile_shell.dart';
import 'package:flutter_hbb/moyoung/mz_settings_view.dart';
import 'package:flutter_hbb/moyoung/mz_theme.dart';

/// Phone-size layout checks for the Android shell. Any RenderFlex overflow
/// surfaces as a test failure, which is exactly what a screenshot would show
/// as clipped text on a real handset.
Future<void> _pumpAt(
  WidgetTester tester,
  Widget child,
  Size size, {
  Brightness brightness = Brightness.light,
  bool needsGetX = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final theme = brightness == Brightness.dark ? MzTheme.dark : MzTheme.light;
  await tester.pumpWidget(
    needsGetX
        ? GetMaterialApp(theme: theme, home: child)
        : MaterialApp(theme: theme, home: Scaffold(body: child)),
  );
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  final sizes = <String, Size>{
    'small 360x640': const Size(360, 640),
    'common 390x844': const Size(390, 844),
    'large 412x915': const Size(412, 915),
  };

  for (final entry in sizes.entries) {
    testWidgets('mobile home — ${entry.key}', (tester) async {
      await _pumpAt(tester, MzHomeView(onOpenSettings: () {}), entry.value);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mobile settings — ${entry.key}', (tester) async {
      await _pumpAt(tester, MzSettingsView(onSignedOut: () {}), entry.value);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mobile settings dark — ${entry.key}', (tester) async {
      await _pumpAt(
        tester,
        MzSettingsView(onSignedOut: () {}),
        entry.value,
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('mobile shell boots without exception', (tester) async {
    await _pumpAt(
      tester,
      const MzMobileShell(),
      const Size(390, 844),
      needsGetX: true,
    );
    expect(tester.takeException(), isNull);
  });
}
