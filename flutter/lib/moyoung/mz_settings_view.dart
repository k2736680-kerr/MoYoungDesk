import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../common.dart' hide Dialog;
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
  static const _labels = {
    'custom-rendezvous-server': 'ID 服务器',
    'relay-server': '中继服务器',
    'key': '服务器公钥',
  };
  final _fields = {
    for (final key in _labels.keys) key: TextEditingController()
  };
  Map<String, String>? _saved;
  Set<String> _locked = {};
  bool _saving = false;
  bool _showKey = false;
  String? _networkError;

  Map<String, String> get _changes => {
        for (final entry in _fields.entries)
          if (_saved != null &&
              !_locked.contains(entry.key) &&
              entry.value.text.trim() != _saved![entry.key]!.trim())
            entry.key: entry.value.text.trim(),
      };

  String _version = '';
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _loadNetwork();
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

  void _loadNetwork() {
    try {
      final values = {
        for (final key in _fields.keys) key: bind.mainGetOptionSync(key: key)
      };
      _locked = {
        for (final key in _fields.keys)
          if (bind.mainIsOptionFixed(key: key)) key
      };
      _saved = values;
      values.forEach((key, value) => _fields[key]!.text = value);
      _networkError = null;
      _showKey = false;
    } catch (_) {
      _saved = null;
      _networkError = '无法读取服务器配置，请重试。';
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
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _copy(String text, String label) {
    if (text.isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    showToast('$label已复制');
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text(title),
                content: Text(message),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('取消')),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(action)),
                ],
              )) ??
      false;

  Future<void> _saveNetwork() async {
    final changes = _changes;
    if (_saving || changes.isEmpty) return;
    setState(() {
      _saving = true;
      _networkError = null;
    });
    try {
      final cleared = changes.keys.where((key) => changes[key]!.isEmpty);
      if (cleared.isNotEmpty &&
          !await _confirm(
              '清空服务器配置？',
              '将清空${cleared.map((key) => _labels[key]).join('、')}，可能影响远程连接。',
              '确认清空')) return;
      for (final entry in changes.entries) {
        if (!mounted) return;
        if (entry.key == 'key' || entry.value.isEmpty) continue;
        final error = await bind.mainTestIfValidServer(
            server: entry.value, testWithProxy: true);
        if (error.isNotEmpty) {
          _networkError = '${_labels[entry.key]}地址验证失败，请检查主机名、端口和网络。';
          return;
        }
      }
      if (!mounted) return;
      for (final key in _fields.keys) {
        if (bind.mainGetOptionSync(key: key) != _saved![key] ||
            (changes.containsKey(key) && bind.mainIsOptionFixed(key: key))) {
          _networkError = '配置已在其他位置更改，请重新读取后再编辑。';
          return;
        }
      }
      for (final entry in changes.entries) {
        await bind.mainSetOption(key: entry.key, value: entry.value);
        _saved![entry.key] = entry.value;
      }
      if (mounted) showToast('网络配置已保存，重启客户端后生效');
    } catch (_) {
      _networkError = '未能完成保存，部分配置可能已更新，请重新读取并核对。';
    } finally {
      if (mounted) setState(() => _saving = false);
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
    if (_saving) return;
    final auth = MzAuth.instance;
    if (auth.signedIn.value || auth.cloudSignedIn || _changes.isNotEmpty) {
      final confirmed = await _confirm(
          '退出登录？', _changes.isEmpty ? '退出后将返回登录页。' : '未保存的网络更改将丢失。', '退出登录');
      if (!confirmed || !mounted) return;
    }
    await MzAuth.instance.signOut();
    if (mounted) widget.onSignedOut();
  }

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 560;
        final horizontal = compact ? 14.0 : MzSize.pagePadding;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                  horizontal, compact ? 14 : 18, horizontal, compact ? 10 : 14),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, color: p.primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Text('设置中心', style: MzType.h1(context))),
                  if (!compact)
                    Text(
                        'MO YOUNG Desk  ·  ${_platformName()}  ${_version.isEmpty ? '' : 'v$_version'}',
                        style: MzType.small(context)),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: constraints.maxWidth >= 820
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                  child: Column(children: [
                                _securityCard(context),
                                const SizedBox(height: 14),
                                _appearanceCard(context),
                              ])),
                              const SizedBox(width: 16),
                              Expanded(
                                  child: Column(children: [
                                _networkCard(context),
                                const SizedBox(height: 14),
                                _accountCard(context),
                              ])),
                            ],
                          )
                        : Column(children: [
                            _securityCard(context),
                            const SizedBox(height: 14),
                            _networkCard(context),
                            const SizedBox(height: 14),
                            _appearanceCard(context),
                            const SizedBox(height: 14),
                            _accountCard(context),
                          ]),
                  ),
                ),
              ),
            ),
          ],
        );
      },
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
            subtitle: '刷新后，请将新密码告知可信的连接方。',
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

  /// 用包里自带的 server-config.secret 覆盖当前网络配置（手输错了的兜底）。
  Future<void> _restoreBundled() async {
    try {
      final raw = (await rootBundle.loadString('assets/server-config.secret'))
          .trim();
      if (raw.isEmpty) {
        showToast('这个安装包里没有内置配置');
        return;
      }
      final sc = ServerConfig.decode(raw);
      if (sc.idServer.isEmpty) {
        showToast('内置配置无效');
        return;
      }
      final ok = await setServerConfig(null, null, sc);
      if (!mounted) return;
      if (ok) {
        setState(_loadNetwork);
        showToast('已恢复内置服务器配置，重启客户端后生效');
      } else {
        showToast('恢复失败');
      }
    } catch (_) {
      showToast('内置配置读取失败');
    }
  }

  Future<void> _importFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (text.isEmpty) {
        showToast('剪贴板是空的');
        return;
      }
      final sc = ServerConfig.decode(text);
      if (sc.idServer.isEmpty) {
        showToast('这不是有效的服务器配置');
        return;
      }
      final ok = await setServerConfig(null, null, sc);
      if (!mounted) return;
      if (ok) {
        setState(_loadNetwork);
        showToast('服务器配置已导入，重启客户端后生效');
      } else {
        showToast('导入失败，请检查配置内容');
      }
    } catch (_) {
      showToast('这不是有效的服务器配置');
    }
  }

  Widget _networkCard(BuildContext context) {
    final p = MzPalette.of(context);
    return MzCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MzSectionTitle(
            title: '网络',
            subtitle: '留空使用默认配置，保存后请重启客户端。',
            trailing: [
              if (_changes.isNotEmpty)
                MzPill(label: '未保存', color: p.warn, dense: true)
            ],
          ),
          for (final entry in _fields.entries) ...[
            const SizedBox(height: 12),
            _fieldLabel(context,
                '${_labels[entry.key]}${_locked.contains(entry.key) ? ' · 由管理员管理' : ''}'),
            MzField(
              controller: entry.value,
              readOnly: _saving || _locked.contains(entry.key),
              onChanged: (_) => setState(() => _networkError = null),
              hint: entry.key == 'key' ? '与服务端 hbbs 公钥一致' : '主机名或 IP，可附加端口',
              icon: entry.key == 'key'
                  ? Icons.vpn_key_outlined
                  : entry.key == 'relay-server'
                      ? Icons.router_outlined
                      : Icons.dns_outlined,
              obscure: entry.key == 'key' && !_showKey,
              suffix: entry.key != 'key'
                  ? null
                  : IconButton(
                      tooltip: _showKey ? '隐藏公钥' : '显示公钥',
                      icon: Icon(
                          _showKey
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 18),
                      onPressed: () => setState(() => _showKey = !_showKey),
                    ),
            ),
          ],
          if (_networkError != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_networkError!,
                  style: MzType.small(context).copyWith(color: p.danger)),
            ),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 6, children: [
            ElevatedButton.icon(
              icon: const Icon(Icons.save_outlined, size: 17),
              label: Text(_saving ? '正在保存…' : '保存配置'),
              onPressed: _saving || _changes.isEmpty ? null : _saveNetwork,
            ),
            TextButton(
                onPressed: _saving ? null : () => setState(_loadNetwork),
                child: Text(_changes.isEmpty ? '重新读取' : '撤销并重新读取')),
            TextButton.icon(
                onPressed: _saving ? null : _importFromClipboard,
                icon: const Icon(Icons.content_paste_go_rounded, size: 17),
                label: const Text('从剪贴板导入')),
            TextButton.icon(
                onPressed: _saving ? null : _restoreBundled,
                icon: const Icon(Icons.restore_rounded, size: 17),
                label: const Text('用内置配置')),
          ]),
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
                      account.isEmpty ? '未登录，所有会话仍在本机完成' : '已登录魔样账号',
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
                            fontSize: 12, letterSpacing: 0.8, color: p.muted)),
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
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: SingleChildScrollView(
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
                      child:
                          Icon(Icons.key_rounded, size: 18, color: p.primary),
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
                  onSubmitted: (_) => _save(),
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
      )),
    );
  }
}
