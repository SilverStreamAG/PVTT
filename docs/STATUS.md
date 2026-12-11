# PVTT 项目状态与多窗口交接看板

> 最后更新：2026-12-11  
> 当前基线：`main` 分支（已合入 Godot 4 UI 客户端、55 项像素 UI 资产、Dice So Nice 风格 3D 物理掷骰系统与视觉统一规范）

## 1. 模块进度总览

| 模块路径 | 状态 | 说明 |
| --- | --- | --- |
| `modules/hd2d-map-toolkit/` | ✅ 稳定基线 | BG3 风格 HD-2D 像素战术地编工具已完成四生态与全套模块化建筑组件，恢复至四坡斜屋顶稳定版 |
| `clients/godot/` | ✅ UI 与 3D 骰盘首版就绪 | Godot 4.3+ 主客户端 UI（战役大厅、跑团主桌面 HUD、翻开的魔法书角色卡）、55 枚透明底像素 UI 资产与 Dice So Nice 风格 3D 物理多面骰系统已入库 |
| `docs/ART_STYLE_GUIDE.md` | ✅ 已建立 | UI × HD-2D 地编视觉统一规范（色彩 Token、像素红线、魔法书排版与 3D 骰面雕刻标准） |
| `modules/hd2d-map-toolkit/godot/` | 🟡 骨架就绪 | 基础 2D 像素角色原型骨架，后续可与 `clients/godot/` 场景解析器合流 |

## 2. 本次新增完成清单（UI & 3D 掷骰窗口）

- [x] 建立全平台统一视觉规范 `docs/ART_STYLE_GUIDE.md` 与专属 Skill `skills/pvtt-ui-design/SKILL.md`
- [x] 生成并无损拆图 55 枚原生 RGBA 透明底像素/手绘 UI 资产至 `clients/godot/assets/ui/`（魔法书底板、16 导航/工具、16 战斗/法术、6 多面骰、10 徽章/法术宝石/四生态图标、6 像素半身肖像）+ `Cinzel-Bold.ttf`
- [x] 完成 Godot 4.3+ 三大核心 UI 场景：`campaign_hall.tscn`（战役书架大厅）、`playtable_hud.tscn`（BG3 风格跑团主桌面 HUD）、`grimoire_sheet.tscn`（翻开的精装双页魔法书角色卡）
- [x] 完成参考 **Dice So Nice!** 的全屏透明 3D 物理掷骰叠加层 `dice_so_nice_layer.tscn`（`d4–d20` 3D 多面体、4 套材质皮肤、程序化木桌碰撞音效、Cinzel 碑铭体按内切圆光学居中刻字、Nat 20 / Nat 1 粒子特效与 `/r` 指令解析）

## 3. 待办与跨窗口协作建议

1. **地编外框换肤（按 `docs/ART_STYLE_GUIDE.md` 对齐）**
   - 将 `modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html` 现行冷蓝 Tailwind 侧栏与 Emoji 替换为暖黑曜 + 鎏金黄铜皮肤与透明底像素图标，并执行 `build_inline.py` 重建。
2. **Godot 4 地图运行时对接**
   - 在 `clients/godot/` 中接入 `dnd5r-bg3-hd2d-godot4-v4` JSON 解析器，将 `playtable_hud.tscn` 中的静态生态底图替换为真实可交互 3D/HD-2D 战棋视口。
3. **主平台联机与规则引擎**
   - 对接多人房态同步、掷骰广播、D&D 5r 完整角色卡数据持久化。
