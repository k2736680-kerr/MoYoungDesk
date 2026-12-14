import 'package:get/get.dart';

import '../models/platform_model.dart';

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
    ready.value = true;
  }

  bool _incomingOnly() {
    try {
      return bind.isIncomingOnly();
    } catch (_) {
      return false;
    }
  }

  Future<void> signIn(String name) async {
    account.value = name.trim().isEmpty ? '魔样用户' : name.trim();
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

  Future<void> saveServer(String server) async {
    try {
      await bind.mainSetLocalOption(key: kServerKey, value: server.trim());
    } catch (_) {}
  }
}
