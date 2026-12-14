import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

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
  const MzHomeView({super.key, required this.onOpenSettings});

  @override
  State<MzHomeView> createState() => _MzHomeViewState();
}

class _MzHomeViewState extends State<MzHomeView> {
  final _idController = TextEditingController();
  final _idFocus = FocusNode();

  Timer? _statusTimer;
  int _statusNum = 0; // 1 ready, 0 connecting, -1 not ready
  bool _serviceStopped = false;
  String _systemError = '';
  String _hostName = '';

  @override
  void initState() {
    super.initState();
    _bootstrap();
    _statusTimer =
        Timer.periodic(const Duration(seconds: 3), (_) => _refreshStatus());
  }

  Future<void> _bootstrap() async {
    try {
      _hostName = Platform.localHostname;
    } catch (_) {
      _hostName = '';
    }
    _refreshStatus();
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

  Future<void> _refreshStatus() async {
    try {
      final status =
          jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
      final num = status['status_num'] as int? ?? -1;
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
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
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
    final raw = (peerId ?? _idController.text).replaceAll(' ', '');
    if (raw.isEmpty) {
      showToast('请先输入远程设备 ID');
      _idFocus.requestFocus();
      return;
    }
    connect(context, raw);
  }

  /// 删掉一条过期/失效的最近连接记录。
  Future<void> _removeRecent(String id) async {
    await MzNative.removeRecent(id);
    if (mounted) setState(() {});
    showToast('已删除该记录');
  }

  /// 清空当前显示的最多 5 条记录。
  Future<void> _clearRecent(List<Peer> peers) async {
    for (final peer in peers) {
      await MzNative.removeRecent(peer.id);
    }
    if (mounted) setState(() {});
    showToast('已清空最近连接');
  }

  ({String label, Color color}) _statusChip(MzPalette p) {
    if (_serviceStopped) {
      return (label: '服务未运行', color: p.danger);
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
            padding: const EdgeInsets.fromLTRB(MzSize.pagePadding, 4,
                MzSize.pagePadding, MzSize.pagePadding),
            child: LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth >= 840;
                final device = _deviceCard(context);
                final connectCard = _connectCard(context);
                final cloudCard = _cloudCard(context);
                if (!wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      device,
                      const SizedBox(height: 16),
                      connectCard,
                      const SizedBox(height: 16),
                      cloudCard,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                    cloudCard,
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
                Text('远控', style: MzType.h1(context)),
                const SizedBox(height: 3),
                Text(
                  auth.account.value.isEmpty
                      ? '本机已就绪，输入对方设备 ID 即可建立会话'
                      : '${auth.account.value} · 输入对方设备 ID 即可建立会话',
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
            onTap: _refreshStatus,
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
            subtitle: '把 ID 与密码告知对方，即可接受远程协助',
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
                v.text.isEmpty ? '————  ————  ————' : v.text,
                style: MzType.mono(context).copyWith(
                  color: v.text.isEmpty ? p.muted : p.ink,
                  fontSize: 24,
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
                        v.text.isEmpty ? '— — — —' : v.text,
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
                    onTap: MzNative.startService,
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
                  Text(
                    _systemError.isEmpty ? '在线' : '异常',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _systemError.isEmpty ? p.success : p.danger,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Divider(color: p.hairline, height: 1),
          const SizedBox(height: 12),
          _hint(context, Icons.lock_outline_rounded, '连接需对方确认或输入密码'),
          const SizedBox(height: 7),
          _hint(context, Icons.bolt_rounded, 'ID 直达，无需公网 IP'),
          const SizedBox(height: 7),
          _hint(context, Icons.shield_outlined, '会话全程加密，画面不外泄'),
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
          child: Text(text,
              style: MzType.small(context).copyWith(fontSize: 11.5)),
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
            subtitle: '输入 9 位设备 ID，回车或点击连接',
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: MzField(
                  controller: _idController,
                  focusNode: _idFocus,
                  hint: '远程设备 ID',
                  icon: Icons.dialpad_rounded,
                  onSubmitted: (_) => _connect(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.4,
                    color: p.ink,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              MzPrimaryButton(
                label: '连接',
                icon: Icons.arrow_outward_rounded,
                height: 46,
                onTap: _connect,
              ),
            ],
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: MzNative.recentNotifier,
            builder: (context, _) {
              final peers = MzNative.recentPeers;
              final shown = peers.take(5).toList();
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text('最近连接', style: MzType.label(context)),
                      const Spacer(),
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
        ],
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
            Row(
              children: [
                Icon(Icons.cloud_off_rounded, size: 14, color: p.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '当前是本地模式；登录账号后，同账号设备会自动出现在这里',
                    style: MzType.small(context),
                  ),
                ),
              ],
            )
          else
            Obx(() {
              final peers = MzNative.cloudPeers;
              if (peers.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.devices_other_rounded, size: 14, color: p.muted),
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
            child: Icon(_platformIcon(peer.platform), size: 17, color: p.inkSub),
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
          MzPill(label: peer.online ? '在线' : '离线',
              color: peer.online ? p.success : p.muted, dense: true),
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
    if (mounted) setState(() {});
    showToast('已同步账号设备');
  }

  Future<void> _deleteCloudPeer(String id) async {
    await MzNative.deleteCloudPeer(id);
    if (mounted) setState(() {});
    showToast('已从账号设备中删除');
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
            child: Icon(_platformIcon(peer.platform),
                size: 17, color: p.inkSub),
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
