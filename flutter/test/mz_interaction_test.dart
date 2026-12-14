import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_hbb/moyoung/mz_home_view.dart';
import 'package:flutter_hbb/moyoung/mz_login_page.dart';
import 'package:flutter_hbb/moyoung/mz_settings_view.dart';
import 'package:flutter_hbb/moyoung/mz_theme.dart';
import 'package:flutter_hbb/moyoung/mz_ui.dart';

/// Clicks every control on every screen and asserts nothing throws and the
/// visible state reacts. Runs without the Rust bridge, so bridge calls are the
/// no-op fallbacks from mz_native — the point here is the UI wiring itself.
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(1120, 1500),
}) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
  addTearDown(tester.view.reset);
  addTearDown(() async {
    // Kill pending timers (status polling) before the next test.
    await tester.pumpWidget(const SizedBox());
  });
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: MzTheme.light,
    darkTheme: MzTheme.dark,
    home: Scaffold(body: child),
  ));
  await tester.pump(const Duration(milliseconds: 60));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  expect(finder, findsWidgets, reason: '找不到可点击目标: $finder');
  await tester.tap(finder.first);
  await tester.pump(const Duration(milliseconds: 260));
}

void main() {
  testWidgets('登录页：每个按钮都能点，状态跟着变', (tester) async {
    var done = false;
    await _pump(tester, MzLoginPage(onDone: () => done = true));

    // 1. 输入账号密码
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), 'kerr@moyoung.com');
    await tester.enterText(fields.at(1), 'secret-pass');
    await tester.pump();

    // 2. 密码显隐
    await _tap(tester, find.byTooltip('显示密码'));
    expect(find.byTooltip('隐藏密码'), findsOneWidget);
    await _tap(tester, find.byTooltip('隐藏密码'));
    expect(find.byTooltip('显示密码'), findsOneWidget);

    // 3. 展开账号服务器 + 保存
    await _tap(tester, find.text('账号服务器'));
    expect(find.text('保存'), findsOneWidget);
    await tester.enterText(fields.at(2), 'desk.moyoung.com');
    await tester.pump();
    await _tap(tester, find.text('保存'));
    await _tap(tester, find.text('账号服务器')); // 收起
    expect(find.text('保存'), findsNothing);

    // 4. 真登录（无桥接 → 走错误分支并渲染错误条）
    await _tap(tester, find.text('登录并开始远控'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('登录失败'), findsOneWidget);

    // 5. 清空账号点登录 → 校验分支
    await tester.enterText(fields.at(0), '');
    await tester.pump();
    await _tap(tester, find.text('登录并开始远控'));
    expect(find.text('请输入账号'), findsOneWidget);

    // 6. 跳过登录
    await _tap(tester, find.text('跳过登录，直接进入'));
    expect(done, isTrue);
  });

  testWidgets('主页：复制 / 刷新 / 设置 / 连接校验都能点', (tester) async {
    var settings = false;
    await _pump(tester, MzHomeView(onOpenSettings: () => settings = true));

    expect(find.text('本机设备'), findsOneWidget);
    expect(find.text('连接远程设备'), findsOneWidget);
    expect(find.text('还没有连接记录'), findsOneWidget);

    await _tap(tester, find.byTooltip('复制 ID'));
    await _tap(tester, find.byTooltip('刷新密码'));
    await _tap(tester, find.byTooltip('复制密码'));
    await _tap(tester, find.byTooltip('刷新状态'));

    // 空 ID 点连接 → 不建会话，页面保持（toast 走全局 overlay，测试里无 root 故静默）
    await _tap(tester, find.text('连接'));
    expect(find.text('本机设备'), findsOneWidget);

    await _tap(tester, find.byTooltip('设置'));
    expect(settings, isTrue);
  });

  testWidgets('设置页：复制 / 改密码弹窗 / 刷新 / 保存网络 / 切主题 / 退出', (tester) async {
    var signedOut = false;
    await _pump(tester, MzSettingsView(onSignedOut: () => signedOut = true));

    expect(find.text('安全'), findsOneWidget);
    expect(find.text('网络'), findsOneWidget);

    await _tap(tester, find.text('复制'));
    await _tap(tester, find.text('刷新'));

    // 永久密码弹窗：打开后先试错误路径，再取消
    await _tap(tester, find.text('修改'));
    expect(find.text('设置永久密码'), findsOneWidget);
    final dialogFields = [
      find.byKey(const ValueKey('mz-pass-new')),
      find.byKey(const ValueKey('mz-pass-confirm')),
    ];
    expect(dialogFields[0], findsOneWidget);
    expect(dialogFields[1], findsOneWidget);
    await tester.enterText(dialogFields[0], '123');
    await tester.enterText(dialogFields[1], '456');
    await tester.pump();
    await _tap(tester, find.text('保存'));
    expect(find.text('密码至少 8 位'), findsOneWidget);
    await _tap(tester, find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('设置永久密码'), findsNothing);

    // 网络三个输入 + 保存
    final netFields = find.byType(TextField);
    expect(netFields, findsNWidgets(3));
    await tester.enterText(netFields.at(0), 'desk.moyoung.com');
    await tester.enterText(netFields.at(1), 'relay.moyoung.com');
    await tester.enterText(netFields.at(2), 'pubkey-xxx');
    await tester.pump();
    await _tap(tester, find.text('保存配置'));

    // 主题三选
    await _tap(tester, find.text('深色'));
    await _tap(tester, find.text('浅色'));
    await _tap(tester, find.text('跟随系统'));

    // 退出登录
    await _tap(tester, find.text('退出登录'));
    expect(signedOut, isTrue);
  });

  testWidgets('窄窗口 720x560 各页面不溢出', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(720, 560);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: MzTheme.light,
      home: Scaffold(body: MzHomeView(onOpenSettings: () {})),
    ));
    await tester.pump();
    expect(find.text('本机设备'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
