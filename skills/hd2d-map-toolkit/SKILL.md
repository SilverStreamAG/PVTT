---
name: hd2d-map-toolkit
description: 开发、构建、扩展与验收 PVTT 的 BG3 风格 HD-2D 像素战术地编子模块（modules/hd2d-map-toolkit）。凡涉及地图编辑器功能迭代、新组件/新生态添加、像素贴图替换、Godot 4 导出扩展或视觉 Bug 修复时必须先加载本 Skill。
---

# HD-2D Map Toolkit 开发与验收指南

## 1. 核心文件与构建流程

- **唯一源码**：`modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html`
- **构建产物**：`modules/hd2d-map-toolkit/index.html`（由脚本自动生成，**勿手改**）
- **贴图资产**：
  - `modules/hd2d-map-toolkit/assets/biomes/`（42 张：10 通道地表 + 墙体 + 门窗 + 元素地表 + 贴花 + 建筑/自然道具）
  - `modules/hd2d-map-toolkit/assets/heroes/`（2 张：战士与法师 8 帧序列帧）
- **构建命令**（在仓库根目录执行）：
  ```bash
  python3 modules/hd2d-map-toolkit/scripts/build_inline.py
  ```

## 2. 现有功能基线（不可回归）

- **四生态预设**：`tavern`（橡木酒馆）、`dungeon`（幽暗地牢）、`forest`（林间溪谷）、`desert`（沙漠绿洲）。
- **地表与水面**：10 通道 Bayer 4x4 有机地表混合；像素网格量化水面 Shader（浅深水渐变 + 像素高光闪烁 + 岸边泡沫）。
- **已验收模块化组件**：
  1. 4 材质格边墙体（木骨灰泥 / 橡木 / 砂岩 / 地牢黑曜石）+ 自动转角柱 + 同材质切墙封顶（高度 `0.36`）。
  2. 嵌入式手绘像素门（开关动画、阻挡/放行寻路与视线）与发光窗（透视不通行）。
  3. 自动边缘吸附楼梯（支持 `R` 键手动切换朝向）。
  4. 模块化拱桥（木拱栈桥 / 石拱桥 / 砂岩桥），自动跨河吸附并烘焙进 AI Grid。
  5. 半掩体护栏/垛口（`fence_wood` / `parapet_stone` / `parapet_sand`，D&D 5r +2 AC 且不挡视线）。
  6. 贴墙爬梯与攀爬藤蔓（双倍移动力攀爬通道）。
  7. 联动拉杆 / 压力踏板（`linkId` 绑定门闸）与可破坏木栅 / 裂纹暗墙（支持火球炸毁并重烘焙 AI Grid）。
  8. 壁挂火把/动态点光源与四坡斜屋顶（进屋自动淡出，与切墙联动）。
- **D&D 5r 战斗与规则**：3D 多层 A* 寻路、元素地表反应（火/油/冰/蒸汽）、视线战争迷雾（Fog of War）、World Outliner 图层开关、Godot 4 JSON 导出。

## 3. 新增资产或组件的标准步骤

1. **新增贴图**：将 PNG 放入 `assets/biomes/` 或 `assets/heroes/`，在 `scripts/build_inline.py` 的 `REPLACEMENTS` 字典登记 `__ASSET_<NAME>__`，并在 `src/dnd5r_bg3_hd2d_toolkit.html` 的 `ASSETS` 对象中引用。
2. **渲染约束**：所有像素纹理必须设置 `THREE.NearestFilter` 且 `generateMipmaps = false`，确保边缘锐利无模糊。
3. **几何对齐检查**：新增建筑地台（`decks`）必须严格对齐四面外墙坐标并留出均匀台沿，避免悬空或深度排序穿插。
4. **切墙与屋顶联动**：任何建筑屋顶改动必须保证“屋顶显示 = 全高外墙；屋顶淡出/隐藏 = 前两面墙切低”。

## 4. 严禁踩坑（来自历史回退记录）

- **不要**使用低精纯色 `BoxGeometry` 充当落叶/风沙/火星等环境粒子。
- **不要**直接对整张树木 `THREE.Sprite` 做 `rotation` / `position.x` 摆动，观感僵硬失真。
- 若需重做自然环境动效，请先向用户确认采用**手绘像素动画帧 / 细微局部 Shader**方案并出静态或短帧样张确认后再合入主文件。

## 5. 提交前自检清单

1. 运行构建脚本：
   ```bash
   python3 modules/hd2d-map-toolkit/scripts/build_inline.py
   ```
2. JS 语法零错误检查：
   ```bash
   node -e "const fs=require('fs');const h=fs.readFileSync('modules/hd2d-map-toolkit/index.html','utf8');const s=[...h.matchAll(/<script[^>]*>([\s\S]*?)<\/script>/g)].map(m=>m[1]).filter(x=>x.trim());new Function(s[s.length-1]);console.log('JS syntax OK');"
   ```
3. 逻辑自检：确认 `window.__runToolkitQA()` 全部断言为 `true`。
4. 视觉验收：若改动了 3D 渲染、材质、屋顶或新组件，更新 `docs/previews/` 对应生态截图后再提交。
