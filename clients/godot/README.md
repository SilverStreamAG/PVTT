# PVTT Godot 4 客户端 UI（鎏金微缩沙盘 · BG3 × HD-2D）

面向 **Godot 4.3+** 的 PVTT 主平台 UI 工程，内含 55 枚已切分去留白的透明底像素/手绘 UI 资产、统一黄铜黑曜主题、可交互三大核心界面、`GameState` 全局状态中心及数据驱动法术 VFX 管线。

## 快速运行
1. 在 **Godot 4.3+** 中导入 `clients/godot/project.godot`。
2. 按 **F5** 运行主场景 `scenes/pvtt_app.tscn`（默认进入**跑团主桌面**，左上角「大厅」可切换至**战役大厅**，按 **`C`** 键或点击魔法书/头像可随时翻开**双页魔法书角色卡**）。

## 目录结构
- `theme/pvtt_theme.tres` — 全局「鎏金微缩沙盘」主题资源（暖黑曜 `#12100E`、烟熏胡桃木 `#1B1815`、鎏金黄铜 `#D8A657`）。
- `scripts/pvtt_tokens.gd` — Autoload 设计 Token、StyleBox 工厂与 D&D 5r 掷骰/优势劣势引擎。
- `scripts/game_state.gd` — Autoload 全局状态中心（统一管理生态、先攻回合、动作经济、角色 HP/法术位与检定优劣势，驱动 HUD 与魔法书双向同步）。
- `scripts/spell_vfx_player.gd` + `shaders/vfx_palette_ramp.gdshader` — 数据驱动法术 VFX 播放器与 4 色阶调色板着色器（支持 8 个热键栏法术清单）。
- `scenes/pvtt_app.tscn` — 主应用入口，协调大厅 ↔ 跑团桌 ↔ 魔法书角色卡。
- `scenes/campaign_hall.tscn` — 战役书架大厅（顶栏导航 + 左侧像素工具栏 + 四生态 HD-2D 战役卡片）。
- `scenes/playtable_hud.tscn` — 跑团主桌面 HUD（四生态切换、顶部先攻条、左侧悬浮工具条、右侧可折叠战斗/掷骰日志、底部 BG3 战术热键栏、法术位宝石消耗与 `d4–d20` 多面骰盘）。
- `scenes/grimoire_sheet.tscn` — 翻开的精装魔法书角色卡（严格避开书脊中缝的左右双页排版 + 右侧 5 枚书签索引翻页 + 点击属性/豁免/技能直接向战斗日志掷骰）。
- `scenes/dice_so_nice_layer.tscn` — Dice So Nice 风格全屏透明 3D 物理掷骰叠加层（`scripts/dice_so_nice_layer.gd`、`dice_3d_body.gd`、`dice_polyhedra.gd`，含 d4–d20 物理多面体、4 套材质、碰撞音效与大成功/大失败粒子特效）。
- `assets/ui/` — 55 个独立透明底 PNG 资产（`frames/`、`nav/`、`combat/`、`dice/`、`badges/`、`portraits/`）。
- `assets/vfx/` — 3 套通用灰度母版与 8 个热键栏法术的清单及序列帧资源。
