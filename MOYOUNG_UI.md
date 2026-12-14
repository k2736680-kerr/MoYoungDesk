# MO YOUNG Desk — UI 重构说明

本次把主界面从「RustDesk 原生 Material 界面 + 零散定制」整体换成为一套统一的设计系统，
并把产品范围收敛为 **登录 + 基础远控**。

## 结构

```
flutter/lib/moyoung/
├── mz_theme.dart      设计令牌（颜色/圆角/字号/阴影）+ 全局 ThemeData
├── mz_ui.dart         组件库（MzCard / MzPrimaryButton / MzField / MzPill / MzRailItem ...）
├── mz_native.dart     对 Rust 桥的安全访问（FFI 未就绪时不抛异常）
├── mz_auth.dart       本地登录态（选项存储，不依赖后端）
├── mz_login_page.dart 登录页（品牌视觉区 + 账号/密码 + 免登录进入）
├── mz_shell.dart      主窗口外壳（左侧导航栏 + 页面容器 + 登录守卫）
├── mz_home_view.dart  远控主页（本机设备卡 + 连接远程设备卡 + 最近连接）
└── mz_settings_view.dart 精简设置（安全 / 网络 / 外观 / 账号）
```

## 接入点

| 文件 | 改动 |
| --- | --- |
| `flutter/lib/main.dart` | `theme/darkTheme` 改为 `MzTheme.light/dark`；主窗口默认尺寸 1060×720 |
| `flutter/lib/desktop/pages/desktop_tab_page.dart` | 首页只有一个 `MzAppShell`，不再有多标签；`onAddSetting` 路由到外壳的设置页 |
| `flutter/lib/common.dart` | `ColorThemeExtension` 浅/深色调色板换成新系统色，弹窗、工具条、Toast 一并统一 |

## 功能取舍

保留：本机 ID / 一次性密码 / 刷新 / 复制、按 ID 连接、最近连接、密码与权限验证、
远程会话窗口、自建服务器配置、主题切换。

从主界面移除：通讯录与群组、文件传输、端口转发、终端、摄像头、聊天、安装/开机启动引导、
多标签页设置等入口（底层 Rust 能力未删除，需要时可以再接回）。

## 校验

```bash
cd flutter
flutter analyze            # 0 error
flutter test test/mz_ui_smoke_test.dart          # 3 个尺寸 × 3 个页面，无溢出/无异常
flutter test --update-goldens test/mz_golden_test.dart   # 输出 test/goldens/*.png 预览
```

> `test/goldens/*.png` 是用 Flutter 真实渲染管线（Skia + 系统中文字体）生成的界面预览，
> 不是手工稿；重新生成即可对比改动。
