# 版本管理

- 代码保存在 `zzh66612345-cmyk/primitive-human`，主分支为 `main`。
- Godot 的 `application/config/version` 是显示版本的来源，当前为 `V0.1`。Android 导出继承该设置作为 `versionName`。
- Android 的 `versionCode` 单独保存在 `export_presets.cfg`，初始值为 `1`。每次分发需要覆盖安装的新版本时提高该整数，已有安装通过相同包名和签名识别升级。
- 每个版本更新 [CHANGELOG.md](../CHANGELOG.md)，并在 [PROGRESS.md](PROGRESS.md) 记录交付范围与验证结果。
- 提交工程配置、资源及 Godot 的 `.uid`、`.import` 元数据。调试密钥、编辑器缓存与 APK 保留在本地。

GitHub Releases 通过标签统一生成版本号，详见 [Android 自动发布](ANDROID_RELEASE.md)。本地编辑器的导出配置用于开发构建。
