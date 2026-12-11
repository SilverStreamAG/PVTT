# PVTT

D&D 5r 虚拟桌面（VTT）主平台仓库。

## 协作入口（多窗口 / AI Agent 必读）

- **[AGENTS.md](./AGENTS.md)**：仓库架构、跨窗口分工边界、开发铁律与接口契约
- **[docs/STATUS.md](./docs/STATUS.md)**：当前模块进度看板与待办交接
- **[docs/ART_STYLE_GUIDE.md](./docs/ART_STYLE_GUIDE.md)**：UI × HD-2D 地编视觉统一规范
- **Skills 规范目录**：
  - [`skills/hd2d-map-toolkit/SKILL.md`](./skills/hd2d-map-toolkit/SKILL.md) — HD-2D 战术地编子模块开发与视觉 QA 规范
  - [`skills/pvtt-collab-workflow/SKILL.md`](./skills/pvtt-collab-workflow/SKILL.md) — 多窗口 Git 协同与交接流程
  - [`skills/pvtt-ui-design/SKILL.md`](./skills/pvtt-ui-design/SKILL.md) — PVTT UI 设计系统与 Godot 4 界面开发规范
  - [`skills/dnd5r-spell-rules/SKILL.md`](./skills/dnd5r-spell-rules/SKILL.md) — D&D 2024（5r）法术范围形状与网格规范
  - [`skills/pvtt-spell-vfx/SKILL.md`](./skills/pvtt-spell-vfx/SKILL.md) — 3/4 等距法术 VFX 序列帧与着色器管线规范

## 子模块目录

- `clients/godot/` — PVTT Godot 4.3+ 主客户端（战役大厅、BG3 风格跑团桌面 HUD、翻开的魔法书角色卡、`GameState` 状态中心、Dice So Nice 3D 物理掷骰系统、数据驱动法术 VFX 播放器及 55 枚透明底像素 UI 资产）。
- `modules/hd2d-map-toolkit/` — BG3 风格 HD-2D 像素战术地编工具（含单文件开箱版 `index.html`、源码模板、44 张统一像素素材、便携构建脚本、四生态预览图及早期 Godot 4 骨架）。
- `tools/vfx/` — 法术 VFX 序列帧切帧与真像素化处理工具（`process_spell_vfx.py`）。

## 快速构建地编子模块

修改 `modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html` 或替换素材后运行：

```bash
python3 modules/hd2d-map-toolkit/scripts/build_inline.py
```
