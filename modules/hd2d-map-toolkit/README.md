# D&D 5r HD-2D Map Toolkit (`dnd5r-hd2d-map-toolkit`)

BG3 风格 HD-2D 像素战术地编工具，设计为可独立运行或作为 Git Submodule 挂载到 D&D 平台中的地图编辑器子模块。

## 核心特性

- **四生态地貌预设**：橡木酒馆 (`tavern`)、幽暗地牢 (`dungeon`)、林间溪谷 (`forest`)、沙漠绿洲 (`desert`)，采用 10 通道 Bayer 4x4 有机地表混合与像素水面着色器。
- **全套模块化建筑组件**：
  - 4 材质格边墙体、嵌入式手绘像素门窗、智能视角切墙与防遮挡半透明。
  - 自动边缘吸附楼梯、模块化拱桥（木拱栈桥 / 石拱桥 / 砂岩桥）。
  - D&D 5r 半掩体护栏/垛口（+2 AC、不挡视线）、贴墙爬梯/攀爬藤蔓。
  - 联动拉杆/压力踏板（`linkId` 绑定门闸）、可破坏木栅/裂纹暗墙。
  - 壁挂火把/动态点光源、四坡斜屋顶与进屋自动淡出联动。
- **D&D 5r 规则与导出**：多层 3D A* AI Grid 烘焙、动态元素地表（火/油/冰/蒸汽）与火球术连锁反应、视线战争迷雾（Fog of War），以及完整 Godot 4 JSON (`dnd5r-bg3-hd2d-godot4-v4`) 导出。

## 目录结构

```text
dnd5r-hd2d-map-toolkit/
├── index.html                  # 开箱即用的单文件打包版（可直接嵌入平台 iframe 或静态托管）
├── src/
│   └── dnd5r_bg3_hd2d_toolkit.html  # 源码模板（使用 __ASSET_*__ 占位符）
├── assets/
│   ├── biomes/                 # 42 张统一风格 HD 像素地貌、建筑、道具与贴花素材
│   └── heroes/                 # 2 张 8 帧像素英雄序列帧贴图
├── scripts/
│   └── build_inline.py         # 将 src/ 与 assets/ 重新内联打包为 index.html
├── godot/                      # Godot 4 项目骨架
└── docs/previews/              # 四生态验收预览图
```

## 本地构建

修改 `src/dnd5r_bg3_hd2d_toolkit.html` 或替换 `assets/` 贴图后，执行：

```bash
python3 scripts/build_inline.py
```

## 作为 D&D 平台的 Git Submodule 接入

1. 先将本仓库推送至你的远程 Git 仓库（GitHub / Gitea / NAS）：

```bash
git remote add origin <你的远程仓库地址>
git push -u origin main
```

2. 在 D&D 主平台仓库中挂载子模块：

```bash
git submodule add <你的远程仓库地址> modules/hd2d-map-toolkit
git commit -m "chore: add dnd5r-hd2d-map-toolkit submodule"
```
