# PVTT 项目状态与多窗口交接看板

> 最后更新：2026-12-11  
> 当前基线：`main` 分支（初始提交 `b0267e4` 后追加协作文档）

## 1. 模块进度总览

| 模块路径 | 状态 | 说明 |
| --- | --- | --- |
| `modules/hd2d-map-toolkit/` | ✅ 稳定基线 | BG3 风格 HD-2D 像素战术地编工具已完成四生态与全套模块化建筑组件，已回退不理想的方块落叶/摇树动效，恢复至四坡斜屋顶稳定版 |
| `modules/hd2d-map-toolkit/godot/` | 🟡 骨架就绪 | 基础 Godot 4 项目骨架与精灵/特效脚本已入库，待接入 `v4/v5` JSON 场景解析器 |
| PVTT 主平台（大厅/角色卡/战斗追踪/联机） | ⚪ 待启动 | 尚未建立主应用目录，建议在其他窗口以 `apps/` 或 `packages/` 规划 |

## 2. `hd2d-map-toolkit` 已完成清单

- [x] 四生态地貌预设：`tavern`、`dungeon`、`forest`、`desert`（10 通道 Bayer 4x4 地表 + 像素水面）
- [x] 4 材质格边墙体、嵌入式像素门窗、自动转角柱、同材质切墙封顶（高度 `0.36`）
- [x] 自动边缘吸附楼梯、模块化拱桥（木/石/砂岩）
- [x] 半掩体护栏/垛口（+2 AC、不挡视线）、贴墙爬梯/藤蔓
- [x] 拉杆/压力踏板 `linkId` 联动门闸、可破坏木栅/裂纹暗墙
- [x] 壁挂火把动态光源、四坡斜屋顶与切墙联动
- [x] 3D A* AI Grid、元素地表反应（火/油/冰/蒸汽）、Fog of War 视线迷雾、Godot 4 JSON 导出
- [x] 44 张统一风格像素资产内联构建脚本 `scripts/build_inline.py`

## 3. 待办与跨窗口协作建议

1. **PVTT 主平台集成桥接**（建议主平台窗口承接）
   - 在 `modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html` 中新增 `window.postMessage` 桥接（如 `PVTT_LOAD_MAP` / `PVTT_EXPORT_MAP`），让主平台无缝读写地图 JSON。
2. **导出协议补全（`v4` → `v5`）**（建议地编或 Godot 窗口承接）
   - 当前 `buildExportPayload()` 已导出 `walls`、`decks`、`connectors`、`surfaces`、`triggers`、`free_props`、`free_decals`；后续可补充导出 `bridges`、`ladders`、`mechanisms`、`roofs` 字段，并编写 Godot 4 端自动加载脚本。
3. **新生态扩充**（可选）
   - 雪原 / 火山地貌贴图与预设。
4. **自然环境微动效重设计**（暂缓，需先与用户对齐视觉方案）
   - 严禁复用纯色方块粒子或整图摇摆；若重做需采用像素级细腻贴图或轻量局部 Shader。
