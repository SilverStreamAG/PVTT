extends RefCounted
class_name HD2DCharacterMotionTemplate
## PVTT 标准化 HD-2D 角色移动模板（参考《八方旅人》Octopath Traveler）
## 所有角色 / NPC / 怪物 Token 统一通过此模板驱动：
## 1. 相机相对四向朝向（支持 Q/E 90° 视角旋转不反向）
## 2. 起停加减速 + 远距自动小跑（Walk <-> Run）+ 前进微前倾
## 3. 步伐正弦起伏（Step Hop）+ 落地挤压回弹（Squash & Stretch）+ 阴影随动缩放
## 4. 高低差台阶抛物线小跳（Elevation Step-Up Arc）
## 5. 触地帧脚步尘土/水花回调（Footstep VFX）+ 待机微呼吸

const WALK_SPEED: float = 3.55
const RUN_SPEED: float = 5.15
const RUN_PATH_THRESHOLD: int = 3
const ACCEL_RATE: float = 14.0
const DECEL_RATE: float = 16.0

const WALK_HOP_HEIGHT: float = 0.065
const RUN_HOP_HEIGHT: float = 0.098
const STEP_FREQ_WALK: float = 2.6
const STEP_FREQ_RUN: float = 3.5
const MAX_RUN_LEAN_RAD: float = 0.095 # ~5.4 deg

const SQUASH_X: float = 1.07
const SQUASH_Y: float = 0.91
const SQUASH_RECOVER_RATE: float = 14.0
const IDLE_BREATH_SPEED: float = 1.6
const IDLE_BREATH_AMP: float = 0.008

## 运行态数据
var walk_path: Array[Vector2i] = []
var current_speed: float = 0.0
var is_running: bool = false
var step_phase: float = 0.0
var _last_step_half: int = 0
var _idle_time: float = 0.0

## 当前格段插值（用于高低差抛物线）
var _seg_start_pos: Vector3 = Vector3.ZERO
var _seg_target_pos: Vector3 = Vector3.ZERO
var _seg_len: float = 1.0
var _seg_traveled: float = 0.0
var _seg_active: bool = false

## 输出视觉状态（供 Token 应用到 Sprite3D / Shadow）
var facing_dir: String = "down" # "down" | "up" | "left" | "right"
var screen_right_sign: int = 1  # 1 = 朝屏幕右, -1 = 朝屏幕左
var hop_offset_y: float = 0.0
var sprite_scale: Vector3 = Vector3.ONE
var sprite_lean_z: float = 0.0
var shadow_scale: float = 1.0
var shadow_alpha: float = 0.48
var anim_state: String = "idle" # "idle" | "walk" | "run" | "attack"

## 内部挤压回弹目标
var _squash_vec: Vector2 = Vector2.ONE

func start_path(path: Array[Vector2i], start_world: Vector3) -> void:
	walk_path = path.duplicate()
	_seg_active = false
	is_running = walk_path.size() >= RUN_PATH_THRESHOLD
	if not walk_path.is_empty():
		anim_state = "run" if is_running else "walk"
		_seg_start_pos = start_world

func clear_path() -> void:
	walk_path.clear()
	_seg_active = false
	current_speed = 0.0
	is_running = false
	hop_offset_y = 0.0
	sprite_lean_z = 0.0
	if anim_state == "walk" or anim_state == "run":
		anim_state = "idle"

func is_moving() -> bool:
	return not walk_path.is_empty()

func update_facing_from_world_dir(world_dir: Vector3, cam_basis: Basis) -> void:
	var flat := Vector3(world_dir.x, 0.0, world_dir.z)
	if flat.length_squared() < 0.0001:
		return
	var cam_right := Vector3(cam_basis.x.x, 0.0, cam_basis.x.z).normalized()
	var cam_back := Vector3(cam_basis.z.x, 0.0, cam_basis.z.z).normalized() # 指向镜头（屏幕下方）
	if cam_right.length_squared() < 0.01:
		cam_right = Vector3.RIGHT
	if cam_back.length_squared() < 0.01:
		cam_back = Vector3.BACK

	var sx: float = flat.dot(cam_right)
	var sy: float = flat.dot(cam_back)
	if absf(sx) >= 0.05:
		screen_right_sign = 1 if sx >= 0.0 else -1
	if absf(sx) >= absf(sy) * 0.85:
		facing_dir = "right" if sx >= 0.0 else "left"
	else:
		facing_dir = "down" if sy >= 0.0 else "up"

func step(
	dt: float,
	current_pos: Vector3,
	height_sampler: Callable,
	cam_basis: Basis
) -> Dictionary:
	## 返回结果字典：
	## {
	##   "position": Vector3,
	##   "reached_cell": Vector2i (-1,-1 表示未到达新格),
	##   "finished": bool,
	##   "footstep": bool,
	##   "footstep_pos": Vector3,
	## }
	var out := {
		"position": current_pos,
		"reached_cell": Vector2i(-1, -1),
		"finished": false,
		"footstep": false,
		"footstep_pos": current_pos,
	}

	_idle_time += dt
	# 挤压回弹平滑恢复
	_squash_vec.x = lerpf(_squash_vec.x, 1.0, minf(1.0, dt * SQUASH_RECOVER_RATE))
	_squash_vec.y = lerpf(_squash_vec.y, 1.0, minf(1.0, dt * SQUASH_RECOVER_RATE))

	if walk_path.is_empty():
		current_speed = lerpf(current_speed, 0.0, minf(1.0, dt * DECEL_RATE))
		hop_offset_y = lerpf(hop_offset_y, 0.0, minf(1.0, dt * 16.0))
		sprite_lean_z = lerpf(sprite_lean_z, 0.0, minf(1.0, dt * 16.0))
		if absf(sprite_lean_z) < 0.002:
			sprite_lean_z = 0.0
		var breath: float = sin(_idle_time * IDLE_BREATH_SPEED) * IDLE_BREATH_AMP
		sprite_scale = Vector3(_squash_vec.x, _squash_vec.y * (1.0 + breath), 1.0)
		shadow_scale = 1.0
		shadow_alpha = 0.48
		return out

	var nxt: Vector2i = walk_path[0]
	var ty: float = float(height_sampler.call(nxt)) if height_sampler.is_valid() else current_pos.y
	var target_world := Vector3(float(nxt.x) + 0.5, ty, float(nxt.y) + 0.5)

	if not _seg_active:
		_seg_start_pos = current_pos
		_seg_target_pos = target_world
		var flat_d := Vector2(target_world.x - current_pos.x, target_world.z - current_pos.z).length()
		_seg_len = maxf(0.05, flat_d)
		_seg_traveled = 0.0
		_seg_active = true
		is_running = walk_path.size() >= RUN_PATH_THRESHOLD or is_running

	var move_vec := target_world - current_pos
	update_facing_from_world_dir(move_vec, cam_basis)

	# 速度曲线：最后 1 格末段柔和减速，其余平滑加速到 Walk / Run 巡航速度
	var cruise_speed: float = RUN_SPEED if is_running else WALK_SPEED
	var remaining_seg: float = maxf(0.0, _seg_len - _seg_traveled)
	var target_speed: float = cruise_speed
	if walk_path.size() == 1 and remaining_seg < 0.35:
		target_speed = maxf(1.35, cruise_speed * (0.45 + 0.55 * (remaining_seg / 0.35)))
	current_speed = lerpf(current_speed, target_speed, minf(1.0, dt * ACCEL_RATE))

	var step_dist: float = current_speed * dt
	_seg_traveled += step_dist
	var t: float = clampf(_seg_traveled / _seg_len, 0.0, 1.0)

	# 水平插值 + 高低差台阶抛物线小跳
	var nx: float = lerpf(_seg_start_pos.x, _seg_target_pos.x, t)
	var nz: float = lerpf(_seg_start_pos.z, _seg_target_pos.z, t)
	var dy_elev: float = absf(_seg_target_pos.y - _seg_start_pos.y)
	var ny: float = lerpf(_seg_start_pos.y, _seg_target_pos.y, t)
	if dy_elev > 0.14:
		var jump_boost: float = clampf(dy_elev * 0.45, 0.14, 0.38)
		ny += sin(t * PI) * jump_boost

	out["position"] = Vector3(nx, ny, nz)

	# 步伐节奏（步态弧线 + 触地帧检测）
	var freq: float = STEP_FREQ_RUN if is_running else STEP_FREQ_WALK
	step_phase += dt * freq
	var half_idx: int = int(floor(step_phase * 2.0))
	if half_idx != _last_step_half:
		_last_step_half = half_idx
		_squash_vec = Vector2(SQUASH_X, SQUASH_Y)
		out["footstep"] = true
		out["footstep_pos"] = Vector3(nx, ny, nz)

	var hop_amp: float = RUN_HOP_HEIGHT if is_running else WALK_HOP_HEIGHT
	hop_offset_y = absf(sin(step_phase * PI)) * hop_amp

	# 小跑微前倾 + 阴影随腾空缩放
	var lean_target: float = (-float(screen_right_sign) * MAX_RUN_LEAN_RAD) if is_running else (-float(screen_right_sign) * MAX_RUN_LEAN_RAD * 0.45)
	sprite_lean_z = lerpf(sprite_lean_z, lean_target, minf(1.0, dt * 12.0))
	sprite_scale = Vector3(_squash_vec.x, _squash_vec.y, 1.0)
	shadow_scale = clampf(1.0 - hop_offset_y * 1.65, 0.76, 1.0)
	shadow_alpha = clampf(0.48 - hop_offset_y * 1.2, 0.28, 0.48)

	if anim_state != "attack":
		anim_state = "run" if is_running else "walk"

	# 抵达目标格
	if t >= 0.999:
		out["position"] = target_world
		out["reached_cell"] = nxt
		walk_path.remove_at(0)
		_seg_active = false
		if walk_path.is_empty():
			is_running = false
			current_speed = 0.0
			_squash_vec = Vector2(SQUASH_X, SQUASH_Y)
			if anim_state != "attack":
				anim_state = "idle"
			out["finished"] = true

	return out
