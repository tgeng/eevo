class_name RadialGravityField
extends RefCounted

## 圆形自转飞船的径向离心重力场（纯数学计算，无场景依赖，方便冒烟测试直接调用）
## - 完好态（INTACT）：质心在 (0, 0, 0)，重力从圆心向外径向递增（核心 0.0g → 外环 ~1.0g）
## - 断裂态（FRACTURED）：右侧船壳裂离并飘向右下形成 0.0g 失重残块区；
##   剩余船体质心偏移到 (-6.5, 2.0, 0.0)，全船重力方向与强弱随之倾斜改写！

const BASE_G: float = 34.0
const SHIP_OUTER_RADIUS: float = 22.0
const CORE_RADIUS: float = 4.5
const INNER_RADIUS: float = 10.5
const MID_RADIUS: float = 16.5

const INTACT_CENTER: Vector3 = Vector3.ZERO
const FRACTURED_COM: Vector3 = Vector3(-6.5, 2.0, 0.0)

## 右侧断裂残块的视觉位移与失重判定球参数
const DETACHED_CHUNK_ANGLE_HALF_DEG: float = 22.0
const DETACHED_CHUNK_OFFSET: Vector3 = Vector3(3.0, -1.5, 0.0)
const DETACHED_ZONE_MIN_X: float = 11.5
const DETACHED_ZONE_CENTER: Vector3 = Vector3(19.0, -1.5, 0.0)
const DETACHED_ZONE_RADIUS: float = 9.5

## 相机旋转死区阈值：低于 0.15g（例如核心 0g 与最内侧极微重）时平滑锁住画面角度，不乱转
const CAMERA_DEADBAND_RATIO: float = 0.15

## D-26 太空边界约束半径（防止主角跑出飞船失联）
const INTACT_CLAMP_RADIUS: float = 21.55
const DETACHED_CLAMP_RADIUS: float = 9.2

var fractured: bool = false


## 获取当前生效的旋转质心坐标
func get_center_of_mass() -> Vector3:
	return FRACTURED_COM if fractured else INTACT_CENTER


## 获取右侧断裂残块当前的位移偏移量
func get_detached_chunk_offset() -> Vector3:
	return DETACHED_CHUNK_OFFSET if fractured else Vector3.ZERO


## 判断指定世界坐标是否处于断裂残块的 0.0g 失重区内
func is_in_detached_zone(world_pos: Vector3) -> bool:
	if not fractured:
		return false
	if world_pos.x <= DETACHED_ZONE_MIN_X:
		return false
	var d: float = Vector2(
		world_pos.x - DETACHED_ZONE_CENTER.x,
		world_pos.y - DETACHED_ZONE_CENTER.y
	).length()
	return d < DETACHED_ZONE_RADIUS


## 采样任意世界坐标处的重力信息
## 返回字典：{"strength": float, "dir": Vector3, "ratio": float, "band_name": String, "is_zero_g": bool}
func sample_gravity(world_pos: Vector3) -> Dictionary:
	# 1. 断裂态下，右舷分离残块区域直接为 0.0g 自由漂浮区
	if is_in_detached_zone(world_pos):
		return {
			"strength": 0.0,
			"dir": Vector3.ZERO,
			"ratio": 0.0,
			"band_name": "断裂残块 0.0g（失重区）",
			"is_zero_g": true,
		}

	var center: Vector3 = get_center_of_mass()
	var xy := Vector2(world_pos.x - center.x, world_pos.y - center.y)
	var dist: float = xy.length()

	# 2. 核心 0.0g 区（完好时围绕圆心，断裂时跟随新质心偏移）
	if dist < CORE_RADIUS:
		return {
			"strength": 0.0,
			"dir": Vector3.ZERO,
			"ratio": 0.0,
			"band_name": "核心 0.0g（自由漂浮）",
			"is_zero_g": true,
		}

	# 3. 离心重力向外指向（从质心背离方向）
	var dir_2d: Vector2 = xy / dist
	var dir := Vector3(dir_2d.x, dir_2d.y, 0.0)
	var ratio: float = 0.0
	var band_name: String = ""

	if dist < INNER_RADIUS:
		var t_inner: float = (dist - CORE_RADIUS) / (INNER_RADIUS - CORE_RADIUS)
		ratio = lerpf(0.12, 0.30, t_inner)
		band_name = "内环微重"
	elif dist < MID_RADIUS:
		var t_mid: float = (dist - INNER_RADIUS) / (MID_RADIUS - INNER_RADIUS)
		ratio = lerpf(0.35, 0.70, t_mid)
		band_name = "中环低重"
	else:
		var t_outer: float = clampf((dist - MID_RADIUS) / (SHIP_OUTER_RADIUS - MID_RADIUS), 0.0, 1.0)
		ratio = lerpf(0.75, 1.0, t_outer)
		band_name = "外环常重"

	return {
		"strength": ratio * BASE_G,
		"dir": dir,
		"ratio": ratio,
		"band_name": band_name,
		"is_zero_g": false,
	}


## 按重力强度返回 G+E 色板提示色，供环带标线、箭头与 HUD 复用
static func get_band_color(ratio: float, is_zero_g: bool, is_detached: bool = false) -> Color:
	if is_detached:
		return Color(0.98, 0.68, 0.30, 1.0)
	if is_zero_g or ratio < 0.01:
		return Color(1.0, 0.84, 0.36, 1.0)
	if ratio < 0.32:
		return Color(0.48, 0.86, 0.94, 1.0)
	if ratio < 0.72:
		return Color(0.24, 0.72, 0.74, 1.0)
	return Color(0.84, 0.68, 0.34, 1.0)


## D-26 硬边界约束：保证主角永远留在飞船主体或断裂残块范围内，不飞丢进太空
func clamp_inside_ship(world_pos: Vector3) -> Vector3:
	var xy := Vector2(world_pos.x, world_pos.y)
	var hull_dist: float = xy.length()

	if not fractured:
		if hull_dist > INTACT_CLAMP_RADIUS:
			var clamped_xy: Vector2 = xy.normalized() * INTACT_CLAMP_RADIUS
			return Vector3(clamped_xy.x, clamped_xy.y, 0.0)
		return Vector3(xy.x, xy.y, 0.0)

	# 断裂态：允许在主船体圆域 与 右舷断裂残块失重球域 的并集内自由跳跃穿行
	var chunk_center_2d := Vector2(DETACHED_ZONE_CENTER.x, DETACHED_ZONE_CENTER.y)
	var chunk_rel: Vector2 = xy - chunk_center_2d
	var chunk_dist: float = chunk_rel.length()

	if hull_dist <= INTACT_CLAMP_RADIUS or chunk_dist <= DETACHED_CLAMP_RADIUS:
		return Vector3(xy.x, xy.y, 0.0)

	# 超出两个圆域时，拉回距离更近的那一个边界
	var hull_excess: float = hull_dist - INTACT_CLAMP_RADIUS
	var chunk_excess: float = chunk_dist - DETACHED_CLAMP_RADIUS
	if chunk_excess < hull_excess and chunk_dist > 0.001:
		var clamped_chunk: Vector2 = chunk_center_2d + (chunk_rel / chunk_dist) * DETACHED_CLAMP_RADIUS
		return Vector3(clamped_chunk.x, clamped_chunk.y, 0.0)
	var clamped_hull: Vector2 = (xy / maxf(hull_dist, 0.001)) * INTACT_CLAMP_RADIUS
	return Vector3(clamped_hull.x, clamped_hull.y, 0.0)
