# AGENTS.md — PVTT Multi-Agent Collaboration Guide

本文件是 **PVTT（D&D 5r 虚拟桌面平台）** 仓库的跨窗口 / 多 Agent 协作总入口。任何新开启的 AI 对话窗口、Coding Agent 或开发者在修改代码前，请先阅读本文件与 `docs/STATUS.md`，并按任务领域加载对应的 `skills/*/SKILL.md`。

## 1. 仓库架构与模块边界

```text
PVTT/
├── AGENTS.md                          # 本协作总纲（架构、红线、交接规范）
├── README.md                          # 项目总览与快速入口
├── docs/
│   ├── STATUS.md                      # 跨窗口进度看板、当前基线与待办交接
│   └── ART_STYLE_GUIDE.md             # UI 与 HD-2D 地编视觉统一规范（必读）
├── clients/
│   └── godot/                         # [主客户端] Godot 4.3+ 客户端工程
│       ├── project.godot              # Autoload: PvttTokens, GameState
│       ├── scenes/                    # pvtt_app, campaign_hall, playtable_hud, grimoire_sheet, dice_so_nice_layer
│       ├── scripts/                   # UI 控制、GameState 状态中心、3D 骰盘、SpellVFXPlayer
│       ├── shaders/                   # vfx_palette_ramp.gdshader 等后处理着色器
│       └── assets/                    # ui/ (55 枚像素图标), fonts/, biomes/, vfx/ (通用母版+8法术清单)
├── modules/
│   └── hd2d-map-toolkit/              # [已上线] BG3 风格 HD-2D 像素战术地编子模块
│       ├── index.html                 # 编译产物（44 张像素图 Base64 内联，禁止手改）
│       ├── src/dnd5r_bg3_hd2d_toolkit.html  # 唯一前端源码真源
│       ├── assets/                    # 42 张地貌/建筑/道具图 + 2 张 8 帧英雄图
│       ├── scripts/build_inline.py    # 源码 + 资产 -> index.html 构建脚本
│       ├── godot/                     # 早期 2D 原型骨架（待合流至 clients/godot/）
│       └── docs/previews/             # 四生态视觉验收图
├── tools/
│   └── vfx/process_spell_vfx.py       # 法术序列帧切帧与真像素化管线脚本
└── skills/
    ├── hd2d-map-toolkit/SKILL.md      # HD-2D 战术地编工具开发与视觉 QA 规范
    ├── pvtt-collab-workflow/SKILL.md  # 多窗口 Git 协同、分支与交接工作流
    ├── pvtt-ui-design/SKILL.md        # PVTT UI 设计系统与 Godot 4 界面开发规范
    ├── dnd5r-spell-rules/SKILL.md     # D&D 2024（5r）法术范围形状、5ft 网格与缩放规范
    └── pvtt-spell-vfx/SKILL.md        # 法术动画四相位、3/4 等距透视与后处理管线规范
```

### 模块归属建议（多窗口并行避免冲突）
- **地图编辑器窗口**：仅修改 `modules/hd2d-map-toolkit/` 及 `skills/hd2d-map-toolkit/SKILL.md`。
- **Godot 主客户端 / 状态中心 / 地图运行时窗口**：在 `clients/godot/` 下开发；所有跨界面共享状态（HP、法术位、先攻、动作经济、优劣势、当前生态）必须收敛到 `GameState` Autoload（`clients/godot/scripts/game_state.gd`），禁止在单个 UI 脚本内私有维护一份状态副本。
- **法术 VFX 与规则管线窗口**：在 `clients/godot/assets/vfx/`、`clients/godot/scripts/spell_vfx_player.gd`、`clients/godot/shaders/` 及 `tools/vfx/` 下开发。
- **平台主框架 / 联机服务窗口**：在根目录或新增 `apps/`、`packages/` 下开发，**不要直接修改 `modules/hd2d-map-toolkit/index.html`**，应通过 `iframe` 或静态挂载接入。

## 2. 铁律与防踩坑清单（必读）

1. **源码真源原则**：修改地编工具时，**只改 `modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html`**，然后执行 `python3 modules/hd2d-map-toolkit/scripts/build_inline.py` 重新生成 `index.html`。严禁直接手改 `index.html`，否则下次构建会被覆盖。
2. **禁止破坏 44 个资产占位符**：`src/dnd5r_bg3_hd2d_toolkit.html` 中的 `__ASSET_*__` 占位符与 `scripts/build_inline.py` 一一对应，增删贴图必须同步更新脚本与 `assets/` 目录。
3. **视觉质感红线（历史回退教训）**：
   - 保持 **Crisp Pixel Art + HD-2D** 美术统一（`THREE.NearestFilter`、无 mipmap 糊边、与墙体同材质色系的切墙封顶，严禁纯黑切墙条）。
   - **禁止**用粗糙纯色 3D 方块硬飘落叶/微粒或让整张 2D 树木贴图左右生硬摇摆（此前动态自然环境方案因此被用户要求回退）。后续若重做环境动效，必须先和用户确认像素化方案与参考样式再动手。
   - **屋顶与切墙必须联动**：室外显示四坡斜屋顶时，四面外墙必须保持全高托住屋檐；仅当角色进屋或隐藏屋顶时，前两面墙才同步切低。
4. **状态单一真源原则**：`clients/godot/` 中所有跑团战斗状态统一由 `GameState` 管理并通过信号驱动 UI 刷新；`PvttTokens` 仅负责设计 Token、StyleBox 工厂与掷骰工具函数/事件总线。
5. **提交前强制验证**：
   - 若修改地编工具：JS 语法校验通过，且浏览器内 `window.__runToolkitQA()` 返回 `all_passed === true`。
   - 若修改 Godot 工程：校验 `project.godot` Autoload、场景脚本引用与所有 `res://` 资产路径存在性。
6. **安全红线**：严禁将任何 GitHub PAT、密码、私钥或个人敏感凭证写入仓库文件、commit message 或 `.git/config`。

## 3. 与主平台的集成契约

- **嵌入式加载**：主平台可直接将 `modules/hd2d-map-toolkit/index.html` 作为独立页面或 `<iframe>` 挂载（零后端依赖，44 张核心贴图已内联；当前仅 Three.js 与 Tailwind CDN 走外链，后续离线化可替换为本地 vendor 包）。
- **JSON 导出契约 (`dnd5r-bg3-hd2d-godot4-v4`)**：
  - `format`: `"dnd5r-bg3-hd2d-godot4-v4"`
  - `biome`: `"tavern" | "dungeon" | "forest" | "desert"`
  - `terrain_channels`: 10 通道地表贴图键名数组
  - `map_size_tiles`: `[14, 14]`，`grid_unit_ft`: `5`
  - `walls`, `decks`, `connectors` (stairs), `ai_grid_summary`, `surfaces`, `triggers`, `free_props`, `free_decals`
  - *注*：运行时模型中的 `bridges`、`ladders`、`mechanisms`、`roofs` 已完整实现，如需 Godot/VTT 主平台消费，可在下一版升级导出器字段（`v5` 或向后兼容追加字段）。

## 4. 可用 Skills 索引

| Skill 路径 | 适用场景 |
| --- | --- |
| `skills/hd2d-map-toolkit/SKILL.md` | 修改地编工具功能、新增生态/组件/贴图、构建与视觉 QA |
| `skills/pvtt-collab-workflow/SKILL.md` | 多窗口并行开发、Git 同步/提交规范、更新 `docs/STATUS.md` 交接 |
| `skills/pvtt-ui-design/SKILL.md` | PVTT 全平台 UI 设计、魔法书角色卡、3D 物理骰盘与 Godot 4 界面开发 |
| `skills/dnd5r-spell-rules/SKILL.md` | D&D 2024（5r）六大法术范围形状、网格覆盖判定、核心法术参数与比例换算 |
| `skills/pvtt-spell-vfx/SKILL.md` | 3/4 等距法术序列帧生成、地面基准线切帧、真像素化与 Godot 4 特效播放 |
