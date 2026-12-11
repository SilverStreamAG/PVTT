# PVTT 项目状态与多窗口交接看板

> 最后更新：2026-12-11  
> 当前基线：`main` 分支（已合入 Godot 4 UI 客户端、55 项像素 UI 资产、Dice So Nice 3D 物理掷骰系统、数据驱动法术 VFX 管线、`GameState` 桥接层、完整 **D&D 5r / SRD 5.2 战斗规则内核与图鉴**，以及 **P2 交互式 HD-2D 5ft 战术战棋视口与 `v4` 地图解析器**）

## 1. 模块进度总览

| 模块路径 | 状态 | 说明 |
| --- | --- | --- |
| `modules/hd2d-map-toolkit/` | ✅ 稳定基线 | BG3 风格 HD-2D 像素战术地编工具已完成四生态与全套模块化建筑组件，恢复至四坡斜屋顶稳定版 |
| `clients/godot/data/rules_5r/` + `data/characters/` | ✅ 全量入库 | SRD 5.2 全量结构化 JSON 图鉴（336 法术、331 怪物、12 职业/12 子职/110 特性、9 物种、16 背景、48 专长、38 武器、13 护甲、完整中文词库）+ 18 张预设角色卡 |
| `clients/godot/scripts/autoload/` + `scripts/rules/` + `scripts/models/` | ✅ 内核合流就绪 | 8 大无头 5r 战斗核心 Autoload（`DiceEngine`/`Compendium5r`/`Rules5r`/`EffectManager`/`ReactionManager`/`SpellEngine5r`/`CombatWorkflowCPR`/`ActionBus`）+ `CharacterData` + 7 个专项规则模块 + 5 套无头规则测试，已与 `GameState` / HUD / VFX 完成信号桥接 |
| `clients/godot/scripts/world/` | ✅ P2 运行时落地 | `PvttMapV4Loader`（`dnd5r-bg3-hd2d-godot4-v4` 解析 + 四生态预设 + LOS/门窗/元素反应）、`PvttTacticalToken`（鎏金圆章 Token 契约实现）、`PvttTacticalMap`（5ft 战棋网格、BFS 移动、测距尺、动态迷雾、AoE 瞄准与 VFX 坐标联动） |
| `clients/godot/assets/vfx/` + `tools/vfx/` | ✅ 首版就绪 | 数据驱动 `SpellVFXPlayer`、4 色阶调色板 Shader、Python 切帧工具、3 套通用灰度母版与 8 个热键栏法术清单 |
| `clients/godot/`（UI & 3D 骰盘） | ✅ 可玩战棋闭环 | 战役大厅、交互式跑团战棋桌面 HUD、双页魔法书角色卡、Dice So Nice 3D 物理骰盘与 55 枚像素 UI 资产 |
| `docs/ART_STYLE_GUIDE.md` | ✅ 已建立 | UI × HD-2D 地编视觉统一规范（色彩 Token、像素红线、魔法书排版与 3D 骰面雕刻标准） |
| `modules/hd2d-map-toolkit/godot/` | 🟠 旧原型骨架（待归档） | 早期独立 2D 角色/特效演示骨架，P2 地图运行时落地后可择机归档清理 |

## 2. 近期已完成清单

- [x] **P0 · `GameState` 统一状态中心与文档收口**：打通 `playtable_hud.gd` 与 `grimoire_sheet.gd` 状态双向同步，对齐全部协作文档。
- [x] **新 P1 · D&D 5r 战斗引擎与全量图鉴内核合流**：
  - 平移全量 `data/rules_5r/`（11 个 JSON）与 `data/characters/`（18 张角色卡）至 `clients/godot/data/`；
  - 平移并注册 8 大 5r 战斗 Autoload、`CharacterData`、7 个专项规则模块与 5 套纯无头规则测试；
  - 全面消除 `ActionBus` / `CombatWorkflowCPR` / `CampaignSaveManager` 中 28 处严格类型 `Node` 属性访问风险，解决 `GameState` ↔ `ActionBus` 状态脑裂与回合信号字段对齐。
- [x] **P2 · 地图运行时闭环（静态桌面 → 可玩 5ft 战术战棋）**：
  - 实现 `PvttMapV4Loader`：解析 `dnd5r-bg3-hd2d-godot4-v4` JSON（向下兼容 `bridges`/`ladders`/`mechanisms`/`roofs`），内置四生态 14×14 预设地图、墙体/门窗阻挡与 `Shift+左键` 开关门、Bresenham 视线（LOS）及火焰元素连锁反应（油→火、水/冰→蒸汽）。
  - 实现 `PvttTacticalToken`：BG3 鎏金圆章微缩棋子，完整实现 `ActionBus` / `CombatWorkflowCPR` / `CampaignSaveManager` 契约接口。
  - 实现 `PvttTacticalMap` 并替换 `PlaytableHUD` 静态底图：绑定 `ActionBus.bind_battle_map(self)`，接入左栏工具条（选择移动/5ft 测距尺/战争迷雾/网格/楼层切墙）、顶栏「载入v4」JSON 导入器，以及热键栏法术 5r AoE 瞄准预览与 `SpellVFXPlayer` 真实格点坐标弹道/落点播放。

## 3. 待办与优先级路线图

### P3 · 跨模块美术统一、交互弹窗与联机平台化
1. **地编外框换肤**：将 `modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html` 的冷蓝 Tailwind 侧栏与系统 Emoji 替换为暖黑曜/鎏金黄铜皮肤与像素图标，并执行 `build_inline.py` 与 `__runToolkitQA()` 验收。
2. **PVTT UI 精修与规则弹窗换肤**：
   - 全局排版统一 `Cinzel-Bold.ttf` 与等宽数字；3D 骰盘补齐 Shadow Catcher 地面投影与内嵌雕花边框；窄屏 / 16:10 响应式 HUD 折叠。
   - 补齐动作/附赠动作/反应指示宝石、命中日志卡一键「掷伤害」（Nat 20 自动翻倍）、热键栏施法直接走 `SpellEngine5r` + `CombatWorkflowCPR` 实时扣血与豁免判定。
   - 按 `docs/ART_STYLE_GUIDE.md` 皮肤接入反应拦截弹窗（护盾术/借机/反制）、1–20 级建卡/升级向导与本地存档读写 UI。
3. **多人联机架构**：在 `ActionBus` 外层封装 WebSocket / Godot ENet `@rpc` 同步，实现 DM/PL 迷雾分权与全员 3D 掷骰/法术 VFX 广播，推进地编外链离线化。
