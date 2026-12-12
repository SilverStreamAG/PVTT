# PVTT HD-2D 角色移动模板规范（锁定标准）

> **强制约束**：后续 PVTT 新增任何角色、NPC、怪物或召唤物 Token，**必须统一复用** `res://scripts/world/hd2d_character_motion_template.gd`（`HD2DCharacterMotionTemplate`）驱动位移、朝向与步态反馈，禁止直接对 `position` 做匀速直线平移或瞬移（除初始化 `snap_to_grid` 外）。

## 1. 核心设计原则（参考《八方旅人》Octopath Traveler）
1. **相机相对四向朝向（Camera-Relative Facing）**
   - 所有移动方向均投影至当前相机 `global_transform.basis.x`（屏幕右）与 `global_transform.basis.z`（屏幕下）。
   - 支持 Q/E 90° 视角旋转后朝向自动矫正，绝不出现“向左走却朝右看”的反向问题。
   - 精灵表支持：
     - **四向精灵表（4×N）**：行 0=下(正面)、行 1=左、行 2=右、行 3=上(背面)。
     - **标准 8 帧双行表（8×2）**：行 0=待机/行走、行 1=攻击，自动按 `screen_right_sign` 翻转。
     - **单帧立牌（Fallback）**：自动享受步态弧线、落地挤压回弹、前倾与脚步尘土，杜绝“纸片滑冰”。

2. **速度曲线与自动小跑（Walk / Run Curve）**
   - `WALK_SPEED = 3.55`（1–2 格轻快碎步），`RUN_SPEED = 5.15`（≥3 格自动切入小跑）。
   - 起步平滑加速（`ACCEL_RATE = 14.0`），末格末段自然减速（`DECEL_RATE = 16.0`）。
   - 移动时附带前进方向微前倾（行走 `~2.4°`，小跑 `~5.4°`）。

3. **步态起伏 + 落地挤压回弹（Step Hop & Squash-Stretch）**
   - 行走每步正弦腾空 `0.065` 世界单位（小跑 `0.098`），触地瞬间触发挤压回弹（`scale = (1.07, 0.91)` 平滑恢复至 `(1.0, 1.0)`）。
   - 脚底阴影盘随 `hop_offset_y` 同步缩放（`0.76–1.0`）与透明度联动，增强接地感。
   - 待机状态保持低频微呼吸（`±1.8%` 纵向缩放）。

4. **高低差台阶抛物线小跳（Elevation Step-Up Arc）**
   - 相邻两格高度差 `> 0.14`（楼梯、高台、路障废墟）时，纵向位移叠加 `sin(t * PI) * clamp(dy * 0.45, 0.14, 0.38)` 抛物线小跳。

5. **地表联动脚步尘土（Footstep VFX）**
   - 每次触地帧自动在脚底生成 2–3 颗像素感微粒（`0.34s` 飘散淡出），颜色按地表自动映射：
     - 普通木板/石地/泥土：暖米色尘烟 `#D8C7A8`
     - 水洼/冰面：青白水花 `#A8E4FF`
     - 火焰：橙红火星 `#FF8A38`
     - 蔓藤/草地：翠绿草屑 `#68C272`
     - 油面：深褐油滴 `#4A3C32`

## 2. 接入方式（所有新 Token 必遵循）
```gdscript
var _motion: HD2DCharacterMotionTemplate = HD2DCharacterMotionTemplate.new()
# 寻路移动：
_motion.start_path(path, position)
# 每帧更新：
var res := _motion.step(dt, position, _height_sampler, cam_basis)
position = res["position"]
# 应用 _motion.hop_offset_y / sprite_scale / sprite_lean_z / shadow_scale / res["footstep"]
```
- **敌方 AI 移动规范**：AI 回合必须调用 `token.start_path_walk(walk_slice)` 并等待 `path_finished` 信号后再执行攻击挥砍，禁止在可视化实战中用 `snap_to_grid` 瞬移。
