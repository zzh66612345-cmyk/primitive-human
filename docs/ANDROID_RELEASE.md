# Android 自动发布

工作流从 `main` 的提交打包。推送 `V0.1` 这样的版本标签会触发发布，也可以在 GitHub 的 **Actions → Android APK 发布 → Run workflow** 中选 `main` 并填写版本号。手动发布时，如果标签尚不存在，工作流会把标签建在本次构建的提交上。有同名标签时，提交必须一致。

工作流安装与项目匹配的 Godot 4.7.2 和 Android Build-Tools 36.0.0，使用发行密钥签名。它在 Releases 中生成更新说明、上传 APK，先验证草稿中的附件，再发布并重新下载验签。发布标题和 APK 展示名分别为 `原始人(V0.1)` 和 `原始人(V0.1).apk`。发布摘要记录 APK 校验值与 GitHub 实际存储名。

## 首次配置发行密钥

使用有仓库设置权限的 GitHub 账户。在可信电脑上，若已有为本项目确定的长期 PKCS12 签名库，请继续使用原件，私钥别名设为 `primitive-human`。首次发行时可以在仓库之外新建一份：

```sh
keytool -genkeypair -keystore primitive-human-release.p12 -storetype PKCS12 \
  -alias primitive-human -keyalg RSA -keysize 4096 -validity 10950 \
  -dname 'CN=Primitive Human Android'
```

按提示设置强密码。把密钥库及密码分别备份在安全位置，供以后恢复。送入 GitHub 的 Base64 是密钥库的编码，保密等级与原文件相同。

在 [仓库的 Actions Secrets 设置](https://github.com/zzh66612345-cmyk/primitive-human/settings/secrets/actions) 添加两个 **Repository secrets**：

| 名称 | 值 |
|---|---|
| `ANDROID_SIGNING_KEYSTORE_BASE64` | 整个 PKCS12 文件的 Base64 内容。可用 `openssl base64 -A -in primitive-human-release.p12` 生成 |
| `ANDROID_SIGNING_PASSWORD` | PKCS12 文件的密码 |

用下面的命令获取公开的证书指纹：

```sh
keytool -exportcert -keystore primitive-human-release.p12 -storetype PKCS12 \
  -alias primitive-human | openssl dgst -sha256
```

在同一设置页的 **Variables** 标签中新建 Repository variable `ANDROID_SIGNING_CERT_SHA256`，填入输出末尾的 64 位十六进制值。后续版本使用同一个签名证书、指纹和应用包名；此前的调试 APK 使用调试证书，安装首个正式签名版本时无法直接覆盖它。

## 版本与权限

发布版本使用 `V<主版本>.<次版本>`，次版本为 0 至 9999。Android `versionCode` 等于 `主版本 × 10000 + 次版本`，例如 V0.1、V0.2、V1.0 分别对应 1、2、10000。工作流会拒绝低于或等于其他已发布版本的版本号，且同版本的已发布文件只做验证。发布版本只写入本次临时构建目录。

工作流通过内置 `GITHUB_TOKEN` 和 `contents: write` 创建版本标签或 GitHub Release。仓库设置需允许 Actions 执行，若组织规则或标签保护拒绝创建标签，可以用有权限的账号为 `main` 上目标提交推送标签。密钥配置错误时，修正仓库 Secrets 后可在失败的运行中点击 **Re-run jobs**。
