import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_hbb/moyoung/mz_home_view.dart';
import 'package:flutter_hbb/moyoung/mz_login_page.dart';
import 'package:flutter_hbb/moyoung/mz_native.dart';
import 'package:flutter_hbb/moyoung/mz_settings_view.dart';
import 'package:flutter_hbb/moyoung/mz_shell.dart';
import 'package:flutter_hbb/moyoung/mz_theme.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders the rebuilt screens to PNG with a real macOS font so the design can
/// be reviewed without launching the app.
///
/// Regenerate: `flutter test --update-goldens test/mz_golden_test.dart`
const _fontFamily = 'MzPreview';
const _fontPath = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';

Future<void> _loadOne(String family, List<String> candidates) async {
  for (final path in candidates) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    final data = ByteData.view(Uint8List.fromList(bytes).buffer);
    final loader = FontLoader(family)..addFont(Future.value(data));
    await loader.load();
    return;
  }
}

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  await _loadOne(_fontFamily, [
    '/System/Library/Fonts/Hiragino Sans GB.ttc',
    _fontPath,
  ]);
  await _loadOne('MaterialIcons', [
    if (root.isNotEmpty)
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/Users/kerr/dev/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
}

ThemeData _theme(Brightness b) {
  final base = b == Brightness.dark ? MzTheme.dark : MzTheme.light;
  return base.copyWith(textTheme: base.textTheme.apply(fontFamily: _fontFamily));
}

Widget _frame(Brightness b, Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(b),
      home: Scaffold(body: child),
    );

Widget _shellScaffold(Brightness b, MzTab tab, Widget content) => _frame(
      b,
      Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MzRail(
            tab: tab,
            account: 'kerr',
            onSelect: (_) {},
            onSignOut: () {},
          ),
          Expanded(
            child: ColoredBox(
              color: (b == Brightness.dark ? MzPalette.dark : MzPalette.light)
                  .canvas,
              child: content,
            ),
          ),
        ],
      ),
    );

Future<void> _shoot(
  WidgetTester tester,
  Widget app,
  Size size,
  String name, {
  double dpr = 2,
}) async {
  tester.view.devicePixelRatio = dpr;
  tester.view.physicalSize = Size(size.width * dpr, size.height * dpr);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(app);
  await tester.pump(const Duration(milliseconds: 400));
  // Assets (the brand logo) decode asynchronously; force them before shooting.
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      final image = element.widget as Image;
      await precacheImage(image.image, element);
    }
  });
  await tester.pump(const Duration(milliseconds: 120));
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name'));
}

void main() {
  setUpAll(() async {
    await _loadFonts();
    MzNative.debugSeedFallback(id: '186240117', password: 'k7m2q9');
  });

  testWidgets('login', (tester) async {
    await _shoot(
      tester,
      _frame(Brightness.light, MzLoginPage(onDone: () {})),
      const Size(1120, 720),
      '01_login.png',
    );
  });

  testWidgets('home wide', (tester) async {
    await _shoot(
      tester,
      _shellScaffold(
        Brightness.light,
        MzTab.home,
        MzHomeView(onOpenSettings: () {}),
      ),
      const Size(1120, 720),
      '02_home_wide.png',
    );
  });

  testWidgets('home default window', (tester) async {
    await _shoot(
      tester,
      _shellScaffold(
        Brightness.light,
        MzTab.home,
        MzHomeView(onOpenSettings: () {}),
      ),
      const Size(800, 600),
      '03_home_800x600.png',
    );
  });

  testWidgets('home dark', (tester) async {
    await _shoot(
      tester,
      _shellScaffold(
        Brightness.dark,
        MzTab.home,
        MzHomeView(onOpenSettings: () {}),
      ),
      const Size(1120, 720),
      '04_home_dark.png',
    );
  });

  testWidgets('settings', (tester) async {
    await _shoot(
      tester,
      _shellScaffold(
        Brightness.light,
        MzTab.settings,
        MzSettingsView(onSignedOut: () {}),
      ),
      const Size(1120, 720),
      '05_settings.png',
    );
  });
}
