# MO YOUNG Desk (魔样) — local RustDesk fork

Product brand: **MO YOUNG** / **魔样**. Local-only customized fork of [rustdesk/rustdesk](https://github.com/rustdesk/rustdesk).

Do **not** push this fork unless explicitly requested.

## Scenario privacy policy (default on)

Options: `force-secure-privacy` (master, default on), `privacy-policy=scenario` (default), `scenario-idle-secs` (default 180).

1. **Host attended** (unlocked + recent input): local prompt「X 请求控制」→ **共享** (default, same screen, both control, no blackout) or **隐私**. Persistent bar「正在被远程控制」+「结束会话」. Controller cannot force privacy; a privacy request needs local **允许**.
2. **Host unattended** (locked / idle / prelogin / permanent-password path): auto privacy — Windows Mode 2 blackout (fallback Mode 1), macOS blackout, then OS lock (`LockWorkStation` / `CGSession -suspend`). Unhook input before lock on Windows; `turn_off_before_lock` on macOS. On disconnect: restore displays, leave host locked.
3. **During privacy**: all local keyboard/mouse blocked; **Ctrl+P removed** (`win_input.rs`). Only exit is OS password unlock.
4. **After OS unlock during privacy**: do **not** drop remote. Auto switch to Shared, restore displays, show control bar, notify controller「主机已返回，已切换为共享模式」.

### Key files

| File | Change |
|---|---|
| `libs/base/src/config/keys.rs` | `OPTION_PRIVACY_POLICY`, `OPTION_SCENARIO_IDLE_SECS` |
| `src/privacy_mode.rs` | scenario helpers, `host_is_unattended`, unhook-before-lock |
| `src/privacy_mode/win_input.rs` | block all local keys; no Ctrl+P |
| `src/server/connection.rs` | scenario policy + unlock→Shared |
| `src/ipc.rs` / `ui_cm_interface.rs` | `ScenarioUi` + client fields |
| Flutter CM / settings | Chinese prompt, control bar, policy toggle |

### Platform notes

- **Windows**: Mode 2 needs installed service + IDD. Build/test on Windows host.
- **macOS**: blackout then `turn_off_before_lock` + lock.
- **Linux**: lock-only when no privacy impl.
