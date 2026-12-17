import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../common.dart';
import '../consts.dart';
import '../models/platform_model.dart';
import '../models/peer_model.dart';
import 'mz_native.dart';
import 'mz_auth.dart';
import 'mz_theme.dart';
import 'mz_ui.dart';

/// Remote-control home: local device panel + connect panel + recent sessions.
class MzHomeView extends StatefulWidget {
  final VoidCallback onOpenSettings;
  final VoidCallback? onRequireCloudLogin;
  const MzHomeView({
    super.key,
    required this.onOpenSettings,
    this.onRequireCloudLogin,
  });

  @override
  State<MzHomeView> createState() => _MzHomeViewState();
}

class _MzHomeViewState extends State<MzHomeView> {
  final _idController = TextEditingController();
  final _idFocus = FocusNode();

  Timer? _statusTimer;
  Timer? _onlineTimer;
  int _statusNum = 0; // 1 ready, 0 connecting, -1 not ready
  bool _serviceStopped = false;
  bool _fileTransferMode = false;
  bool _hidePassword = true;
  bool _showAllRecent = false;
  String _systemError = '';
  String _hostName = '';

  String _permTitle = '';
  String _permDesc = '';
  String _permAction = '';
  VoidCallback? _permOnTap;

  @override
  void initState() {
    super.initState();
    _bootstrap();
    _checkPermissions();
    _statusTimer =
        Timer.periodic(const Duration(seconds: 3), (_) => _refreshStatus());
    _onlineTimer = Timer.periodic(
        const Duration(seconds: 6), (_) => _refreshCloudOnline());
    Future<void>.delayed(const Duration(seconds: 1), _refreshCloudOnline);
  }

  void _refreshCloudOnline() {
    MzNative.refreshOnline(MzNative.cloudPeers.map((peer) => peer.id).toList());
  }

  Future<void> _bootstrap() async {
    try {
      _hostName = Platform.localHostname;
    } catch (_) {
      _hostName = '';
    }
    _refreshStatus();
    unawaited(_ensureHostService());
    try {
      MzNative.fetchId();
      MzNative.loadRecent();
    } catch (_) {}
    try {
      final last = await bind.mainGetLastRemoteId();
      if (mounted && _idController.text.isEmpty && last.isNotEmpty) {
        _idController.text = last;
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  /// 被控服务被关掉后，其它设备会把本机看成离线。打开主界面时直接拉起。
  Future<void> _ensureHostService() async {
    try {
      if (await mainGetBoolOption(kOptionStopService)) {
        await MzNative.startService();
        await _refreshStatus();
      }
    } catch (_) {}
  }

  Future<void> _refreshStatus() async {
    try {
      final status =
          jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
      var num = status['status_num'] as int? ?? -1;
      if (num == 0) {
        // 移动端没有在线状态推送，探一次 ID 服务器，别一直挂着「正在连接服务器」。
        num = await MzNative.probeIdServer();
      }
      final stopped = await mainGetBoolOption(kOptionStopService);
      final err = await bind.mainGetError();
      if (!mounted) return;
      if (num != _statusNum ||
          stopped != _serviceStopped ||
          err != _systemError) {
        setState(() {
          _statusNum = num;
          _serviceStopped = stopped;
          _systemError = err;
        });
      }
    } catch (_) {}
    _checkPermissions();
  }

  /// 被控端能否出画面/被操作，取决于系统授权。缺什么就在这里提示什么，
  /// 点按钮直接跳到对应的系统设置页。
  void _checkPermissions() {
    var title = '';
    var desc = '';
    var action = '';
    VoidCallback? onTap;
    try {
      if (Platform.isMacOS) {
        final outgoingOnly = bind.isOutgoingOnly();
        if (!outgoingOnly && !bind.mainIsCanScreenRecording(prompt: false)) {
          title = '需要「屏幕录制」权限';
          desc = '没有这个权限，别人连上来只能看到黑屏。点右侧按钮打开系统设置，勾选 MoYoungDesk 后重启一次客户端即可。';
          action = '去授权';
          onTap = () async {
            bind.mainIsCanScreenRecording(prompt: true);
            await launchUrl(Uri.parse(
                'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'));
          };
        } else if (!outgoingOnly && !bind.mainIsProcessTrusted(prompt: false)) {
          title = '需要「辅助功能」权限';
          desc = '用于接收远端的鼠标键盘操作。点右侧按钮打开系统设置，勾选 MoYoungDesk。';
          action = '去授权';
          onTap = () async {
            bind.mainIsProcessTrusted(prompt: true);
            await launchUrl(Uri.parse(
                'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'));
          };
        } else if (!bind.mainIsCanInputMonitoring(prompt: false)) {
          title = '需要「输入监控」权限';
          desc = '用于接收远端的键盘输入。点右侧按钮打开系统设置，勾选 MoYoungDesk。';
          action = '去授权';
          onTap = () async {
            bind.mainIsCanInputMonitoring(prompt: true);
            await launchUrl(Uri.parse(
                'x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent'));
          };
        }
      } else if (Platform.isWindows &&
          !bind.isDisableInstallation() &&
          !bind.mainIsInstalled()) {
        title = '还没有安装为系统服务';
        desc = '不安装服务时，本机锁屏、注销或重启后别人无法连上。建议先安装服务。';
        action = '立即安装';
        onTap = () => bind.mainGotoInstall();
      }
    } catch (_) {}
    if (title == _permTitle && desc == _permDesc) return;
    if (!mounted) return;
    setState(() {
      _permTitle = title;
      _permDesc = desc;
      _permAction = action;
      _permOnTap = onTap;
    });
  }

  Widget _permissionCard(BuildContext context) {
    final p = MzPalette.of(context);
    return MzCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      color: Color.alphaBlend(p.warn.withValues(alpha: 0.08), p.surface),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, color: p.warn, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _permTitle,
                  style: MzType.body(context)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(_permDesc, style: MzType.small(context)),
              ],
            ),
          ),
          const SizedBox(width: 14),
          MzPrimaryButton(
            label: _permAction,
            onTap: _permOnTap,
            height: 38,
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _onlineTimer?.cancel();
    _idController.dispose();
    _idFocus.dispose();
    super.dispose();
  }

  void _copy(String text, String label) {
    if (text.isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    showToast('$label已复制');
  }

  void _connect([String? peerId]) {
    final raw = (peerId ?? _idController.text).replaceAll(RegExp(r'\s'), '');
    if (raw.isEmpty) {
      showToast('请先输入远程设备 ID');
      _idFocus.requestFocus();
      return;
    }
    if (RegExp(r'[:/.]|^\d{1,3}(\.\d{1,3}){3}$').hasMatch(raw)) {
      showToast('请填写设备 ID，不要填写 IP 或端口');
      return;
    }
    if (!RegExp(r'^[A-Za-z0-9_-]{6,32}$').hasMatch(raw)) {
      showToast('设备 ID 应为 6 到 32 位字母或数字');
      return;
    }
    connect(context, raw, isFileTransfer: peerId == null && _fileTransferMode);
  }

  /// 删掉一条过期/失效的最近连接记录。
  Future<void> _removeRecent(String id) async {
    final peer = MzNative.recentPeers.where((peer) => peer.id == id).toList();
    if (peer.isNotEmpty) await _clearRecent(peer);
  }

  Future<void> _clearRecent(List<Peer> peers) async {
    final ids = peers.map((peer) => peer.id).toList();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除最近连接记录？'),
        content: Text('将删除 ${ids.length} 台设备的本地连接记录及其连接配置，包括已记住的密码。此操作无法撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    for (final id in ids) {
      await MzNative.removeRecent(id);
    }
    if (mounted) setState(() {});
  }

  ({String label, Color color}) _statusChip(MzPalette p) {
    if (_serviceStopped) {
      return (label: '服务未运行', color: p.danger);
    }
    if (_systemError.isNotEmpty) {
      return (label: '服务异常', color: p.danger);
    }
    if (_statusNum == 1) {
      return (label: '服务就绪', color: p.success);
    }
    if (_statusNum == 0) {
      return (label: '正在连接服务器', color: p.warn);
    }
    return (label: '未连接服务器', color: p.danger);
  }

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    final status = _statusChip(p);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _topBar(context, status),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                MzSize.pagePadding, 4, MzSize.pagePadding, MzSize.pagePadding),
            child: LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth >= 620;
                final perm =
                    _permTitle.isEmpty ? null : _permissionCard(context);
                final device = _deviceCard(context);
                final connectCard = _connectCard(context);
                final deviceLists = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _recentCard(context),
                    const SizedBox(height: 16),
                    _cloudCard(context),
                  ],
                );
                if (!wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (perm != null) ...[
                        perm,
                        const SizedBox(height: 16),
                      ],
                      device,
                      const SizedBox(height: 16),
                      connectCard,
                      const SizedBox(height: 16),
                      deviceLists,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (perm != null) ...[
                      perm,
                      const SizedBox(height: 16),
                    ],
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 44, child: device),
                          const SizedBox(width: 16),
                          Expanded(flex: 56, child: connectCard),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    deviceLists,
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _topBar(BuildContext context, ({String label, Color color}) status) {
    final auth = MzAuth.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          MzSize.pagePadding, 18, MzSize.pagePadding, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('连接工作台', style: MzType.h1(context)),
                const SizedBox(height: 3),
                Text(
                  auth.account.value.isEmpty ? '远程控制与文件传输' : auth.account.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MzType.small(context),
                ),
              ],
            ),
          ),
          MzPill(label: status.label, color: status.color),
          const SizedBox(width: 10),
          MzIconAction(
            icon: Icons.refresh_rounded,
            tooltip: '刷新状态',
            onTap: () {
              _refreshStatus();
              MzNative.fetchId();
              MzNative.loadRecent();
            },
          ),
          MzIconAction(
            icon: Icons.tune_rounded,
            tooltip: '设置',
            onTap: widget.onOpenSettings,
          ),
        ],
      ),
    );
  }

  Widget _deviceCard(BuildContext context) {
    final p = MzPalette.of(context);
    final idCtrl = MzNative.id;
    final passCtrl = MzNative.password;

    return MzCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MzSectionTitle(
            title: '本机设备',
            subtitle: '仅向可信任的人提供 ID 和密码',
            trailing: [
              MzIconAction(
                icon: Icons.copy_rounded,
                tooltip: '复制 ID',
                onTap: () => _copy(idCtrl.text, '设备 ID'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('设备 ID', style: MzType.label(context)),
          const SizedBox(height: 6),
          GestureDetector(
            onDoubleTap: () => _copy(idCtrl.text, '设备 ID'),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: idCtrl,
              builder: (_, v, __) => SelectableText(
                v.text.isEmpty ? '正在获取…' : v.text,
                style: MzType.mono(context).copyWith(
                  color: v.text.isEmpty ? p.muted : p.primary,
                  letterSpacing: 1.1,
                  fontSize: v.text.isEmpty ? 16 : 24,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Divider(color: p.hairline, height: 1),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('一次性密码', style: MzType.label(context)),
                    const SizedBox(height: 6),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: passCtrl,
                      builder: (_, v, __) => Text(
                        v.text.isEmpty
                            ? '—'
                            : (_hidePassword ? '••••••' : v.text),
                        style: TextStyle(
                          fontSize: 17,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2.6,
                          color: p.inkSub,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              MzIconAction(
                icon: _hidePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                tooltip: _hidePassword ? '显示密码' : '隐藏密码',
                onTap: () => setState(() => _hidePassword = !_hidePassword),
              ),
              MzIconAction(
                icon: Icons.autorenew_rounded,
                tooltip: '刷新密码',
                onTap: MzNative.refreshPassword,
              ),
              MzIconAction(
                icon: Icons.copy_rounded,
                tooltip: '复制密码',
                onTap: () => _copy(passCtrl.text, '密码'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(MzSize.rSm),
              border: Border.all(color: p.hairline),
            ),
            child: Row(
              children: [
                Icon(Icons.computer_rounded, size: 15, color: p.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _hostName.isEmpty ? '本机' : _hostName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MzType.small(context)
                        .copyWith(color: p.inkSub, fontSize: 12),
                  ),
                ),
                if (_serviceStopped)
                  InkWell(
                    onTap: _ensureHostService,
                    child: Text(
                      '启动服务',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.primary,
                      ),
                    ),
                  )
                else
                  Text(Platform.operatingSystem, style: MzType.small(context)),
              ],
            ),
          ),
          if (_systemError.isNotEmpty) ...[
            const SizedBox(height: 10),
            _hint(context, Icons.error_outline, _systemError),
          ],
        ],
      ),
    );
  }

  Widget _hint(BuildContext context, IconData icon, String text) {
    final p = MzPalette.of(context);
    return Row(
      children: [
        Icon(icon, size: 13, color: p.muted),
        const SizedBox(width: 7),
        Expanded(
          child:
              Text(text, style: MzType.small(context).copyWith(fontSize: 11.5)),
        ),
      ],
    );
  }

  Widget _connectCard(BuildContext context) {
    final p = MzPalette.of(context);
    return MzCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MzSectionTitle(
            title: '连接远程设备',
            subtitle: _fileTransferMode ? '仅传输文件，不打开远程桌面' : '查看并操作对方的桌面',
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: p.surfaceSoft,
              borderRadius: BorderRadius.circular(MzSize.rSm),
            ),
            child: Row(children: [
              _mode(context, false, Icons.desktop_windows_outlined, '远程控制'),
              _mode(context, true, Icons.folder_open_rounded, '文件传输'),
            ]),
          ),
          const SizedBox(height: 14),
          MzField(
            controller: _idController,
            focusNode: _idFocus,
            hint: '填写对方的 ID，不要填写 IP',
            icon: Icons.dialpad_rounded,
            onSubmitted: (_) => _connect(),
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.4,
                color: p.ink),
          ),
          const SizedBox(height: 14),
          MzPrimaryButton(
            label: _fileTransferMode ? '开始传输' : '连接',
            icon: _fileTransferMode
                ? Icons.folder_open_rounded
                : Icons.arrow_forward_rounded,
            expand: true,
            onTap: _connect,
          ),
        ],
      ),
    );
  }

  Widget _mode(BuildContext context, bool files, IconData icon, String label) {
    final p = MzPalette.of(context);
    final active = files == _fileTransferMode;
    return Expanded(
      child: Semantics(
        selected: active,
        child: TextButton.icon(
          onPressed: () => setState(() => _fileTransferMode = files),
          style: TextButton.styleFrom(
            foregroundColor: active ? p.primary : p.inkSub,
            backgroundColor: active ? p.surface : Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(MzSize.rXs)),
          ),
          icon: Icon(icon, size: 16),
          label: Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
        ),
      ),
    );
  }

  Widget _recentCard(BuildContext context) {
    final p = MzPalette.of(context);
    return MzCard(
      child: ListenableBuilder(
        listenable: MzNative.recentNotifier,
        builder: (context, _) {
          final peers = MzNative.recentPeers;
          final shown = peers.take(_showAllRecent ? peers.length : 5).toList();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.history_rounded, size: 19, color: p.primary),
                  const SizedBox(width: 7),
                  Expanded(child: Text('最近连接', style: MzType.h2(context))),
                  if (peers.length > 5)
                    TextButton(
                      onPressed: () =>
                          setState(() => _showAllRecent = !_showAllRecent),
                      child:
                          Text(_showAllRecent ? '收起' : '全部 (${peers.length})'),
                    ),
                  if (shown.isEmpty)
                    Text('连接后自动记录', style: MzType.small(context))
                  else
                    InkWell(
                      onTap: () => _clearRecent(shown),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 3),
                        child: Row(
                          children: [
                            Icon(Icons.delete_sweep_outlined,
                                size: 13, color: p.muted),
                            const SizedBox(width: 4),
                            Text(
                              '清空',
                              style: MzType.small(context)
                                  .copyWith(fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (shown.isEmpty)
                SizedBox(
                  height: 118,
                  child: MzEmpty(
                    icon: Icons.history_rounded,
                    title: '还没有连接记录',
                    hint: '连接成功后会自动出现在这里',
                  ),
                )
              else
                ...() {
                  final rows = <Widget>[];
                  for (var i = 0; i < shown.length; i++) {
                    if (i > 0) {
                      rows.add(Divider(color: p.hairline, height: 1));
                    }
                    rows.add(_peerRow(context, shown[i]));
                  }
                  return rows;
                }(),
            ],
          );
        },
      ),
    );
  }

  /// 账号设备卡：地址簿里同账号登录过的所有设备。
  Widget _cloudCard(BuildContext context) {
    final p = MzPalette.of(context);
    final signed = MzNative.cloudSignedIn;
    return MzCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MzSectionTitle(
            title: '我的设备',
            subtitle: '同一账号登录的设备会自动同步到这里',
            trailing: [
              MzIconAction(
                icon: Icons.sync_rounded,
                tooltip: '立即同步',
                onTap: _syncCloud,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!signed)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 14, color: p.warn),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '尚未登录魔样账号，设备列表不会与手机同步。请使用与手机相同的账号登录。',
                        style: MzType.small(context),
                      ),
                    ),
                  ],
                ),
                if (widget.onRequireCloudLogin != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: widget.onRequireCloudLogin,
                      icon: const Icon(Icons.login_rounded, size: 18),
                      label: const Text('登录账号并同步设备'),
                    ),
                  ),
                ],
              ],
            )
          else
            ListenableBuilder(
              listenable: MzNative.cloudNotifier,
              builder: (_, __) => Obx(() {
              final peers = MzNative.cloudPeers;
              if (peers.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.devices_other_rounded,
                          size: 14, color: p.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '该账号下还没有其它设备，在新设备上用同一账号登录即可自动出现',
                          style: MzType.small(context),
                        ),
                      ),
                    ],
                  ),
                );
              }
              final rows = <Widget>[];
              for (var i = 0; i < peers.length; i++) {
                if (i > 0) rows.add(Divider(color: p.hairline, height: 1));
                rows.add(_cloudPeerRow(context, peers[i]));
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rows,
              );
            }),
            ),
        ],
      ),
    );
  }

  Widget _cloudPeerRow(BuildContext context, Peer peer) {
    final p = MzPalette.of(context);
    final title = peer.alias.isNotEmpty
        ? peer.alias
        : (peer.hostname.isNotEmpty ? peer.hostname : peer.id);
    return _HoverRow(
      onTap: () => _connect(peer.id),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: p.surfaceSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child:
                Icon(_platformIcon(peer.platform), size: 17, color: p.inkSub),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  peer.id,
                  style: TextStyle(
                    fontSize: 11.5,
                    letterSpacing: 0.6,
                    color: p.muted,
                  ),
                ),
              ],
            ),
          ),
          MzPill(
              label: peer.online ? '在线' : '离线',
              color: peer.online ? p.success : p.muted,
              dense: true),
          const SizedBox(width: 6),
          MzIconAction(
            icon: Icons.play_arrow_rounded,
            tooltip: '连接',
            size: 28,
            onTap: () => _connect(peer.id),
          ),
          MzIconAction(
            icon: Icons.close_rounded,
            tooltip: '从账号设备中删除',
            size: 28,
            onTap: () => _deleteCloudPeer(peer.id),
          ),
        ],
      ),
    );
  }

  Future<void> _syncCloud() async {
    await MzNative.syncCloud();
    _refreshCloudOnline();
    if (mounted) setState(() {});
    showToast('已同步账号设备');
  }

  Future<void> _deleteCloudPeer(String id) async {
    final error = await MzNative.deleteCloudPeer(id);
    if (!mounted) return;
    setState(() {});
    showToast(error ?? '已从账号设备中删除');
  }

  Widget _peerRow(BuildContext context, Peer peer) {
    final p = MzPalette.of(context);
    final title = peer.alias.isNotEmpty
        ? peer.alias
        : (peer.hostname.isNotEmpty ? peer.hostname : peer.id);
    return _HoverRow(
      onTap: () => _connect(peer.id),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: p.surfaceSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child:
                Icon(_platformIcon(peer.platform), size: 17, color: p.inkSub),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  peer.id,
                  style: TextStyle(
                    fontSize: 11.5,
                    letterSpacing: 0.6,
                    color: p.muted,
                  ),
                ),
              ],
            ),
          ),
          if (peer.online)
            MzPill(label: '在线', color: p.success, dense: true)
          else
            MzPill(label: '离线', color: p.muted, dense: true),
          const SizedBox(width: 6),
          MzIconAction(
            icon: Icons.play_arrow_rounded,
            tooltip: '连接',
            size: 28,
            onTap: () => _connect(peer.id),
          ),
          MzIconAction(
            icon: Icons.folder_open_rounded,
            tooltip: '文件传输',
            size: 28,
            onTap: () => connect(context, peer.id, isFileTransfer: true),
          ),
          MzIconAction(
            icon: Icons.close_rounded,
            tooltip: '删除这条记录',
            size: 28,
            onTap: () => _removeRecent(peer.id),
          ),
        ],
      ),
    );
  }

  IconData _platformIcon(String platform) {
    switch (platform.toLowerCase()) {
      case 'windows':
        return Icons.desktop_windows_rounded;
      case 'mac os':
      case 'macos':
        return Icons.laptop_mac_rounded;
      case 'linux':
        return Icons.computer_rounded;
      case 'android':
        return Icons.phone_android_rounded;
      default:
        return Icons.devices_rounded;
    }
  }
}

/// Row with a subtle hover surface.
class _HoverRow extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _HoverRow({required this.child, this.onTap});

  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: _hover ? p.surfaceAlt : Colors.transparent,
            borderRadius: BorderRadius.circular(MzSize.rSm),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
