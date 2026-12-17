import 'dart:async';
import 'dart:convert';
import 'dart:io' show Socket;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../common.dart';
import '../utils/http_service.dart' as http;
import '../models/peer_model.dart';
import '../models/platform_model.dart';
import '../models/user_model.dart';

/// Thin guard around the Rust bridge.
///
/// The bridge only exists once the native side is up. Widgets that read it
/// during the first frames — or in a widget test — fall back to neutral values
/// instead of throwing.
class MzNative {
  MzNative._();

  static final TextEditingController _fallbackId =
      TextEditingController(text: '');
  static final TextEditingController _fallbackPass =
      TextEditingController(text: '');
  static final _NoListenable _noRecent = _NoListenable();

  static TextEditingController get id {
    try {
      return gFFI.serverModel.serverId;
    } catch (_) {
      return _fallbackId;
    }
  }

  static TextEditingController get password {
    try {
      return gFFI.serverModel.serverPasswd;
    } catch (_) {
      return _fallbackPass;
    }
  }

  static Listenable get cloudNotifier {
    try {
      return gFFI.groupModel.peersModel;
    } catch (_) {
      return _noRecent;
    }
  }

  /// Asks the ID server which of these devices are currently reachable.
  static Future<void> refreshOnline(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      await bind.queryOnlines(ids: ids);
    } catch (_) {}
  }

  static Listenable get recentNotifier {
    try {
      return gFFI.recentPeersModel;
    } catch (_) {
      return _noRecent;
    }
  }

  static List<Peer> get recentPeers {
    try {
      return gFFI.recentPeersModel.peers;
    } catch (_) {
      return const <Peer>[];
    }
  }

  /// Preview/test helper: fills the fallback controllers when the native bridge
  /// is unavailable, so rendered previews look like a real session.
  static void debugSeedFallback({String id = '', String password = ''}) {
    _fallbackId.text = id;
    _fallbackPass.text = password;
  }

  static void fetchId() {
    try {
      gFFI.serverModel.fetchID();
    } catch (_) {}
  }

  static Future<void> loadRecent() async {
    try {
      await bind.mainLoadRecentPeers();
    } catch (_) {}
  }

  /// 从“最近连接”里删掉一条过期/失效的记录。
  static Future<void> removeRecent(String id) async {
    try {
      await bind.mainRemovePeer(id: id);
    } catch (_) {}
    await loadRecent();
  }

  /// 是否已登录账号服务器（地址簿同步依赖它）。
  static bool get cloudSignedIn {
    try {
      return gFFI.userModel.isLogin;
    } catch (_) {
      return false;
    }
  }

  /// 账号下可见设备。legacy API 走 `/api/peers`（groupModel），新地址簿走 abModel。
  static List<Peer> get cloudPeers {
    try {
      final hidden = hiddenPeers;
      final ab = gFFI.abModel.currentAbPeers;
      final group = gFFI.groupModel.peers;
      List<Peer> merged;
      if (ab.isEmpty) {
        merged = List<Peer>.from(group);
      } else if (group.isEmpty) {
        merged = List<Peer>.from(ab);
      } else {
        final map = <String, Peer>{};
        for (final p in [...group, ...ab]) {
          map[p.id] = p;
        }
        merged = map.values.toList();
      }
      if (hidden.isEmpty) return merged;
      return merged.where((p) => !hidden.contains(p.id)).toList();
    } catch (_) {
      return const <Peer>[];
    }
  }

  /// 本机已隐藏的账号设备（服务端没有删除接口时用来兜底）。
  static const _hiddenKey = 'mz-hidden-peers';

  static List<String> get hiddenPeers {
    try {
      final raw = bind.mainGetLocalOption(key: _hiddenKey);
      if (raw.trim().isEmpty) return <String>[];
      return raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    } catch (_) {
      return <String>[];
    }
  }

  static Future<void> _setHiddenPeers(List<String> ids) async {
    try {
      await bind.mainSetLocalOption(key: _hiddenKey, value: ids.join(','));
    } catch (_) {}
  }

  /// 拉一次地址簿。
  static Future<void> syncCloud() async {
    try {
      await UserModel.updateOtherModels();
    } catch (_) {}
  }

  /// 删除账号设备。
  ///
  /// 顺序：地址簿里有的走 `DELETE /api/ab/peer/{guid}`；不在地址簿里的
  /// （服务端只把它们登记在 `/api/peers`）试一次 legacy 删除；服务端两个
  /// 接口都不认的时候，本机隐藏，列表里不再出现。
  static Future<String?> deleteCloudPeer(String id) async {
    var removed = false;
    if (_inAddressBook(id)) {
      try {
        removed = await gFFI.abModel.deletePeers([id]);
      } catch (_) {
        removed = false;
      }
    }
    if (!removed) {
      try {
        final api = '${await bind.mainGetApiServer()}/api/peers/$id';
        final headers = getHttpHeaders();
        headers['Content-Type'] = 'application/json';
        final response = await http.delete(Uri.parse(api), headers: headers);
        removed =
            response.statusCode == 200 || response.statusCode == 204;
      } catch (_) {
        removed = false;
      }
    }
    final hidden = hiddenPeers.toList();
    if (removed) {
      hidden.remove(id);
    } else if (!hidden.contains(id)) {
      hidden.add(id);
    }
    await _setHiddenPeers(hidden);
    await syncCloud();
    return null;
  }

  static bool _inAddressBook(String id) {
    try {
      return gFFI.abModel.currentAbPeers.any((p) => p.id == id);
    } catch (_) {
      return false;
    }
  }

  static DateTime _probeAt = DateTime.fromMillisecondsSinceEpoch(0);
  static int _probeState = 0;

  /// ID 服务器能不能连上。
  ///
  /// 移动端没有在线状态推送（`main_check_connect_status` 在 Android/iOS 上
  /// 是空实现），`status_num` 会一直停在 0。这里用一次 TCP 探活兜底。
  static Future<int> probeIdServer() async {
    final now = DateTime.now();
    if (now.difference(_probeAt).inSeconds < 10) return _probeState;
    _probeAt = now;
    _probeState = 0;
    try {
      final raw =
          (await bind.mainGetOption(key: 'custom-rendezvous-server')).trim();
      if (raw.isEmpty) return _probeState = -1;
      var host = raw;
      var port = 21116;
      final parts = raw.split(':');
      if (parts.length == 2) {
        final maybePort = int.tryParse(parts[1]);
        if (maybePort != null && maybePort > 0) {
          host = parts[0];
          port = maybePort;
        }
      }
      final socket =
          await Socket.connect(host, port, timeout: const Duration(seconds: 3));
      socket.destroy();
      _probeState = 1;
    } catch (_) {
      _probeState = -1;
    }
    return _probeState;
  }

  /// 把打包进 App 的 `assets/server-config.secret` 当作默认服务器配置。
  ///
  /// 桌面端由 Rust 从程序目录读取；Android 的 APK 里没有可写的配置文件，
  /// 只能从这里补一次，否则装完就是空配置、连不上也登不上。
  static Future<void> applyBundledServerConfig() async {
    try {
      final current = await bind.mainGetOption(key: 'custom-rendezvous-server');
      if (current.trim().isNotEmpty) return;
      final raw = (await rootBundle.loadString('assets/server-config.secret'))
          .trim();
      if (raw.isEmpty) return;
      final sc = ServerConfig.decode(raw);
      if (sc.idServer.isEmpty) return;
      await setServerConfig(null, null, sc);
    } catch (_) {}
  }

  /// 重新生成一次性密码。
  static Future<void> refreshPassword() async {
    try {
      await bind.mainUpdateTemporaryPassword();
    } catch (_) {}
  }

  /// 服务被停止后手动拉起。
  static Future<void> startService() async {
    try {
      await start_service(true);
    } catch (_) {}
  }
}

class _NoListenable extends ChangeNotifier implements Listenable {
  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}
