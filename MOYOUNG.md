# MO YOUNG Desk (魔样) — local RustDesk fork

Product brand: **MO YOUNG** / **魔样**. Local-only customized fork of [rustdesk/rustdesk](https://github.com/rustdesk/rustdesk).

Branch: `moyoung-custom`  
Do **not** push this fork unless explicitly requested.

## This turn: force secure privacy (ToDesk-like)

Policy (default on; set option `force-secure-privacy=N` to disable):

1. When a **remote desktop** session authenticates on the controlled host, auto-enter privacy.
2. Prefer **Mode 2** (`privacy_mode_impl_virtual_display`) on Windows when installed + service running.
3. Then call **OS lock** (`LockWorkStation` / macOS lock sequence / Linux screensaver lock).
4. Local **Ctrl+P** escape in `src/privacy_mode/win_input.rs` is disabled while force-secure-privacy is on.
5. Controller (remote) input remains allowed via enigo / remote path.

### Key files

| File | Change |
|---|---|
| `libs/base/src/config/keys.rs` | `OPTION_FORCE_SECURE_PRIVACY` |
| `src/privacy_mode.rs` | Prefer Mode 2 default; helpers `is_force_secure_privacy_enabled` / `preferred_secure_privacy_impl` |
| `src/privacy_mode/win_input.rs` | Block local Ctrl+P when force mode on |
| `src/server/connection.rs` | Auto privacy + lock after remote auth |

### Platform notes

- **Windows**: Mode 2 + `LockWorkStation`. Requires installed service + virtual display/IDD for real Mode 2. **Must be built and tested on Windows** — this Mac cannot cross-compile/run those paths.
- **macOS**: Privacy blackout then `turn_off_before_lock` + lock (gamma vs secure desktop). Needs Accessibility / Screen Recording TCC.
- **Linux**: No privacy impl; OS lock only.
- **Mobile hosts**: out of scope (no privacy module).

## UI redesign (`moyoung-ui` branch)

- Brand tokens + logo: `flutter/lib/common/widgets/moyoung_brand.dart`, assets `moyoung_mark.*` / `moyoung_logo.png` / `moyoung_wordmark.png`
- Home / connect restyle: `desktop_home_page.dart`, `connection_page.dart`, `connection_page_title.dart`
- Login + in-app register (`/api/register` configurable via `register-api-path`): `login.dart`, `user_model.dart`
- Settings Account + force-secure-privacy toggle: `desktop_setting_page.dart`
- App display name set to `MO YOUNG` in `src/flutter_ffi.rs` when still default RustDesk

## Build prerequisites (macOS host)

Heavy; do not install casually:

- Rust toolchain (`rustup`, edition/rust-version ≥ 1.75)
- Flutter (matching RustDesk docs; typically 3.x)
- Xcode + CLT
- vcpkg + deps for scrap/codecs as per upstream README
- Submodule: `libs/hbb_common` (already initialized in this checkout)
