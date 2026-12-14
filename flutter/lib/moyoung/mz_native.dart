import 'dart:async';

import 'package:flutter/material.dart';

import '../common.dart';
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

  /// 账号地址簿里的设备（= 同账号登录过的所有设备）。
  static List<Peer> get cloudPeers {
    try {
      return gFFI.abModel.currentAbPeers;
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

  /// 删除地址簿里的设备：服务端同步，其它设备也会跟着消失。
  static Future<void> deleteCloudPeer(String id) async {
    try {
      await gFFI.abModel.deletePeers([id]);
    } catch (_) {}
    await syncCloud();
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
