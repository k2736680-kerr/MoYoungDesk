import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/hbbs/hbbs.dart';
import 'package:flutter_hbb/common/widgets/login.dart'
    show verificationCodeDialog;
import 'package:flutter_hbb/models/platform_model.dart';

import '../common.dart';
import 'mz_auth.dart';
import 'mz_theme.dart';
import 'mz_ui.dart';

/// Full-surface sign-in screen: brand story on the left, credentials on the
/// right. Skipping is always possible — remote control never depends on it.
class MzLoginPage extends StatefulWidget {
  final VoidCallback onDone;
  const MzLoginPage({super.key, required this.onDone});

  @override
  State<MzLoginPage> createState() => _MzLoginPageState();
}

class _MzLoginPageState extends State<MzLoginPage> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _server = TextEditingController();

  final _userFocus = FocusNode();
  final _passFocus = FocusNode();

  bool _obscure = true;
  bool _busy = false;
  bool _showServer = false;
  String _error = '';
  String _version = '';
  bool _hasAccountApi = false;

  @override
  void initState() {
    super.initState();
    try {
      _server.text = bind.mainGetOptionSync(key: 'api-server');
      _hasAccountApi = !bind.isDisableAccount();
    } catch (_) {
      _hasAccountApi = true;
    }
    _initialServer = _server.text.trim();
    _loadVersion();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _hasAccountApi) _userFocus.requestFocus();
    });
  }

  Future<void> _loadVersion() async {
    try {
      final v = await bind.mainGetVersion();
      if (mounted) setState(() => _version = v);
    } catch (_) {}
  }

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    _server.dispose();
    _userFocus.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  /// 账号服务器既用于 ID/中继，也用于 /api 账号接口；后者需要带 scheme。
  /// 自建服务基本都在 http 上，没写协议和端口时按 `http://host:21114` 处理，
  /// 不然会拼出 `https://host`（443），请求直接握手失败。
  static String _toApiServer(String input) {
    var v = input.trim();
    if (v.isEmpty) return '';
    if (!v.startsWith('http://') && !v.startsWith('https://')) {
      v = 'http://$v';
    }
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    final uri = Uri.tryParse(v);
    if (uri != null && !uri.hasPort) {
      v = '$v:21114';
    }
    return v;
  }

  late String _initialServer;

  Future<bool> _saveServer() async {
    final value = _server.text.trim();
    if (value == _initialServer) return true;
    final api = _toApiServer(value);
    final uri = Uri.tryParse(api);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.path.isNotEmpty) {
      setState(() => _error = '请输入有效的账号服务器地址');
      return false;
    }
    try {
      if (bind.mainIsOptionFixed(key: 'api-server')) {
        setState(() => _error = '账号服务器已由管理员指定');
        return false;
      }
      await bind.mainSetOption(key: 'api-server', value: api);
      if (bind.mainGetOptionSync(key: 'api-server') != api) {
        throw StateError('server not saved');
      }
      await MzAuth.instance.saveServer(value);
      _initialServer = value;
    } catch (_) {
      if (mounted) setState(() => _error = '登录失败，账号服务器未能保存');
      return false;
    }
    if (mounted) {
      setState(() => _error = '');
      showToast('账号服务器已保存');
    }
    return true;
  }

  Future<void> _signIn() async {
    if (_busy) return;
    final user = _user.text.trim();
    final pass = _pass.text;
    if (user.isEmpty) {
      setState(() => _error = '请输入账号');
      _userFocus.requestFocus();
      return;
    }
    if (pass.isEmpty) {
      setState(() => _error = '请输入密码');
      _passFocus.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      if (!await _saveServer()) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      if (!mounted) return;
      final resp = await gFFI.userModel.login(LoginRequest(
        username: user,
        password: pass,
        id: await bind.mainGetMyId(),
        uuid: await bind.mainGetUuid(),
        autoLogin: true,
        type: HttpType.kAuthReqTypeAccount,
      ));
      var ok = false;
      if (resp.type == HttpType.kAuthResTypeToken) {
        if (resp.access_token != null) {
          await bind.mainSetLocalOption(
              key: 'access_token', value: resp.access_token!);
          await bind.mainSetLocalOption(
              key: 'user_info', value: jsonEncode(resp.user ?? {}));
        }
        ok = true;
      } else if (resp.type == HttpType.kAuthResTypeEmailCheck ||
          resp.type == HttpType.kAuthResTypeTfaCheck) {
        final isEmail = resp.tfa_type == null ||
            resp.tfa_type == HttpType.kAuthResTypeEmailCheck;
        if (mounted) setState(() => _busy = false);
        final verified =
            await verificationCodeDialog(resp.user, resp.secret, isEmail);
        ok = verified == true;
        if (mounted) setState(() => _busy = true);
      } else {
        _error = '服务器返回了无法识别的结果，请检查账号服务器配置';
      }
      if (ok) {
        await MzAuth.instance.signIn(user);
        // 登录成功后立刻拉一次地址簿，同账号的其它设备就出现在首页了。
        await MzAuth.instance.syncCloud();
        if (mounted) widget.onDone();
        return;
      }
    } on RequestException catch (e) {
      _error = _friendlyError(e.cause);
    } catch (e) {
      _error = '登录失败：$e';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        if (_error.isEmpty) _error = '登录失败，请检查账号与密码';
      });
    }
  }

  String _friendlyError(String cause) {
    switch (cause) {
      case 'Network Error':
        return '网络不可用，或账号服务器地址未配置';
      case 'Wrong Account or Password':
        return '账号或密码不正确';
      default:
        return cause.isEmpty ? '登录失败' : cause;
    }
  }

  Future<void> _skip() async {
    if (MzAuth.instance.needsCloudLogin) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('跳过登录？'),
          content: const Text(
              '已配置账号服务器。跳过登录时只能手动输入设备 ID，无法同步手机上的设备列表。'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('返回登录')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('仍跳过')),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    await MzAuth.instance.signIn('');
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MzPalette.of(context).canvas,
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 900 && c.maxHeight >= 600;
          if (!wide) {
            return SingleChildScrollView(
              child: Column(
                children: [
                  _compactHeader(context),
                  _formPanel(context, compact: true),
                ],
              ),
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(flex: 56, child: _HeroPanel()),
              Expanded(flex: 44, child: _formPanel(context, compact: false)),
            ],
          );
        },
      ),
    );
  }

  Widget _compactHeader(BuildContext context) {
    final p = MzPalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
      decoration: BoxDecoration(gradient: p.railGradient),
      child: Row(
        children: [
          const MzMark(size: 26, onDark: true),
          const SizedBox(width: 12),
          const MzWordmark(onDark: true, compact: true),
          const Spacer(),
          if (_version.isNotEmpty)
            Text('v$_version',
                style: TextStyle(
                    fontSize: 11, color: Colors.white.withValues(alpha: 0.55))),
        ],
      ),
    );
  }

  Widget _formPanel(BuildContext context, {required bool compact}) {
    final p = MzPalette.of(context);
    return Container(
      color: p.surface,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 28 : 54,
          vertical: compact ? 26 : 46,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!compact) ...[
                  const SizedBox(height: 10),
                  Text('欢迎回来', style: MzType.display(context)),
                  const SizedBox(height: 8),
                  Text(
                    '登录魔样账号以同步设备与授权；也可以跳过登录，直接开始远控。',
                    style: MzType.body(context).copyWith(color: p.muted),
                  ),
                  const SizedBox(height: 30),
                ] else
                  const SizedBox(height: 18),
                _label(context, '账号'),
                MzField(
                  controller: _user,
                  focusNode: _userFocus,
                  hint: _hasAccountApi ? '魔样账号 / 邮箱' : '账号登录未启用',
                  icon: Icons.alternate_email_rounded,
                  onSubmitted: (_) => _passFocus.requestFocus(),
                ),
                const SizedBox(height: 16),
                _label(context, '密码'),
                MzField(
                  controller: _pass,
                  focusNode: _passFocus,
                  hint: '登录密码',
                  icon: Icons.lock_outline_rounded,
                  obscure: _obscure,
                  onSubmitted: (_) => _signIn(),
                  suffix: MzIconAction(
                    icon: _obscure
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    tooltip: _obscure ? '显示密码' : '隐藏密码',
                    onTap: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                const SizedBox(height: 10),
                _serverSection(context),
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: p.danger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(MzSize.rSm),
                      border:
                          Border.all(color: p.danger.withValues(alpha: 0.28)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.error_outline_rounded,
                            size: 16, color: p.danger),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_error,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: p.danger)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                MzPrimaryButton(
                  label: '登录并开始远控',
                  icon: Icons.login_rounded,
                  expand: true,
                  height: 48,
                  loading: _busy,
                  onTap: _signIn,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: Divider(color: p.hairline)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('或', style: MzType.small(context)),
                    ),
                    Expanded(child: Divider(color: p.hairline)),
                  ],
                ),
                const SizedBox(height: 18),
                MzGhostButton(
                  label: '跳过登录，直接进入',
                  icon: Icons.arrow_forward_rounded,
                  expand: true,
                  height: 46,
                  onTap: _skip,
                ),
                const SizedBox(height: 14),
                Text(
                  '跳过登录不影响远控：本机 ID、密码与会话加密均在本地完成。',
                  style: MzType.small(context).copyWith(fontSize: 11.5),
                ),
                if (!compact) const SizedBox(height: 36),
                if (!compact)
                  Row(
                    children: [
                      Icon(Icons.lock_rounded, size: 13, color: p.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'MO YOUNG Desk${_version.isEmpty ? '' : ' v$_version'} · 会话端到端加密',
                          style: MzType.small(context).copyWith(fontSize: 11),
                        ),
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

  Widget _serverSection(BuildContext context) {
    final p = MzPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _showServer = !_showServer),
          borderRadius: BorderRadius.circular(MzSize.rXs),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.dns_outlined, size: 14, color: p.muted),
                const SizedBox(width: 6),
                Text('账号服务器', style: MzType.small(context)),
                const SizedBox(width: 4),
                Icon(
                  _showServer ? Icons.expand_less : Icons.expand_more,
                  size: 15,
                  color: p.muted,
                ),
              ],
            ),
          ),
        ),
        if (_showServer) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: MzField(
                  controller: _server,
                  hint: '例如 desk.moyoung.com',
                  icon: Icons.cloud_outlined,
                ),
              ),
              const SizedBox(width: 8),
              MzGhostButton(label: '保存', onTap: _saveServer),
            ],
          ),
        ],
      ],
    );
  }

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 7, left: 2),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: MzPalette.of(context).inkSub,
          ),
        ),
      );
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel();

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: BoxDecoration(gradient: p.railGradient)),
        Positioned(
          top: -120,
          right: -80,
          child: MzGlow(color: p.primary, size: 420),
        ),
        Positioned(
          bottom: -140,
          left: -100,
          child: MzGlow(color: p.accent, size: 460),
        ),
        CustomPaint(painter: _GridPainter()),
        Padding(
          padding: const EdgeInsets.fromLTRB(46, 42, 46, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const MzMark(size: 34, onDark: true),
                  const SizedBox(width: 14),
                  const MzWordmark(onDark: true),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16)),
                    ),
                    child: const Text(
                      '企业版',
                      style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                          color: Colors.white),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              const Text(
                '让每一台设备\n都在你手边',
                style: TextStyle(
                  fontSize: 38,
                  height: 1.18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '跨平台远程桌面 · 一台电脑接管全部测试机',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: Colors.white.withValues(alpha: 0.66),
                ),
              ),
              const SizedBox(height: 34),
              const _HeroFeature(
                icon: Icons.shield_moon_outlined,
                title: '会话加密',
                desc: '端到端加密与本地授权确认，敏感画面不外泄',
              ),
              const SizedBox(height: 16),
              const _HeroFeature(
                icon: Icons.bolt_rounded,
                title: '秒级接入',
                desc: '输入设备 ID 即可建立连接，无需公网 IP',
              ),
              const SizedBox(height: 16),
              const _HeroFeature(
                icon: Icons.devices_other_rounded,
                title: '多端一致',
                desc: 'Windows / macOS / Linux 同一套操作体验',
              ),
              const Spacer(),
              Row(
                children: [
                  Icon(Icons.verified_user_outlined,
                      size: 13, color: Colors.white.withValues(alpha: 0.5)),
                  const SizedBox(width: 6),
                  Text(
                    'MO YOUNG Desk · 内部定制构建',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.48),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeroFeature extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;
  const _HeroFeature({
    required this.icon,
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: Icon(icon, size: 17, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: Colors.white.withValues(alpha: 0.56),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    const step = 46.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
