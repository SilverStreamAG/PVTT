# PVTT 项目状态与多窗口交接看板

> 最后更新：2026-12-11  
> 当前基线：`main` 分支（已合入 Godot 4 UI 客户端、55 项像素 UI 资产、Dice So Nice 3D 物理掷骰系统、数据驱动法术 VFX 管线与 `GameState` 全局状态中心）

## 1. 模块进度总览

| 模块路径 | 状态 | 说明 |
| --- | --- | --- |
| `modules/hd2d-map-toolkit/` | ✅ 稳定基线 | BG3 风格 HD-2D 像素战术地编工具已完成四生态与全套模块化建筑组件，恢复至四坡斜屋顶稳定版 |
| `clients/godot/` | 🟡 首版就绪（待接地图运行时） | Godot 4.3+ 主客户端 UI（战役大厅、跑团桌面 HUD、双页魔法书角色卡）、Dice So Nice 3D 物理骰盘、`GameState` 统一状态中心及 55 枚像素 UI 资产 |
| `clients/godot/assets/vfx/` + `tools/vfx/` | ✅ 首版就绪 | 数据驱动 `SpellVFXPlayer`、4 色阶调色板 Shader、Python 切帧工具、3 套通用灰度母版与 8 个热键栏法术清单 |
| `docs/ART_STYLE_GUIDE.md` | ✅ 已建立 | UI × HD-2D 地编视觉统一规范（色彩 Token、像素红线、魔法书排版与 3D 骰面雕刻标准） |
| `modules/hd2d-map-toolkit/godot/` | 🟠 旧原型骨架（待合流） | 早期独立 2D 角色/特效演示骨架，后续将合并入 `clients/godot/` 地图运行时 |

## 2. 近期已完成清单

- [x] 建立全平台统一视觉规范 `docs/ART_STYLE_GUIDE.md` 与专属 Skill `skills/pvtt-ui-design/SKILL.md`
- [x] 完成 Godot 4.3+ 三大核心 UI 场景（`campaign_hall.tscn`、`playtable_hud.tscn`、`grimoire_sheet.tscn`）、55 枚透明底像素 UI 资产与 `dice_so_nice_layer.tscn` 3D 物理骰盘
- [x] 上线数据驱动法术 VFX 管线（`spell_vfx_player.gd` + `vfx_palette_ramp.gdshader` + `tools/vfx/process_spell_vfx.py` + 8 个热键栏法术清单及序列帧）与 `skills/dnd5r-spell-rules/`、`skills/pvtt-spell-vfx/`
- [x] **P0 · `GameState` 统一状态中心**：新增 `clients/godot/scripts/game_state.gd` Autoload，打通 `playtable_hud.gd` 与 `grimoire_sheet.gd` 的 HP、法术位、先攻回合、优劣势、生态与长休状态双向同步
- [x] **P0 · 协作文档与仓库包收口**：同步更新 `docs/STATUS.md`、`AGENTS.md`、`README.md`、`clients/godot/README.md`，并在 Google Drive 收口为单一全量 `pvtt.bundle`

## 3. 待办与优先级路线图

### P1 · 核心跑团闭环（静态桌面 → 可玩战棋）
1. **Godot 4 地图运行时对接**：在 `clients/godot/` 中实现 `dnd5r-bg3-hd2d-godot4-v4`（兼容扩展 `bridges`/`ladders`/`mechanisms`/`roofs`）JSON 解析器，替换 `playtable_hud.tscn` 中的静态生态底图，并归档旧 `modules/hd2d-map-toolkit/godot/` 原型。
2. **战棋网格与法术瞄准联动**：实现 5ft 网格坐标映射、Token 选中与移动，将 `SpellVFXPlayer` 升级为按 `skills/dnd5r-spell-rules/SKILL.md` 渲染 AoE 范围预览并在真实格点释放。

### P2 · 跨模块美术统一与 UI 精修
3. **地编外框换肤**：将 `modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html` 的冷蓝 Tailwind 侧栏与系统 Emoji 替换为暖黑曜/鎏金黄铜皮肤与像素图标，并执行 `build_inline.py` 与 `__runToolkitQA()` 验收。
4. **Godot UI 体验补全**：
   - 全局排版接入 `Cinzel-Bold.ttf` 与等宽数字；3D 骰盘补齐 Shadow Catcher 地面投影与内嵌雕花边框。
   - 响应式 HUD：窄屏 / 16:10 下自动折叠右侧日志抽屉，避免与热键栏及右上角控件重叠。
   - 战斗流与闲置资产闭环：命中日志卡增加一键「掷伤害」（Nat 20 自动翻倍）、补齐 D&D 5r 动作/附赠动作/反应宝石指示器、接入未使用的 `tool_bake_ai.png` / `tool_rotate.png` 与战役大厅占位导航。
   - 进阶项：动态液面 HP 球 Shader、魔法书半折单页抽屉模式、先攻条 DM 快捷改血/加状态。

### P3 · 规则引擎、持久化与联机平台化
5. **D&D 5r 规则与数据层**：角色卡 / 战役 JSON 读写、法术位校验、专注检定、状态追踪、伤害/治疗自动结算，以及按需扩充 SRD 常用法术 VFX。
6. **多人联机架构**：定义房间状态同步协议（WebSocket / Godot ENet）、DM/PL 视野迷雾分权、全员 3D 掷骰与法术 VFX 广播，推进地编外链离线化。
