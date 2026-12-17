# 动物资产开发记录

独立分支从 development-v0129 的 d974f2c 开始。现有野猪使用原文件 assets/studies/v0129/boar.glb，SHA-256 为 d6f18652c44b91e5bd5f0e5449ccd433eb8202d6bb2bbbbcec69cdbda87ec26a。其分部件 Blender 工程在 art-source/v0129/modeled/boar.blend，纹理已打包。来源和授权记录见 docs/v0129/README.md。

野猪 LOD1 和 LOD2 由 Blender 4.3.2 使用脚本 scripts/art/animal_studies/boar_lod.py 从该 GLB 生成。原始网格包含 64,042 个三角面，LOD1 包含 32,021 个，LOD2 包含 12,808 个。LOD 的真实渲染效果和手机性能尚待检查。

原野猪 Godot 实景与棚拍图片位于 docs/v0129/screenshots/boar-*.png 和 docs/v0129/screenshots/v013-valley-boar.png。

原牛、野羊、狼、狗、野兔、河鱼仍待制作及质量验收。
