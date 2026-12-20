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
