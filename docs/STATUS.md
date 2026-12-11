# PVTT 项目状态与多窗口交接看板

> 最后更新：2026-12-11  
> 当前基线：`main` 分支（已合入 Godot 4 UI 客户端、55 项像素 UI 资产、Dice So Nice 3D 物理掷骰系统、数据驱动法术 VFX 管线、`GameState` 桥接层及完整 **D&D 5r / SRD 5.2 战斗规则内核与图鉴**）

## 1. 模块进度总览

| 模块路径 | 状态 | 说明 |
| --- | --- | --- |
| `modules/hd2d-map-toolkit/` | ✅ 稳定基线 | BG3 风格 HD-2D 像素战术地编工具已完成四生态与全套模块化建筑组件，恢复至四坡斜屋顶稳定版 |
| `clients/godot/data/rules_5r/` + `data/characters/` | ✅ 全量入库 | SRD 5.2 全量结构化 JSON 图鉴（336 法术、331 怪物、12 职业/12 子职/110 特性、9 物种、16 背景、48 专长、38 武器、13 护甲、完整中文词库）+ 18 张预设角色卡 |
| `clients/godot/scripts/autoload/` + `scripts/rules/` + `scripts/models/` | ✅ 内核合流就绪 | 8 大无头 5r 战斗核心 Autoload（`DiceEngine`/`Compendium5r`/`Rules5r`/`EffectManager`/`ReactionManager`/`SpellEngine5r`/`CombatWorkflowCPR`/`ActionBus`）+ `CharacterData` + 7 个专项规则模块 + 5 套无头规则测试，已与 `GameState` / HUD / VFX 完成信号桥接 |
| `clients/godot/assets/vfx/` + `tools/vfx/` | ✅ 首版就绪 | 数据驱动 `SpellVFXPlayer`、4 色阶调色板 Shader、Python 切帧工具、3 套通用灰度母版与 8 个热键栏法术清单 |
| `clients/godot/`（UI & 3D 骰盘） | 🟡 首版就绪（待接地图运行时） | 战役大厅、跑团桌面 HUD、双页魔法书角色卡、Dice So Nice 3D 物理骰盘与 55 枚像素 UI 资产 |
| `docs/ART_STYLE_GUIDE.md` | ✅ 已建立 | UI × HD-2D 地编视觉统一规范（色彩 Token、像素红线、魔法书排版与 3D 骰面雕刻标准） |
| `modules/hd2d-map-toolkit/godot/` | 🟠 旧原型骨架（待归档） | 早期独立 2D 角色/特效演示骨架，后续在地图运行时落地后归档清理 |

## 2. 近期已完成清单

- [x] **P0 · `GameState` 统一状态中心与文档收口**：打通 `playtable_hud.gd` 与 `grimoire_sheet.gd` 状态双向同步，对齐全部协作文档。
- [x] **新 P1 · D&D 5r 战斗引擎与全量图鉴内核合流**：
  - 平移全量 `data/rules_5r/`（11 个 JSON）与 `data/characters/`（18 张角色卡）至 `clients/godot/data/`；
  - 平移并注册 8 大 5r 战斗 Autoload、`CharacterData`、7 个专项规则模块（空间/LOS/掩护、Boss 机制、职业特性、召唤变身、1–20 级建卡升级、战场存档）与 5 套纯无头规则测试；
  - 解除 `action_bus.gd`、`combat_workflow_cpr.gd`、`campaign_save_manager.gd` 对旧 `VttToken` 场景类型的硬耦合，确保 Godot 4.3+ 独立编译通过；
  - 升级 `GameState` 为 PVTT UI ↔ `ActionBus` / `Compendium5r` 双向桥接层，自动同步血量/临时 HP、先攻、动作经济、状态、规则战报与 `SpellVFXPlayer` 特效播放。

## 3. 待办与优先级路线图

### P2 · 地图运行时闭环（静态桌面 → 可玩战棋）
1. **Godot 4 `v4` 地图解析器**：在 `clients/godot/` 实现 `dnd5r-bg3-hd2d-godot4-v4`（向下兼容扩展 `bridges`/`ladders`/`mechanisms`/`roofs`）JSON 解析器，替换 `playtable_hud.tscn` 的静态生态底图，并将墙体/门窗/地形数据喂给 `SpatialRules5r`。
2. **5ft 战棋网格、Token、迷雾与 AoE 瞄准**：在 `clients/godot/` 构建 PVTT 战棋视口、Token 选中/移动、动态战争迷雾与 5r AoE 范围预览，绑定 `ActionBus` + `SpellVFXPlayer` 在真实格点结算施法与特效。

### P3 · 跨模块美术统一、交互弹窗与联机平台化
3. **地编外框换肤**：将 `modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html` 的冷蓝 Tailwind 侧栏与系统 Emoji 替换为暖黑曜/鎏金黄铜皮肤与像素图标，并执行 `build_inline.py` 与 `__runToolkitQA()` 验收。
4. **PVTT UI 精修与规则弹窗换肤**：
   - 全局排版统一 `Cinzel-Bold.ttf` 与等宽数字；3D 骰盘补齐 Shadow Catcher 地面投影与内嵌雕花边框；窄屏 / 16:10 响应式 HUD 折叠。
   - 补齐动作/附赠动作/反应指示宝石、命中日志卡一键「掷伤害」（Nat 20 自动翻倍）、接入 `tool_bake_ai.png` / `tool_rotate.png` 与战役大厅占位导航。
   - 按 `docs/ART_STYLE_GUIDE.md` 皮肤接入反应拦截弹窗（护盾术/借机/反制）、1–20 级建卡/升级向导与本地存档读写 UI。
5. **多人联机架构**：在 `ActionBus` 外层封装 WebSocket / Godot ENet `@rpc` 同步，实现 DM/PL 迷雾分权与全员 3D 掷骰/法术 VFX 广播，推进地编外链离线化。
