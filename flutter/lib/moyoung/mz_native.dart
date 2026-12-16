import 'dart:async';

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
      final ab = gFFI.abModel.currentAbPeers;
      final group = gFFI.groupModel.peers;
      if (ab.isEmpty) return List<Peer>.from(group);
      if (group.isEmpty) return List<Peer>.from(ab);
      final merged = <String, Peer>{};
      for (final p in [...group, ...ab]) {
        merged[p.id] = p;
      }
      return merged.values.toList();
    } catch (_) {
      return const <Peer>[];
    }
  }

  /// 拉一次地址簿。
  static Future<void> syncCloud() async {
    try {
      await UserModel.updateOtherModels();
    } catch (_) {}
  }

  /// 删除账号设备。legacy 服务只在 `/api/peers` 中保存这些记录，地址簿里没有对应数据。
  static Future<String?> deleteCloudPeer(String id) async {
    try {
      final api = '${await bind.mainGetApiServer()}/api/peers/$id';
      final headers = getHttpHeaders();
      headers['Content-Type'] = 'application/json';
      final response = await http.delete(Uri.parse(api), headers: headers);
      if (response.statusCode == 404 || response.statusCode == 405) {
        final removed = await gFFI.abModel.deletePeers([id]);
        if (!removed) return '服务器没有提供删除这台设备的接口';
      } else if (response.statusCode != 200 && response.statusCode != 204) {
        return '删除失败（HTTP ${response.statusCode}）';
      }
    } catch (error) {
      return '删除失败：$error';
    }
    await syncCloud();
    return null;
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
