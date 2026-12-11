---
name: pvtt-collab-workflow
description: PVTT 仓库的多窗口、多 Agent 协同工作流规范。凡需要在新对话窗口接手开发、同步远端代码、规划模块接口、提交 Git 变更或更新项目交接状态时加载本 Skill。
---

# PVTT 多窗口协同工作流

## 1. 开工前（每个新窗口必做）

1. 先拉取最新远端代码，避免覆盖其他窗口的提交：
   ```bash
   git pull --rebase origin main
   ```
2. 通读仓库根目录 `AGENTS.md` 与 `docs/STATUS.md`，确认当前最新 commit、各模块负责人/窗口分工以及是否存在未完成交接项。
3. 若本次任务属于 `modules/hd2d-map-toolkit/`，同步阅读 `skills/hd2d-map-toolkit/SKILL.md`。

## 2. 开发与边界控制

- **按目录隔离**：不同窗口尽量操作不同子目录（如 `modules/hd2d-map-toolkit/` vs `apps/web/` vs `packages/rules-5r/`），减少合并冲突。
- **接口先行**：跨模块交互（例如主平台通过 `postMessage` 与地编 `iframe` 通信、或加载 `dnd5r-bg3-hd2d-godot4-v4` JSON）须先在 `AGENTS.md` 或 `docs/` 中写明字段定义，再由各窗口分别实现。
- **小步原子提交**：每次只提交一个明确的功能点或修复，便于回退（如遇视觉不满意可一键 `git revert <sha>`，无需手工剥离代码）。

## 3. Commit 规范

采用 Conventional Commits，带模块作用域：
- `feat(hd2d-map-toolkit): add snow biome preset and pine snow textures`
- `fix(hd2d-map-toolkit): align desert temple dais with north-east wall`
- `feat(platform): embed hd2d-map-toolkit iframe with postMessage bridge`
- `docs: update AGENTS.md and STATUS.md handoff notes`

## 4. 完工交接（推送前必做）

1. 运行对应模块的构建与测试检查（地编模块必须重建 `index.html` 并过语法/QA 检查）。
2. 更新 `docs/STATUS.md`：
   - 记录本次完成的变更摘要与关键文件；
   - 更新“下一步建议 / 待办”和任何已知限制；
   - 若引入了新约定或避坑点，同步补充到 `AGENTS.md` 或对应 `SKILL.md`。
3. 推送时使用临时凭据（如 Fine-grained PAT 的一次性 `http.extraheader` 或本地 SSH），**绝不将令牌写入 `.git/config` 或仓库源码**。
