import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/moyoung/mz_home_view.dart';
import 'package:flutter_hbb/moyoung/mz_login_page.dart';
import 'package:flutter_hbb/moyoung/mz_settings_view.dart';
import 'package:flutter_hbb/moyoung/mz_theme.dart';

/// Layout smoke tests for the rebuilt UI.
///
/// They exist to catch the two failures that a screenshot usually reveals too
/// late: build exceptions and RenderFlex overflow at the sizes the main window
/// actually uses (800x600 default, plus a larger and a narrow case).
Future<void> _pumpAt(
  WidgetTester tester,
  Widget child,
  Size size, {
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.dark ? MzTheme.dark : MzTheme.light,
      home: Scaffold(body: child),
    ),
  );
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  final sizes = <String, Size>{
    'default 800x600': const Size(800, 600),
    'wide 1280x820': const Size(1280, 820),
    'narrow 720x560': const Size(720, 560),
  };

  for (final entry in sizes.entries) {
    testWidgets('login page — ${entry.key}', (tester) async {
      await _pumpAt(
        tester,
        MzLoginPage(onDone: () {}),
        entry.value,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('home view — ${entry.key}', (tester) async {
      await _pumpAt(
        tester,
        MzHomeView(onOpenSettings: () {}),
        entry.value,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('settings view — ${entry.key}', (tester) async {
      await _pumpAt(
        tester,
        MzSettingsView(onSignedOut: () {}),
        entry.value,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('home view — dark theme', (tester) async {
    await _pumpAt(
      tester,
      MzHomeView(onOpenSettings: () {}),
      const Size(1000, 700),
      brightness: Brightness.dark,
    );
    expect(tester.takeException(), isNull);
  });
}
