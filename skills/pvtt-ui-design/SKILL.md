---
name: pvtt-ui-design
description: PVTT（D&D 5r 虚拟桌面平台）的统一 UI 设计系统与 Godot 4 客户端界面开发规范。凡涉及大厅、跑团主桌面 HUD、翻开的魔法书角色卡、地编工坊换肤或新增像素 UI 图标资产时加载本 Skill。
---

# PVTT UI 设计与 Godot 4 开发规范

## 1. 核心视觉主张
- **主题定位**：**鎏金微缩沙盘 · Tactile HD-2D Tabletop**（《博德之门 3》深邃青铜战术秩序 × 《八方旅人》HD-2D 暖光手绘像素温度）。
- **层次原则**：操作层（主桌面 HUD、工具栏）用深沉暖黑曜与烟熏胡桃木压低存在感，让中间 HD-2D 地图占屏 ≥ 80%；长阅读层（角色卡、法术书、手账）采用**翻开的精装魔法书**暖羊皮纸排版。

## 2. 强制色彩 Token（严禁使用冷蓝 Tailwind 灰）
| 语义 | Hex | 用途 |
| --- | --- | --- |
| `COL_OBSIDIAN` | `#12100E` | 画布外框、深色遮罩 |
| `COL_WALNUT` | `#1B1815` | 主面板、顶栏、侧栏底色 |
| `COL_WALNUT_ELEV` | `#241F1B` | 卡片、热键槽、日志条底色 |
| `COL_PARCHMENT` | `#EDE3CE` | 魔法书内页羊皮纸底色 |
| `COL_INK` | `#241B13` | 羊皮纸深墨棕正文 |
| `COL_BRASS` | `#D8A657` | 主强调、激活边框、黄铜护角 |
| `COL_BRASS_BRIGHT` | `#F3CF8A` | 标题、当前回合先攻高亮、大成功 |
| `COL_ARCANE` | `#56B4D3` | 法术位宝石、秘法效果、长休链接 |
| `COL_CRIMSON` | `#B83B3B` | HP 血球、伤害、大失败、危险操作 |
| `COL_EMERALD` | `#4E8C62` | 治疗、成功检定、联机在线状态 |

## 3. 资产与 Godot 4 落地约定
- **目录归属**：`clients/godot/`（不直接修改 `modules/hd2d-map-toolkit/index.html`）。
- **透明底像素图标规范**：所有 UI 图标存放于 `clients/godot/assets/ui/`（`frames/`、`nav/`、`combat/`、`dice/`、`badges/`、`portraits/`），统一 RGBA 透明底并设置 `TEXTURE_FILTER_NEAREST`，**严禁混用系统 Emoji**。
- **魔法书角色卡排版铁律**：内容严格分列左右两页（左页：立绘/基础维数/六维属性/豁免；右页：5 枚书签索引切换总览/技能/法术/装备/笔记），文字严禁跨过书脊中缝阴影区。
