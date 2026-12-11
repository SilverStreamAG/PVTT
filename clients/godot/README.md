# PVTT Godot 4 客户端（鎏金微缩沙盘 · BG3 × HD-2D + D&D 5r 引擎）

面向 **Godot 4.3+** 的 PVTT 主平台客户端工程，集成 BG3 × HD-2D 鎏金微缩沙盘 UI、交互式 5ft 战术战棋视口、Dice So Nice 3D 物理骰盘、数据驱动法术 VFX 管线，以及完整的 **D&D 2024（5r / SRD 5.2）战斗规则内核与结构化图鉴**。

## 快速运行
1. 在 **Godot 4.3+** 中导入 `clients/godot/project.godot`。
2. 按 **F5** 运行主场景 `scenes/pvtt_app.tscn`（默认进入**跑团主桌面**，左上角「大厅」可切换至**战役大厅**，按 **`C`** 键或点击魔法书/头像可随时翻开**双页魔法书角色卡**）。
3. 桌面上可左键选中/移动 5ft 战棋 Token、**Shift+左键** 开关门、通过顶栏「载入v4」导入 HD-2D 地编导出的 `v4` JSON，或点击热键栏法术在网格中瞄准释放 AoE 与 VFX。

## 目录结构
- `data/rules_5r/` — SRD 5.2 全量 JSON 图鉴（336 法术、331 怪物、12 职业、12 子职、110 特性、9 物种、16 背景、48 专长、38 武器、13 护甲、`i18n_zh.json` 中文词库）。
- `data/characters/` — 18 张预设 5r 角色卡（含全 12 职业 Lv.10、Lv.3 战士/法师、哥布林与兼职圣术士）。
- `scripts/autoload/` — 8 大无头 5r 战斗核心 Autoload：`dice_engine.gd`、`compendium_5r.gd`、`rules_5r.gd`、`effect_manager.gd`、`reaction_manager.gd`、`spell_engine_5r.gd`、`combat_workflow_cpr.gd`、`action_bus.gd`。
- `scripts/world/` — P2 战术战棋地图运行时：`map_v4_loader.gd`（`dnd5r-bg3-hd2d-godot4-v4` 解析与 LOS/元素地表）、`pvtt_tactical_token.gd`（鎏金圆章 Token）、`pvtt_tactical_map.gd`（5ft 网格、移动/测距/迷雾/AoE 瞄准）。
- `scripts/models/character_data.gd` — D&D 5r 角色数据模型与 JSON 序列化。
- `scripts/rules/` — 7 个专项规则模块（空间/LOS/掩护、Boss 机制、职业机制、召唤/变身、1–20 级建卡升级、战场存档）。
- `scripts/game_state.gd` — Autoload 全局状态与桥接层，连接 `ActionBus` / `Compendium5r` 与 PVTT UI / `SpellVFXPlayer`。
- `scripts/pvtt_tokens.gd` — Autoload 设计 Token、StyleBox 工厂与掷骰事件总线。
- `scripts/spell_vfx_player.gd` + `shaders/vfx_palette_ramp.gdshader` — 数据驱动法术 VFX 播放器与 4 色阶调色板着色器（8 个热键栏法术清单）。
- `scenes/` — `pvtt_app.tscn`、`campaign_hall.tscn`、`playtable_hud.tscn`、`grimoire_sheet.tscn`、`dice_so_nice_layer.tscn`。
- `tests/` — 5 套无头 5r 核心规则回归测试脚本。
- `assets/ui/` & `assets/vfx/` — 55 枚透明底像素 UI 资产、3 套通用法术灰度母版与 8 个法术序列帧资源。
