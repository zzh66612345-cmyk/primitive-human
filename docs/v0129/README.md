# 《原始人》三个成年建模样板

本次工作从 V0.12.8 开始，在 `development-v0129` 上保留原来的三份样板，并在正式 V0.13 的地图和人物代码上复测。样板通过单独的 Godot 评审脚本加载。进入第二阶段需要项目负责人确认美术效果。

## 查看画面与下载

Godot 4.7.2 兼容渲染器实拍，原始截图为 1280 × 720。棚拍使用固定灯光。河谷实景使用种子 128304、游戏自身地形、植被及光照。

| 样板 | 正面 | 背面 | 侧面 | 近景 | 中景 | 远景 |
| --- | --- | --- | --- | --- | --- | --- |
| 成年男性 | [正](screenshots/male-front.png) | [背](screenshots/male-back.png) | [侧](screenshots/male-side.png) | [近](screenshots/male-near.png) | [中](screenshots/male-medium.png) | [远](screenshots/male-far.png) |
| 成年女性 | [正](screenshots/female-front.png) | [背](screenshots/female-back.png) | [侧](screenshots/female-side.png) | [近](screenshots/female-near.png) | [中](screenshots/female-medium.png) | [远](screenshots/female-far.png) |
| 成年野猪 | [正](screenshots/boar-front.png) | [背](screenshots/boar-back.png) | [侧](screenshots/boar-side.png) | [近](screenshots/boar-near.png) | [中](screenshots/boar-medium.png) | [远](screenshots/boar-far.png) |

- V0.13 河谷平原实景 [同框](screenshots/v013-valley-group.png) · [男性](screenshots/v013-valley-male.png) · [女性](screenshots/v013-valley-female.png) · [野猪](screenshots/v013-valley-boar.png) · [策略视角](screenshots/v013-valley-strategy.png)。
- V0.12.8 对照 [同框](screenshots/valley-group.jpg) · [男性](screenshots/valley-male.jpg) · [女性](screenshots/valley-female.jpg) · [野猪](screenshots/valley-boar.jpg) · [策略视角](screenshots/valley-strategy.jpg)。
- Blender 4.3.2 工程内嵌纹理。打开 `Editable model parts` 可编辑独立部件，`Rig landmarks` 中有按当前姿态定位的参考点，默认隐藏。 [男性工程](../../art-source/v0129/modeled/male.blend) · [女性工程](../../art-source/v0129/modeled/female.blend) · [野猪工程](../../art-source/v0129/modeled/boar.blend)。
- Godot 使用内嵌 UV、颜色纹理、顶点染色和 PBR 粗糙度的 GLB。 [男性 GLB](../../assets/studies/v0129/male.glb) · [女性 GLB](../../assets/studies/v0129/female.glb) · [野猪 GLB](../../assets/studies/v0129/boar.glb)。

## 模型制作和来源

- 成年男性与女性沿用 1.72 米及 1.60 米人体标称高度。基于 MakeHuman hm08 连贯人体网格调整身形和姿态，服装有实体厚度、搭接的兽皮裁片、缝线与褶皱。毛发采用细束网格，女性加入侧编发。底网格和体型数据为 CC0。 [MakeHuman 底模](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/3dobjs/base.obj) · [MPFB2 体型数据和授权](https://github.com/makehumancommunity/mpfb2/tree/232321450cb8f1090efb30dd70465c6749dc94d6)。
- 肤色贴图使用 Toigo 的自然晒黑系列，来自 MakeHuman 的 CC0 皮肤包。分发版本经尺寸转换，UV 对应 hm08。 [女性贴图库](https://static.makehumancommunity.org/assets/assetpacks/skins01.html) · [男性贴图库](https://static.makehumancommunity.org/assets/assetpacks/skins02.html) · [CC0 条款](../../art-source/v0129/CC0-1.0.txt)。
- 野猪身长约 1.81 米，含鬃毛高度约 1.07 米。原创的肩背、四肢和长吻先融合再简化，补充夹趾蹄、獠牙、眼睑和背鬃。兽皮、毛发纹理和虹膜由项目脚本生成。官方《人类黎明》画面用于尺度、配色与策略视角参考。 [官方实机画面](https://store.steampowered.com/app/858810/Dawn_of_Man/)。
- Godot 运行时使用同类 MultiMesh 实例、材质共享、贴图 Mipmap 以及基于屏幕尺寸的索引缓冲 LOD。棚拍所示近景到远景可见图元数为男性 137,942 降至 23,874，女性 133,755 降至 35,382，野猪 64,044 降至 31,318。这里统计的是该棚拍中整个可见场景的图元数，无真机帧率结论。 [实测日志](validation/render.log)。

## 验证与未完成事项

- 三份 Blender 工程均重新载入并检查部件、顶点染色、UV、内嵌纹理、参考点和面数。使用仓库所附输入离线重建的三个 GLB 与已提交文件逐字节一致。三份 GLB 通过 Godot 的尺寸、索引、材质、贴图和实例化测试。双向缩放共拍摄 75 帧，全程测得样板投影像素。V0.13 的既有人物骨骼测试通过。 [Blender 检查](validation/blend-parts.log) · [Godot 网格](validation/v0129_mesh_smoke.log) · [双向缩放](validation/zoom.log) · [既有骨骼](validation/v013_human_rig_smoke.log)。
- V0.12.8 基线使用真实正式 APK 资源和经过旧正式清单校验的资源包，测试样板增量 PCK 共 14,700,664 字节。只含三个新增 GLB 和测试用版本元数据。挂载后三个文件逐一核对 SHA-256。既有签名补丁链及损坏回滚测试通过。本次为本地技术试验。 [挂载日志](validation/overlay.log) · [回滚日志](validation/patch-chain.log)。
- 样板是静态网格。贴图以纹理、顶点染色和粗糙度为主，暂无独立法线贴图。近景中的眼眉、发束、鬃毛末梢和衣料折痕仍有样板感，需按美术意见决定优先调整的区域。三个样板的骨骼蒙皮、动画和 Android 真机帧率仍待验证。

## 接手方式

使用 Blender 4.3.2，安装了 NumPy 的后台 Python。以下命令从仓库根目录将随附输入复制到临时目录，输出候选 GLB 到另一个目录，便于和已提交模型比较。将 `--glb-dir` 改为 `--blend-dir` 可重建分部件工程。

```bash
review_dir=$(mktemp -d)
mkdir -p "$review_dir/input"
cp art-source/v0129/{geometry,textures}/* "$review_dir/input/"
blender --background --factory-startup -t 2 --python-exit-code 1 \
  --python scripts/art/v0129/sculpt.py -- "$review_dir/input" --glb-dir "$review_dir/GLB"
```

Godot 预览用 `tests/v0129_studio.gd`、`tests/v0129_valley.gd`。先恢复正式地图素材并导入工程，设置 `PRIMITIVE_MAP_CAPTURE` 为空的截图输出目录，给河谷脚本设置 `PRIMITIVE_ART_CANDIDATE=1`，以带图形的 Godot 运行。工作室固定为 1280 × 720，可用图形桌面或 Xvfb。
