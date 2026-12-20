# V0.13.12 动画素材与进度

状态：开发中；未接入正式人物，未通过画面验收，未发布。

## 来源与许可

- KinemIQ Free Game Animations v1.0：<https://github.com/Kinemiq/free-game-animations/releases/tag/v1.0>。
- 下载：`KinemIQ_Free_Animations_CC0_GLB.zip`；上游将动作标为 CC0 1.0，并说明动作源自 Quaternius Universal Animation Library，由 KinemIQ 重定向和导出。授权原文见 `assets/animations/kinemiq/LICENSE-CC0.txt`。
- Quaternius Universal Animation Library：<https://quaternius.com/packs/universalanimationlibrary.html>；页面声明 CC0，可用于商业项目。
- 本目录保存所选原始动作及 SHA-256 清单，未修改动作文件。

## 适配现状

V0.13.11 人物使用运行时生成的 39 骨骼，素材使用 66 节点骨架；动作 GLB 不包含蒙皮网格。二者的骨骼名称、层次和静止坐标系不同，不能直接替换。需对齐参考姿态、重定向及检查六类人物的真实画面。

已有片段包括站立、行走、跑步、携带行走、蹲姿、坐下、坐姿、起身和桌面拾取。桌面拾取不能直接视为地面拾取；转身、地面拾取、放下和物品握持仍需制作或适配并验证。

`tests/v01312_animation_assets_smoke.gd` 用 Godot 的 GLTFDocument 实际解析所选片段并检查动画轨道。通过解析不代表重定向、动作质量、游戏集成或手机性能通过。

## 待完成

- 根据参考人偶绑定姿态重定向至现有人物；保留现有六类人物外观。
- 实现状态切换、地面拾取、搬运、放下与寻路衔接；逐项检查正常游戏视角。
- 回归现有功能、制作兼容增量更新、完成 Actions 发布门禁。
- 安卓真机帧率与发热尚未测试，不得以云端结果替代。

## 当前重定向样板

已保存 KinemIQ 参考人偶与实验性离线烘焙脚本 `scripts/animation/bake_kinemiq.gd`。脚本依据参考人偶绑定姿态，将来源的 17 个主要关节旋转采样为 Godot `AnimationLibrary`，并处理坐标方向。产物 `retarget_prototype.tres` 只包含原地旋转，尚未实现完整根节点位移、自动脚底贴地或衣物适配，不能用于正式人物。

`tests/v01312_retarget_library_smoke.gd` 检查六种人物可加载、播放九个片段，以及骨骼名称和旋转数据；该测试不评判美术或性能。`tests/v01312_retarget_map_preview.gd` 在真实河谷地图中渲染行走样板，已发现脚底高度和裙摆问题，正在验证贴地修正。`walk-prototype-ungrounded.png` 为未加贴地修正的试验截图，不是验收结果。

后续试验在预览脚本中复用了现有脚底高度计算和轻量裙摆骨骼引导；`walk-prototype-grounded.png` 展示其中一帧。此修正只存在于预览脚本，尚未接入游戏，连续动作及其他人物仍需验收。

`walk-prototype-in-place.mp4` 是河谷地图中的 40 帧原地试播，包含实验性贴地和裙摆引导；它没有角色位移或游戏状态切换，不能证明正常行走、避障或性能通过。当前片段仍需检查脚步和上身的自然度，以及所有动作、年龄和性别的适配。

`walk-prototype-travel.mp4` 在河谷地图让试验人物沿朝向按现有步幅移动一个周期；这不是接入寻路后的真实游戏循环，也未验证脚步锁定。样板中步态与手臂协调仍需实景检验，未达到发布验收。

## 营地行走试接

普通行走已在开发分支试接 `CC0Motion`，以 Godot `AnimationPlayer` 播放重定向动作，并与现有行走权重、脚底贴地及简化裙摆引导衔接。`tests/v01312_walk_integration.gd` 检查六类人物的动作确实应用；营地基本功能、寻路及运输状态回归已运行。

当前携带行走素材与木材发生重叠，已停用该素材并保留 V0.13.11 搬运动作；拾取、放下、坐起等尚未用新动画接入。行走试接需真实场景录像及性能比较；不得据此发布。

`walk-live-trial.mp4` 为营地自动寻路人物在真实河谷地图中的行走试接录像。六类人物的轨道应用检查、营地基本功能与寻路状态测试通过，但画面仍有不自然的关节姿态；搬运动画试接发现与木材重叠，已回退到旧版搬运动作。当前开发分支的普通行走仍属试验，不得作为发布验收通过。尚未测试安卓性能或游戏内增量更新。

两种坐标转换均已在地图中对比，未经旋转的方案仍有明显腿部姿态问题，见 `walk-noalign-trial.png`；目前不能选为正式方案。为保护现有行为，试接行走现仅在环境变量 `PRIMITIVE_CC0_TRIAL=1` 时启用，普通启动仍使用 V0.13.11 动作。正式接入前必须移除试验门控并完成所需验收。

另存的 `bake_hinge_experiment.gd` 和 `retarget_hinge_experiment.tres` 尝试把腿部转换限制为简单关节弯曲，`walk-hinge-trial.png` 是真实地图中的静态试验图。它尚未完成连续动作、物品交互或性能验收，不是正式动作。

约束方案现用于显式开启的营地行走试验；六类人物动画应用、营地基本行为、物品接触与寻路状态回归通过。连续地图画面及性能尚待验证，携带等其他动作仍使用旧实现。

`walk-hinge-live-trial.mp4` 是开启 `PRIMITIVE_CC0_TRIAL=1` 后，现有营地人物按实际寻路自主行走的 48 帧真实地图录像。该短片只覆盖一次行走样本，不能证明所有动作、所有人物或设备性能合格。携带动画的单独试接仍未通过握持基本检查，已撤回并继续使用原实现。

坐下与起身片段已建立仅供开发的试接，需同时设置 `PRIMITIVE_CC0_TRIAL=1`、`PRIMITIVE_CC0_SEAT_TRIAL=1`。正常启动不启用。普通与试验模式的营地基础测试通过，但实际场景画面、坐姿接触与动作连续性尚未验收。
