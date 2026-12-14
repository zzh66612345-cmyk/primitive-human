# 版本管理

- 代码保存在 `zzh66612345-cmyk/primitive-human`，主分支为 `main`。
- Godot 的 `application/config/version` 是显示版本的来源，当前为 `V0.1`。Android 导出继承该设置作为 `versionName`。
- Android 的 `versionCode` 单独保存在 `export_presets.cfg`，初始值为 `1`。每次分发需要覆盖安装的新版本时提高该整数，已有安装通过相同包名和签名识别升级。
- 每个版本更新 [CHANGELOG.md](../CHANGELOG.md)，并在 [PROGRESS.md](PROGRESS.md) 记录交付范围与验证结果。
- 提交工程配置、资源及 Godot 的 `.uid`、`.import` 元数据。调试密钥、编辑器缓存与 APK 保留在本地。

GitHub Releases 通过标签统一生成版本号，详见 [Android 自动发布](ANDROID_RELEASE.md)。本地编辑器的导出配置用于开发构建。

从 V0.2 开始，`V0.2.1` 等末尾追加数字的版本为同一基础 APK 的资源版本，沿用基础版本的安卓 `versionCode`。需要改动引擎、启动入口、更新器、权限或安卓组件时，使用 `V0.3` 等新的基础版本号并发布 APK。

V0.2.1 同时提供 PCK 和用于修复线上更新地址的正式 APK，修复版 `versionCode` 固定为 3。为确保之后继续递增，从 V0.3 起的基础 APK 计算结果额外加 1。PCK 沿用兼容基础版本的资源编号，无需安装 APK。

V0.2.1-r2 保留用户可见版本 V0.2.1，使用新的发行标签和安卓内部版本号 4。V0.3 及后续基础 APK 在原基础编号上加 2。V0.2.2 是同基础版本的 PCK 测试发行；挂载它不会改变安卓内部版本号。
