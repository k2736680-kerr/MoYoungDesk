import 'package:get/get.dart';

import '../common.dart';
import '../models/platform_model.dart';
import '../models/user_model.dart';

/// Local sign-in state for MO YOUNG Desk.
///
/// The desktop client works fully offline; an account session only unlocks the
/// account-bound niceties. The flag itself lives in the same local option store
/// the rest of the app uses, so it survives restarts without a new backend.
class MzAuth extends GetxController {
  static const String kSessionKey = 'moyoung-session';
  static const String kAccountKey = 'moyoung-account';
  static const String kServerKey = 'moyoung-last-server';

  final RxBool signedIn = false.obs;
  final RxString account = ''.obs;
  final RxBool ready = false.obs;

  static MzAuth get instance => Get.isRegistered<MzAuth>()
      ? Get.find<MzAuth>()
      : Get.put(MzAuth(), permanent: true);

  void load() {
    try {
      signedIn.value =
          bind.mainGetLocalOption(key: kSessionKey) == 'Y' || _incomingOnly();
      account.value = bind.mainGetLocalOption(key: kAccountKey);
    } catch (_) {
      signedIn.value = _incomingOnly();
      account.value = '';
    }
    // 云端已登录（access_token 有效）时以账号名为准，地址簿才有意义。
    if (cloudSignedIn) {
      signedIn.value = true;
      if (cloudLabel.isNotEmpty) account.value = cloudLabel;
    }
    ready.value = true;
  }

  /// 是否已登录到账号服务器（地址簿 / 设备同步依赖它）。
  bool get cloudSignedIn {
    try {
      return gFFI.userModel.isLogin;
    } catch (_) {
      return false;
    }
  }

  /// 服务器返回的显示名，取不到时退回本地账号名。
  String get cloudLabel {
    try {
      return gFFI.userModel.displayNameOrUserName;
    } catch (_) {
      return '';
    }
  }

  /// 拉取账号下的地址簿（= 同账号其它设备列表）。
  Future<void> syncCloud() async {
    try {
      await UserModel.updateOtherModels();
    } catch (_) {}
  }

  bool _incomingOnly() {
    try {
      return bind.isIncomingOnly();
    } catch (_) {
      return false;
    }
  }

  Future<void> signIn(String name) async {
    account.value = name.trim().isEmpty ? '本地模式' : name.trim();
    signedIn.value = true;
    try {
      await bind.mainSetLocalOption(key: kSessionKey, value: 'Y');
      await bind.mainSetLocalOption(key: kAccountKey, value: account.value);
    } catch (_) {}
  }

  Future<void> signOut() async {
    signedIn.value = false;
    account.value = '';
    try {
      await bind.mainSetLocalOption(key: kSessionKey, value: 'N');
      await bind.mainSetLocalOption(key: kAccountKey, value: '');
    } catch (_) {}
    if (cloudSignedIn) {
      try {
        await gFFI.userModel.logOut();
      } catch (_) {
        try {
          await gFFI.userModel.reset(resetOther: true);
        } catch (_) {}
      }
    }
  }

  /// Persisted ID server so the login screen can pre-fill it.
  String get lastServer {
    try {
      final v = bind.mainGetLocalOption(key: kServerKey);
      if (v.isNotEmpty) return v;
      return bind.mainGetOptionSync(key: 'custom-rendezvous-server');
    } catch (_) {
      return '';
    }
  }

  /// 账号服务器已配置但尚未拿到 access_token 时，应重新走登录页。
  bool get needsCloudLogin {
    if (cloudSignedIn) return false;
    try {
      if (bind.isDisableAccount()) return false;
      return bind.mainGetOptionSync(key: 'api-server').trim().isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// 回到登录页（不清服务器配置；若已云端登录会先登出）。
  Future<void> reopenLogin() async {
    if (cloudSignedIn) await signOut();
    signedIn.value = false;
    account.value = '';
    try {
      await bind.mainSetLocalOption(key: kSessionKey, value: 'N');
      await bind.mainSetLocalOption(key: kAccountKey, value: '');
    } catch (_) {}
  }

  Future<void> saveServer(String server) async {
    try {
      await bind.mainSetLocalOption(key: kServerKey, value: server.trim());
    } catch (_) {}
  }
}
