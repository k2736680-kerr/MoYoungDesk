import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../common.dart';
import '../models/platform_model.dart';
import 'mz_auth.dart';
import 'mz_native.dart';
import 'mz_theme.dart';
import 'mz_ui.dart';

/// Trimmed-down settings: only what a remote-control session actually needs.
class MzSettingsView extends StatefulWidget {
  final VoidCallback onSignedOut;
  const MzSettingsView({super.key, required this.onSignedOut});

  @override
  State<MzSettingsView> createState() => _MzSettingsViewState();
}

class _MzSettingsViewState extends State<MzSettingsView> {
  final _idServer = TextEditingController();
  final _relayServer = TextEditingController();
  final _key = TextEditingController();

  String _version = '';
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _idServer.text = _readOption('custom-rendezvous-server');
    _relayServer.text = _readOption('relay-server');
    _key.text = _readOption('key');
    _themeMode = _readThemeMode();
    _loadVersion();
  }

  ThemeMode _readThemeMode() {
    try {
      return MyTheme.getThemeModePreference();
    } catch (_) {
      return ThemeMode.system;
    }
  }

  String _readOption(String key) {
    try {
      return bind.mainGetOptionSync(key: key);
    } catch (_) {
      return '';
    }
  }

  Future<void> _loadVersion() async {
    try {
      final v = await bind.mainGetVersion();
      if (mounted) setState(() => _version = v);
    } catch (_) {}
  }

  @override
  void dispose() {
    _idServer.dispose();
    _relayServer.dispose();
    _key.dispose();
    super.dispose();
  }

  void _copy(String text, String label) {
    if (text.isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    showToast('$label已复制');
  }

  Future<void> _saveNetwork() async {
    try {
      await bind.mainSetOption(
          key: 'custom-rendezvous-server', value: _idServer.text.trim());
      await bind.mainSetOption(
          key: 'relay-server', value: _relayServer.text.trim());
      await bind.mainSetOption(key: 'key', value: _key.text.trim());
      if (mounted) showToast('网络配置已保存，重启客户端后生效');
    } catch (e) {
      if (mounted) showToast('保存失败：$e');
    }
  }

  Future<void> _setTheme(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    await MyTheme.changeDarkMode(mode);
  }

  Future<void> _changePassword() async {
    final saved = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      builder: (_) => const _PasswordDialog(),
    );
    if (saved == true && mounted) showToast('永久密码已更新');
  }

  Future<void> _signOut() async {
    await MzAuth.instance.signOut();
    if (mounted) widget.onSignedOut();
  }

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              MzSize.pagePadding, 18, MzSize.pagePadding, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('设置', style: MzType.h1(context)),
              const SizedBox(height: 3),
              Text('只保留远控必需的选项，其余功能已精简', style: MzType.small(context)),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                MzSize.pagePadding, 0, MzSize.pagePadding, MzSize.pagePadding),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  children: [
                    _securityCard(context),
                    const SizedBox(height: 14),
                    _networkCard(context),
                    const SizedBox(height: 14),
                    _appearanceCard(context),
                    const SizedBox(height: 14),
                    _accountCard(context),
                    const SizedBox(height: 20),
                    Text(
                      'MO YOUNG Desk${_version.isEmpty ? '' : ' v$_version'} · 内部定制构建',
                      style: TextStyle(fontSize: 11, color: p.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _securityCard(BuildContext context) {
    final p = MzPalette.of(context);
    final idCtrl = MzNative.id;
    return MzCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MzSectionTitle(
            title: '安全',
            subtitle: '本机被控制时的验证方式',
          ),
          const SizedBox(height: 16),
          _row(
            context,
            icon: Icons.badge_outlined,
            title: '本机设备 ID',
            valueListenableId: idCtrl,
            action: MzGhostButton(
              label: '复制',
              icon: Icons.copy_rounded,
              height: 34,
              onTap: () => _copy(idCtrl.text, '设备 ID'),
            ),
          ),
          Divider(color: p.hairline, height: 24),
          _row(
            context,
            icon: Icons.key_rounded,
            title: '永久密码',
            subtitle: '设置后对方可免确认连接',
            action: MzGhostButton(
              label: '修改',
              icon: Icons.edit_outlined,
              height: 34,
              onTap: _changePassword,
            ),
          ),
          Divider(color: p.hairline, height: 24),
          _row(
            context,
            icon: Icons.verified_user_outlined,
            title: '一次性密码',
            subtitle: '每次查看主页自动刷新，仅本次有效',
            action: MzGhostButton(
              label: '刷新',
              icon: Icons.autorenew_rounded,
              height: 34,
              onTap: MzNative.refreshPassword,
            ),
          ),
        ],
      ),
    );
  }

  Widget _networkCard(BuildContext context) {
    final p = MzPalette.of(context);
    return MzCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MzSectionTitle(
            title: '网络',
            subtitle: '使用自建服务器时填写，留空则走默认配置',
          ),
          const SizedBox(height: 16),
          _fieldLabel(context, 'ID / 中继服务器地址'),
          MzField(
            controller: _idServer,
            hint: '例如 desk.moyoung.com',
            icon: Icons.dns_outlined,
          ),
          const SizedBox(height: 12),
          _fieldLabel(context, 'Relay 服务器（可选）'),
          MzField(
            controller: _relayServer,
            hint: '例如 relay.moyoung.com',
            icon: Icons.router_outlined,
          ),
          const SizedBox(height: 12),
          _fieldLabel(context, '服务器 Key（可选）'),
          MzField(
            controller: _key,
            hint: '与服务端 hbbs 公钥一致',
            icon: Icons.vpn_key_outlined,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              MzPrimaryButton(
                label: '保存配置',
                icon: Icons.save_outlined,
                height: 42,
                onTap: _saveNetwork,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '修改服务器后需要重启客户端才会重新注册。',
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _appearanceCard(BuildContext context) {
    return MzCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MzSectionTitle(title: '外观', subtitle: '界面主题'),
          const SizedBox(height: 16),
          Row(
            children: [
              _themeChoice(context, ThemeMode.system, '跟随系统',
                  Icons.brightness_auto_rounded),
              const SizedBox(width: 10),
              _themeChoice(
                  context, ThemeMode.light, '浅色', Icons.light_mode_rounded),
              const SizedBox(width: 10),
              _themeChoice(
                  context, ThemeMode.dark, '深色', Icons.dark_mode_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _themeChoice(
      BuildContext context, ThemeMode mode, String label, IconData icon) {
    final p = MzPalette.of(context);
    final active = _themeMode == mode;
    return Expanded(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => _setTheme(mode),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 58,
            decoration: BoxDecoration(
              color: active ? p.primary.withValues(alpha: 0.08) : p.surfaceAlt,
              borderRadius: BorderRadius.circular(MzSize.rSm),
              border: Border.all(
                color: active ? p.primary : p.hairline,
                width: active ? 1.4 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: active ? p.primary : p.muted),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? p.primary : p.inkSub,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _accountCard(BuildContext context) {
    final p = MzPalette.of(context);
    final account = MzAuth.instance.account.value;
    return MzCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MzSectionTitle(title: '账号与关于', subtitle: '登录仅用于同步，远控不依赖账号'),
          const SizedBox(height: 16),
          Row(
            children: [
              MzAvatar(name: account.isEmpty ? '魔样用户' : account),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(account.isEmpty ? '本地模式' : account,
                        style: MzType.h2(context)),
                    const SizedBox(height: 2),
                    Text(
                      account.isEmpty
                          ? '未登录，所有会话仍在本机完成'
                          : '已登录魔样账号',
                      style: MzType.small(context),
                    ),
                  ],
                ),
              ),
              MzGhostButton(
                label: '退出登录',
                icon: Icons.logout_rounded,
                height: 36,
                danger: true,
                onTap: _signOut,
              ),
            ],
          ),
          Divider(color: p.hairline, height: 24),
          Row(
            children: [
              Text('系统', style: MzType.small(context)),
              const SizedBox(width: 8),
              Text(_platformName(),
                  style: MzType.small(context).copyWith(color: p.inkSub)),
              const Spacer(),
              Text('版本', style: MzType.small(context)),
              const SizedBox(width: 8),
              Text(_version.isEmpty ? '—' : _version,
                  style: MzType.small(context).copyWith(color: p.inkSub)),
            ],
          ),
        ],
      ),
    );
  }

  String _platformName() {
    try {
      if (Platform.isMacOS) return 'macOS';
      if (Platform.isWindows) return 'Windows';
      if (Platform.isLinux) return 'Linux';
      return Platform.operatingSystem;
    } catch (_) {
      return '—';
    }
  }

  Widget _fieldLabel(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6, left: 2),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: MzPalette.of(context).inkSub,
          ),
        ),
      );

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    TextEditingController? valueListenableId,
    Widget? action,
  }) {
    final p = MzPalette.of(context);
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: p.surfaceSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: p.inkSub),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: p.ink)),
              if (valueListenableId != null)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: valueListenableId,
                  builder: (_, v, __) => Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(v.text,
                        style: TextStyle(
                            fontSize: 12,
                            letterSpacing: 0.8,
                            color: p.muted)),
                  ),
                )
              else if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(subtitle, style: MzType.small(context)),
                ),
            ],
          ),
        ),
        if (action != null) action,
      ],
    );
  }
}

/// 永久密码设置弹窗。
///
/// 控制器归弹窗自己管理：`showDialog` 返回后还有退出动画，若由调用方立即
/// dispose 会让仍在重建的 TextField 用到已释放的 controller。
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _p0 = TextEditingController();
  final _p1 = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _p0.dispose();
    _p1.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final a = _p0.text.trim();
    final b = _p1.text.trim();
    if (a.length < 8) {
      setState(() => _error = '密码至少 8 位');
      return;
    }
    if (a != b) {
      setState(() => _error = '两次输入不一致');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    var ok = false;
    try {
      ok = await bind.mainSetPermanentPasswordWithResult(password: a);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = '保存失败，请换一个密码重试';
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return Center(
      child: Material(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        borderRadius: BorderRadius.circular(MzSize.rLg),
        elevation: 18,
        shadowColor: Colors.black.withValues(alpha: 0.28),
        child: Container(
          width: 400,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MzSize.rLg),
            border: Border.all(color: p.hairline),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: p.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.key_rounded, size: 18, color: p.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('设置永久密码', style: MzType.h2(context)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text('设置后，对方可用该密码直接连接本机，无需你逐次确认。',
                    style: MzType.small(context)),
                const SizedBox(height: 18),
                MzField(
                  key: const ValueKey('mz-pass-new'),
                  controller: _p0,
                  obscure: true,
                  autofocus: true,
                  hint: '新密码（至少 8 位）',
                  icon: Icons.key_rounded,
                ),
                const SizedBox(height: 10),
                MzField(
                  key: const ValueKey('mz-pass-confirm'),
                  controller: _p1,
                  obscure: true,
                  hint: '再次输入确认',
                  icon: Icons.key_rounded,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.error_outline_rounded,
                          size: 15, color: p.danger),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(_error!,
                            style: TextStyle(fontSize: 12, color: p.danger)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    MzGhostButton(
                      label: '取消',
                      height: 38,
                      onTap: () => Navigator.of(context).pop(false),
                    ),
                    const SizedBox(width: 10),
                    MzPrimaryButton(
                      label: '保存',
                      height: 38,
                      loading: _busy,
                      onTap: _save,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
