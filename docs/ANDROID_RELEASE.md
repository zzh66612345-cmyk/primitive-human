# Android 自动发布

工作流从 `main` 的提交打包。推送 `V0.1` 这样的版本标签会触发发布，也可以在 GitHub 的 **Actions → Android APK 发布 → Run workflow** 中选 `main` 并填写版本号。手动发布时，如果标签尚不存在，工作流会把标签建在本次构建的提交上。有同名标签时，打包的游戏内容必须与标签一致。修复发布脚本后可以从 `main` 重试同一版本，标签继续指向原游戏提交。

工作流安装与项目匹配的 Godot 4.7.2 和 Android Build-Tools 36.0.0，使用发行密钥签名。它在 Releases 中生成更新说明、上传 APK，先验证草稿中的附件，再发布并重新下载验签。发布标题和 APK 展示名分别为 `原始人(V0.1)` 和 `原始人(V0.1).apk`。发布摘要记录 APK 校验值与 GitHub 实际存储名。

## 首次配置发行密钥

使用有仓库设置权限的 GitHub 账户。在可信电脑上，若已有为本项目确定的长期 PKCS12 签名库，请继续使用原件，私钥别名设为 `primitive-human`。首次发行时可以在仓库之外新建一份：

```sh
keytool -genkeypair -keystore primitive-human-release.p12 -storetype PKCS12 \
  -alias primitive-human -keyalg RSA -keysize 4096 -validity 10950 \
  -dname 'CN=Primitive Human Android'
```

按提示设置强密码。把密钥库及密码分别备份在安全位置，供以后恢复。送入 GitHub 的 Base64 是密钥库的编码，保密等级与原文件相同。

在 [仓库的 Actions Secrets 设置](https://github.com/zzh66612345-cmyk/primitive-human/settings/secrets/actions) 添加四个 **Repository secrets**：

| 名称 | 值 |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | 整个 PKCS12 文件的 Base64 内容。可用 `openssl base64 -A -in primitive-human-release.p12` 生成 |
| `ANDROID_KEYSTORE_PASSWORD` | PKCS12 文件的密码 |
| `ANDROID_KEY_ALIAS` | 私钥别名，当前为 `primitive-human` |
| `ANDROID_KEY_PASSWORD` | 私钥密码，当前与 PKCS12 文件的密码相同 |

工作流从签名库导出公开证书并计算 SHA-256 指纹。后续发布会下载上一发行版本，校验其 APK 签名与当前证书一致。请保留原签名库和应用包名，以支持覆盖安装。此前的调试 APK 使用调试证书，安装首个正式签名版本时无法直接覆盖它。

## 版本与权限

发布版本使用 `V<主版本>.<次版本>`，次版本为 0 至 9999。Android `versionCode` 等于 `主版本 × 10000 + 次版本`，例如 V0.1、V0.2、V1.0 分别对应 1、2、10000。工作流会拒绝低于或等于其他已发布版本的版本号，且同版本的已发布文件只做验证。发布版本只写入本次临时构建目录。

工作流通过内置 `GITHUB_TOKEN` 和 `contents: write` 创建版本标签或 GitHub Release。仓库设置需允许 Actions 执行，若组织规则或标签保护拒绝创建标签，可以用有权限的账号为 `main` 上目标提交推送标签。密钥配置错误时，修正仓库 Secrets 后可在失败的运行中点击 **Re-run jobs**。

## V0.2 更新渠道

私有仓库继续发布正式 APK。独立的公开仓库 `zzh66612345-cmyk/primitive-human-updates` 仅保存发布文件和签名后的 `update.json`。在私有仓库 Actions Secrets 中添加 `UPDATE_DISTRIBUTION_TOKEN`，令牌仅需对公开仓库有 Contents 读写权限。公开仓库需要一个默认分支，可用空白 README 初始化。应用通过 HTTPS 匿名读取公开仓库，令牌只在发布步骤使用。

- 发布 `V0.2`、`V0.3` 等基础版本时，工作流生成已签名 APK，校验上一正式版证书，再镜像到公开仓库。下载后可通过安卓系统安装器覆盖安装，保留私有存档和设置。设备可能要求用户允许应用安装来源，然后在系统界面确认。
- 发布 `V0.2.1` 等资源版本时，工作流检查相对于 `V0.2` 的变更范围，仅打包菜单及其资源。应用只在基础 APK 对应时接受 PCK，并使用公开渠道的基础 APK 作为跨版本更新选项。引擎、启动和更新组件、安卓权限或桥接等变更要提高基础版本号，重新构建 APK。
- `update.json` 外层包含 Base64 编码的载荷和 RSA-SHA256 签名。载荷包含版本、更新类型、说明、下载地址、文件大小、SHA-256、应用包名和最低兼容版本。APK 发行证书的 RSA 公钥随应用发布，私钥保留在现有 PKCS12 Secrets 中。
- PCK 只在下次启动挂载。试运行状态先持久化，菜单正常出现后才提交为有效版本。试运行中断时使用上一已确认版本；已确认包损坏时恢复为 APK 自带资源。
- 发布后通过公开 HTTPS 重新下载并比对文件。未配置公开仓库令牌时，APK 仍可在私有仓库发布。配置后在 `main` 重跑同版本可补发布公开文件。

首次本地导出支持安装更新的 APK 时，先安装 Android SDK Platform 36 和 JDK 21。Godot 导出未签名文件后运行 `scripts/android/add-installer.sh`，再使用正式密钥签名。该脚本编译应用内的安卓包检查与系统安装调用，并为重新签名对齐 APK。
