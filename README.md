# 原始人

《原始人》是一款面向安卓手机的横屏游戏。V0.9 可选择六张 2×2 公里自然地图，保留四季、天气、十二类自然物种、运行日志和应用内更新。

## 工程结构

```text
project.godot          Godot 工程、横屏、渲染和语言设置
export_presets.cfg     Android APK 导出配置
src/app/               启动场景和应用初始化
src/map/               地图生成、地形水系、相机、分块及画质
assets/app-icon.png    Android 启动图标
assets/fonts/          简体中文标题字体及其许可
docs/                  版本管理和开发进度
CHANGELOG.md           版本变更记录
```

应用入口保存在 `src/app/`。后续新增模块可按功能将场景和脚本放在 `src/` 下对应的目录，共用资源放在 `assets/`，资源和代码的引用使用 Godot 的 `res://` 路径。

## 本地构建

1. 安装 Godot 4.7.2 和同版本的官方导出模板。
2. 安装 OpenJDK 21 和 Android SDK 的 Platform-Tools、Build-Tools 36.0.0。在 Godot 的「编辑器设置 → 导出 → Android」中设置 Java SDK Path 和 Android SDK Path。
3. 在仓库根目录执行以下命令。Godot 会使用本机的调试密钥签名，生成可安装的调试 APK。

```sh
godot --headless --editor --import
godot --headless --quit-after 10
mkdir -p build
godot --headless --export-debug Android build/primitive-human-v0.9.apk
```

APK 使用包名 `com.zzh66612345.primitivehuman`，支持 ARM64 和 ARMv7，要求 Android 7.0（API 24）或以上，目标 API 为 36。可用 `adb install -r build/primitive-human-v0.9.apk` 安装到已连接且启用 USB 调试的兼容设备。

- [版本管理](docs/VERSIONING.md)
- [开发进度](docs/PROGRESS.md)
- [版本变更](CHANGELOG.md)
- [Android 自动发布](docs/ANDROID_RELEASE.md)

标题字体为 Noto Sans CJK SC 的三字子集 `PrimitiveHumanTitle.otf`，按 [SIL Open Font License 1.1](assets/fonts/OFL.txt) 分发。新增文案时应补充所需字形。

- [设置与诊断接口](docs/SETTINGS_AND_LOGS.md)

- [V0.3 地图架构与验收](docs/MAP_V03.md)

- [V0.9 开发与图形性能](docs/V09_DEVELOPMENT.md)
- [V0.9 安卓真机验收](docs/V09_ANDROID_QA.md)
