# 原始人 V0.9 开发记录

开发分支 `development-v09`。基线为正式 V0.8.1 提交 `0f0ebe8`，安装的基础 APK 版本为 V0.8，V0.8.1 是签名资源更新。

## 第一阶段 · 源码审查与基准

- 核对过地图数据、相机、植被、生态、渲染、设置、Android 安装器、PCK、发行门禁与公开发行记录。
- 原相机移动会在 LOD 切换后重新生成刚丢弃的网格。视野变化还会重建整区植被和随机草丛副本。地表近景执行多层噪声、重复纹理采样及可选三向投影。极高档在同一距离内提交了大量叶片图元。
- 使用固定种子 128304、960×540 原生分辨率、相同 CC0 贴图与 Mesa llvmpipe 运行 `tests/v09_benchmark.gd`。原版地图加载 6.923 秒。近景移动路径的低、中、高、极高档分别为 3.61、2.22、0.68、0.34 FPS，平均图元 372769、728322、1460639、1944503。软件渲染计时和引擎进程帧时间有重叠，不能相加，也不能推算手机 FPS。
- 修改文件为 `tests/v09_benchmark.gd`。下一阶段解决重复生成、提交峰值、植被几何与后台负载。

## 第二阶段 · 地图流式加载

- 保留 64 个区块，由统一资源网格提供边缘高度。增加 LOD 距离滞回、相机静止短路、固定上限的资源缓存、后台植被批量缓冲和上传时间预算。水体改为后台生成的索引网格。后台暂停地图绘制和可暂停的工作，退出唤醒并回收线程。
- 修改 `src/map/world_stream.gd`、`stream_cache.gd`、`flora_instances.gd`、`map_page.gd`、`terrain_mesh.gd`、`strategy_camera.gd`。需要在等分辨率路线中复测图元、帧率与内存。

## 第三阶段 · 热状态与负载

- Android 10+ 读取 PowerManager 热状态，低 API 和未提供的读数显示不可用。高温分级限制帧率、阴影、远处生态和天气负载。系统刷新率仅作请求。动态分辨率须玩家开启。
- 修改 `android_bridge/PerformanceBridge.java`、`scripts/android/add-installer.sh`、`src/map/performance_policy.gd`、`src/ui/display_settings.gd`、`src/ui/settings_view.gd`。实际 Thermal API 行为需 Android 10+ 真机测试。

## 第四阶段 · 环境与美术

- 复查《人类黎明》官方截图中的浅缓谷底、山坡裸岩、非整齐树林、青灰水色及中性远景层次。原始几何、色值、材质和所有新增地图均独立制作。[官方参考画面](https://store.steampowered.com/app/858810/Dawn_of_Man/)
- 保留上一版的 CC0 Grass001、Ground037、Rock030，哈希由原下载脚本锁定。降低地表采样和高频扰动，地表近远渐隐，水面使用低成本流动梯度。原创枝叶纹理、针叶纹理、变化贴图、水面梯度由 `scripts/map/make_material_masks.py` 生成。树干及分枝使用原创网格，树冠分档使用枝叶遮罩。
- 修改 `src/map/shaders`、`src/map/nature_meshes.gd`、`src/map/terrain_mesh.gd`、`src/map/ecosystem.gd`、`assets/terrain/v09`。加入圆形不规则外圈、天气混合曲线和四季调色。通过图形测试后核对远景、近景及枝叶轮廓。

## 第五阶段 · 地图目录与选图

- 独立配置河谷平原、森林河流、山间湖泊、双河交汇、高山峡谷、寒冷北境的地形、种子、植被及气候。加入汇流支河与北境较长冬季。六张缩略图从真实高程、水深、坡度和树木位置离线生成。预选只加载缩略图，确认后生成 3D。
- 修改 `map_catalog.gd`、`map_config.gd`、`world_data.gd`、`map_thumbnail.gd`、`map_selection.gd`、`menu.gd`、`scripts/map/build_thumbnails.gd`。新的地图继续入口存放在独立文件，保留旧存档原字节与旧提示。

## 第六阶段 · 性能统计与设置

- 窗口提供帧时间、滑动帧率统计、1% Low、阶段/天气/季节/画质平均值、地图图元、绘制调用、可取的 PSS 和热状态。原生分辨率为默认，30/60/90/120 为上限。
- 修改 `src/map/frame_stats.gd`、`map_page.gd`、`src/ui/display_settings.gd`、`settings_view.gd`。本阶段需要完成政策及旧设置持久化回归。

## 第七至第十阶段 · 更新、测试、发布

按顺序执行公开更新和签名兼容验证、完整功能与图形性能测试、发布阻塞问题修复及正式构建。实测记录追加于下方。手机目标仅以同一部实体手机的 30 分钟记录为准。
