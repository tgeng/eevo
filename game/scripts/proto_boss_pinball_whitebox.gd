extends Node3D

## #1 Boss「38×22m 宏大双层弹球试航大厅」（F6）总控脚本
## 严守 D-67（堆料模块化）与 D-68（无拨板 Flippers / 按住 B 才吃弹射 / 仅 B+LB 开启 Boss 可弹射态）！
##
## 数据驱动生成 10 大类、共 40 个真实可互动模块化机关（零千行复制粘贴 .tscn）：
##  1. 10 颗赤铜圆蘑菇撞柱（左 3 + 中顶 4 + 右 3，留清 y < 4.5 主格斗走廊；五声音阶，单波上限 14）
##  2.  4 块橙边斜角导流板（顶 ±45° 折向顶钟、底 ∓28° 漏斗回流中场，绝无拨板！）
##  3.  2 块中低三角弹射板 Slingshots（25 m/s 斜弹中场，+6 蓝 / Boss 1 伤）
##  4.  2 块左右青瓷「只弹玩家」回蓝弹簧板（(±18.6, 7.0)，按 B 弹 26 m/s + +35 蓝）
##  5.  4 组高处锻铁「只弹 Boss」破甲灯靶（2 盏升 12 HP/7s，4 盏全亮升 16 HP/8s！）
##  6.  6 个高速旋转风车叶 Spinners（高速连穿疯狂旋转跳连击 + 1 HP/狂热 2 HP + +5 蓝）
##  7.  4 枚成排坠落靶标 Drop Targets（X/J、D-60、B、Boss 均能打倒；全倒 +1 爆槽+满蓝+全屋金灯 18s 重置）
##  8.  2 块 BRITTLE 乳白脆玻璃护壁（保护左上/右上金库与 4 颗回蓝能量珠，R 重打复原）
##  9.  2 处底槽热蒸汽喷口 Vent Geysers + 1 块底中青蓝软弹簧垫（vy=15, +15 蓝）
## 10.  1 口顶棚巨型 JACKPOT 金钟（10~16 HP 仍封顶 18 HP）+ 2 口伴鸣小金钟（4 HP 共鸣波）
## 另附：2 个高处非阻挡 one_way 钢制落脚跳台 + 5 座旋转巨型古铜齿轮 + 4 道天窗斜阳 + 动态防晕跟镜！

const HALL_MIN_X: float = -19.0
const HALL_MAX_X: float = 19.0
const HALL_MIN_Y: float = 0.0
const HALL_MAX_Y: float = 22.0
const HALL_OUTER_MIN_X: float = -20.5
const HALL_OUTER_MAX_X: float = 20.5
const HALL_OUTER_MIN_Y: float = -1.5
const HALL_OUTER_MAX_Y: float = 23.5
const HALL_CENTER := Vector3(0.0, 10.5, 0.0)

# 动态防晕镜头参数（平时跟镜 z=24.5 ↔ 狂欢拉远全景 z=35.0，拉远快/收回慢 + 0.8s 滞回防抖）
const CAM_FOV_DEG: float = 42.0
const CAM_BATTLE_Z: float = 24.5
const CAM_PANORAMA_Z: float = 35.0
const CAM_PANORAMA_POS := Vector3(0.0, 10.8, CAM_PANORAMA_Z)
const CAM_ZOOM_OUT_TIME: float = 0.35
const CAM_ZOOM_IN_TIME: float = 0.65
const CAM_ZOOM_HYSTERESIS: float = 0.80

# 1. 10 颗赤铜圆蘑菇撞柱（左 3 + 中顶 4 + 右 3，净间距 >= 2.6m 防卡球，留清底层 y < 4.5）
const BUMPER_POSITIONS: Array[Vector3] = [
	# 左星群（3）
	Vector3(-12.6, 11.8, 0.0),
	Vector3(-8.6, 14.0, 0.0),
	Vector3(-12.6, 16.4, 0.0),
	# 中顶星群（4）
	Vector3(-4.8, 12.4, 0.0),
	Vector3(4.8, 12.4, 0.0),
	Vector3(0.0, 14.2, 0.0),
	Vector3(0.0, 9.0, 0.0),
	# 右星群（3）
	Vector3(12.6, 11.8, 0.0),
	Vector3(8.6, 14.0, 0.0),
	Vector3(12.6, 16.4, 0.0),
]
const BUMPER_RADIUS: float = 0.90
const BUMPER_COOLDOWN: float = 0.14
const BUMPER_WAVE_HIT_CAP: int = 14

# 2. 4 块橙边斜角导流板（1:1 对齐 StaticBody3D 与 Boss 解析反弹参数）
const DEFLECTOR_SPECS: Array[Dictionary] = [
	{
		"name": "DeflectorTopL",
		"center": Vector3(-17.457, 20.457, 0.0),
		"normal": Vector3(0.707107, -0.707107, 0.0),
		"tangent": Vector3(0.707107, 0.707107, 0.0),
		"half_len": 3.20,
		"half_thick": 1.00,
		"rot_z": 0.785398,
		"trim_side": -1.0,
	},
	{
		"name": "DeflectorTopR",
		"center": Vector3(17.457, 20.457, 0.0),
		"normal": Vector3(-0.707107, -0.707107, 0.0),
		"tangent": Vector3(0.707107, -0.707107, 0.0),
		"half_len": 3.20,
		"half_thick": 1.00,
		"rot_z": -0.785398,
		"trim_side": -1.0,
	},
	{
		"name": "DeflectorBotL",
		"center": Vector3(-17.669, 0.167, 0.0),
		"normal": Vector3(0.469472, 0.882948, 0.0),
		"tangent": Vector3(0.882948, -0.469472, 0.0),
		"half_len": 2.60,
		"half_thick": 1.00,
		"rot_z": -0.488692,
		"trim_side": 1.0,
	},
	{
		"name": "DeflectorBotR",
		"center": Vector3(17.669, 0.167, 0.0),
		"normal": Vector3(-0.469472, 0.882948, 0.0),
		"tangent": Vector3(0.882948, 0.469472, 0.0),
		"half_len": 2.60,
		"half_thick": 1.00,
		"rot_z": 0.488692,
		"trim_side": 1.0,
	},
]

# 3. 2 块中低三角弹射板 Slingshots（底缘 y=4.55，留清底层主格斗走廊）
const SLINGSHOT_POSITIONS: Array[Vector3] = [
	Vector3(-10.2, 5.3, 0.0),
	Vector3(10.2, 5.3, 0.0),
]
const SLINGSHOT_SPEED: float = 25.0
const SLINGSHOT_COOLDOWN: float = 0.18
const SLINGSHOT_ENERGY_GAIN: float = 6.0

# 4. 2 块左右青瓷「只弹玩家」回蓝弹簧板（x = ±18.6, y = 7.0）
const PLAYER_SPRING_POSITIONS: Array[Vector3] = [
	Vector3(-18.6, 7.0, 0.0),
	Vector3(18.6, 7.0, 0.0),
]
const PLAYER_SPRING_HALF_SIZE := Vector2(0.45, 1.55)
const PLAYER_SPRING_SPEED: float = 26.0
const PLAYER_SPRING_ENERGY: float = 35.0
const PLAYER_SPRING_COOLDOWN: float = 0.22

# 5. 4 组高处锻铁「只弹 Boss」破甲灯靶（左右各 2 盏）
const BOSS_TARGET_POSITIONS: Array[Vector3] = [
	Vector3(-16.8, 10.6, 0.0),
	Vector3(-16.8, 14.2, 0.0),
	Vector3(16.8, 10.6, 0.0),
	Vector3(16.8, 14.2, 0.0),
]
const BOSS_TARGET_RADIUS: float = 0.90
const BOSS_TARGET_COOLDOWN: float = 0.32
const BOSS_TARGET_DAMAGE: int = 2
const BOSS_TARGET_FEVER_DAMAGE: int = 3

# 6. 6 个高速旋转风车叶 Spinners
const SPINNER_POSITIONS: Array[Vector3] = [
	Vector3(-14.6, 18.0, 0.0),
	Vector3(-10.2, 18.0, 0.0),
	Vector3(-4.8, 16.4, 0.0),
	Vector3(4.8, 16.4, 0.0),
	Vector3(10.2, 18.0, 0.0),
	Vector3(14.6, 18.0, 0.0),
]
const SPINNER_RADIUS: float = 0.95
const SPINNER_COOLDOWN: float = 0.26
const SPINNER_ENERGY_GAIN: float = 5.0

# 7. 4 枚成排坠落靶标 Drop Targets（全倒后 +1 爆槽 + 满蓝 + 18s 全屋金灯并自动弹起重置）
const DROP_TARGET_POSITIONS: Array[Vector3] = [
	Vector3(-15.2, 7.4, 0.0),
	Vector3(-13.2, 7.4, 0.0),
	Vector3(13.2, 7.4, 0.0),
	Vector3(15.2, 7.4, 0.0),
]
const DROP_TARGET_HALF_SIZE := Vector2(0.58, 0.85)
const DROP_RESET_DURATION: float = 18.0

# 8. 2 块 BRITTLE 乳白脆玻璃护壁（护在左上/右上顶空小金库前）+ 4 颗金库回蓝能量珠
const BRITTLE_VAULT_SPECS: Array[Dictionary] = [
	{"name": "BrittleVaultL", "pos": Vector3(-12.4, 19.6, 0.0), "size": Vector3(0.48, 2.8, 2.2)},
	{"name": "BrittleVaultR", "pos": Vector3(12.4, 19.6, 0.0), "size": Vector3(0.48, 2.8, 2.2)},
]
const VAULT_ORB_POSITIONS: Array[Vector3] = [
	Vector3(-14.1, 19.6, 0.0),
	Vector3(-15.4, 18.9, 0.0),
	Vector3(14.1, 19.6, 0.0),
	Vector3(15.4, 18.9, 0.0),
]

# 9. 2 处底槽热蒸汽喷口 + 1 块底中青蓝软弹簧垫
const VENT_POSITIONS: Array[Vector3] = [
	Vector3(-9.5, 0.24, 0.0),
	Vector3(9.5, 0.24, 0.0),
]
const VENT_HALF_W: float = 1.15
const VENT_LAUNCH_VY_PLAYER: float = 26.5
const VENT_LAUNCH_VY_BOSS: float = 24.5

const SPRING_PAD_POS := Vector3(0.0, 0.24, 0.0)
const SPRING_PAD_HALF_W: float = 2.20
const SPRING_PAD_VY: float = 15.0

# 10. 1 口顶棚巨型 JACKPOT 金钟 + 2 口伴鸣小金钟
const JACKPOT_POS := Vector3(0.0, 19.2, 0.0)
const JACKPOT_RADIUS: float = 1.48
const JACKPOT_COOLDOWN: float = 3.6
const JACKPOT_DAMAGE_BASE: int = 10
const JACKPOT_DAMAGE_PAIR: int = 12
const JACKPOT_DAMAGE_ALL: int = 16
const JACKPOT_HITSTOP: float = 0.09
const JACKPOT_PARTICLE_CAP: int = 20
const FEVER_DURATION_BASE: float = 6.0
const FEVER_DURATION_PAIR: float = 7.0
const FEVER_DURATION_ALL: float = 8.0

const MINI_BELL_POSITIONS: Array[Vector3] = [
	Vector3(-6.5, 18.0, 0.0),
	Vector3(6.5, 18.0, 0.0),
]
const MINI_BELL_RADIUS: float = 0.92
const MINI_BELL_COOLDOWN: float = 1.10
const MINI_BELL_DAMAGE: int = 4

# 2 个高处非阻挡 one_way 钢制落脚跳台（方便玩家上台 X/J 打坠落靶/躲震波，绝不挡 Boss！）
const ONEWAY_PLATFORM_SPECS: Array[Dictionary] = [
	{"name": "SteelPlatformL", "pos": Vector3(-14.4, 5.6, 0.0), "size": Vector3(3.8, 0.26, 2.2)},
	{"name": "SteelPlatformR", "pos": Vector3(14.4, 5.6, 0.0), "size": Vector3(3.8, 0.26, 2.2)},
]

# 11. 3 条长弯轨道 → 高空瞄准发射炮筒（数据驱动挂载，避开 EscapeZone(-17.2,16.4) / BrittleVault(±12.4,19.6) / JackpotBell(0,19.2)！）
const RAIL_CANNON_SPECS: Array[Dictionary] = [
	{
		"id": &"rail_l",
		"name": "RailCannon_L",
		"display_name": "左翼回旋炮",
		"waypoints": [
			Vector2(-16.8, 3.8),
			Vector2(-18.0, 5.6),
			Vector2(-18.1, 8.2),
			Vector2(-15.2, 9.6),
			Vector2(-14.7, 11.8),
			Vector2(-14.8, 13.8),
			Vector2(-13.2, 14.4),
			Vector2(-11.2, 13.8),
		],
		"node_count": 9,
		"roll_duration": 0.82,
		"aim_duration": 1.10,
		"fire_speed": 36.0,
		"damage": 10,
		"cooldown": 11.0,
		"accent_color": Color(0.32, 0.94, 1.0),
	},
	{
		"id": &"rail_r",
		"name": "RailCannon_R",
		"display_name": "右翼回旋炮",
		"waypoints": [
			Vector2(16.8, 3.8),
			Vector2(18.0, 5.5),
			Vector2(18.1, 8.2),
			Vector2(15.2, 9.6),
			Vector2(14.7, 12.1),
			Vector2(14.6, 14.2),
			Vector2(13.0, 14.5),
			Vector2(11.2, 13.8),
		],
		"node_count": 9,
		"roll_duration": 0.82,
		"aim_duration": 1.10,
		"fire_speed": 36.0,
		"damage": 10,
		"cooldown": 11.0,
		"accent_color": Color(0.38, 0.96, 0.88),
	},
	{
		"id": &"rail_top",
		"name": "RailCannon_Top",
		"display_name": "天穹王牌主炮",
		"waypoints": [
			Vector2(0.0, 12.2),
			Vector2(-3.2, 11.0),
			Vector2(-7.6, 11.2),
			Vector2(-7.8, 15.8),
			Vector2(-3.4, 15.5),
			Vector2(0.0, 15.4),
			Vector2(3.4, 15.5),
			Vector2(7.8, 15.8),
			Vector2(8.8, 16.8),
			Vector2(3.0, 17.3),
			Vector2(0.0, 16.4),
		],
		"node_count": 11,
		"roll_duration": 0.95,
		"aim_duration": 1.10,
		"fire_speed": 38.0,
		"damage": 14,
		"cooldown": 14.0,
		"accent_color": Color(1.0, 0.86, 0.28),
	},
]

const STUCK_TIME_LIMIT: float = 0.35
const STUCK_DISP_LIMIT: float = 0.25
const BASE_PLAYER_GRAVITY: float = 34.0
const INTRO_DEMO_DURATION: float = 1.30

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossPinballBeetle = $BossPinballBeetle
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D

@onready var hall_decor_root: Node3D = $HallDecor
@onready var deflector_root: Node3D = $PinballParts/Deflectors
@onready var bumper_root: Node3D = $PinballParts/Bumpers
@onready var slingshot_root: Node3D = $PinballParts/Slingshots
@onready var player_spring_root: Node3D = $PinballParts/PlayerSpringWalls
@onready var boss_target_root: Node3D = $PinballParts/BossTargets
@onready var spinner_root: Node3D = $PinballParts/Spinners
@onready var drop_target_root: Node3D = $PinballParts/DropTargets
@onready var brittle_glass_root: Node3D = $PinballParts/BrittleGlass
@onready var vent_root: Node3D = $PinballParts/VentGeysers
@onready var spring_pad_root: Node3D = $PinballParts/SpringPads
@onready var mini_bell_root: Node3D = $PinballParts/MiniBells
@onready var vault_orb_root: Node3D = $PinballParts/VaultOrbs
@onready var oneway_root: Node3D = $PinballParts/OneWayPlatforms
@onready var jackpot_bell: Node3D = $PinballParts/JackpotBell
@onready var escape_door_area: Area3D = $PinballParts/EscapeZone

# HUD 节点
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var combo_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/ComboLabel
@onready var target_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/TargetLabel
@onready var drop_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/DropLabel
@onready var fever_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/FeverLabel
@onready var jackpot_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/JackpotLabel
@onready var rail_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/RailLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var top_banner: PanelContainer = $HUD/TopBanner
@onready var top_banner_label: Label = $HUD/TopBanner/BannerLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 机关运行态（供冒烟测试与 HUD 精确查核）
var chamber_gravity_ratio: float = 1.0
var chamber_in_vacuum: bool = false
var intro_demo_timer: float = 0.0
var intro_demo_triggered: bool = false
var _player_in_escape_zone: bool = false
var _hitstop_gen: int = 0
var _bumper_intro_wave_idx: int = -1
var bumper_hits_this_wave: int = 0
var jackpot_cooldown_timer: float = 0.0
var jackpot_boost_tier: int = 0 # 0=基础(10/6s), 1=双灯(12/7s), 2=四灯全亮(16/8s)
var fever_timer: float = 0.0
var jackpot_hit_count: int = 0
var mini_bell_hit_count: int = 0
var last_jackpot_damage: int = 0
var last_jackpot_fever_dur: float = 0.0
var last_jackpot_particle_count: int = 0
var slingshot_hit_count: int = 0
var player_spring_hit_count: int = 0
var spinner_hit_count: int = 0
var vent_launch_count: int = 0
var target_lit: Array[bool] = [false, false, false, false]
var target_boost_triggers: int = 0
var drop_down: Array[bool] = [false, false, false, false]
var drop_bonus_timer: float = 0.0
var drop_clear_count: int = 0
var player_stuck_rescues: int = 0

# 动态镜头运行态
var cam_zoom_t: float = 0.0
var cam_zoom_hold_timer: float = 0.0
var cam_panorama_active: bool = false

var _bumper_nodes: Array[Node3D] = []
var _bumper_mats: Array[StandardMaterial3D] = []
var _bumper_player_cd: Array[float] = []
var _bumper_boss_cd: Array[float] = []
var _bumper_pass_cd: Array[float] = []

var _slingshot_nodes: Array[Node3D] = []
var _slingshot_strip_mats: Array[StandardMaterial3D] = []
var _slingshot_player_cd: Array[float] = [0.0, 0.0]
var _slingshot_boss_cd: Array[float] = [0.0, 0.0]
var _slingshot_pass_cd: Array[float] = [0.0, 0.0]
var _slingshot_specs: Array[Dictionary] = []

var _player_spring_nodes: Array[Node3D] = []
var _player_spring_cd: Array[float] = [0.0, 0.0]

var _target_nodes: Array[Node3D] = []
var _target_bulb_mats: Array[Array] = []
var _target_boss_cd: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _target_flash_timer: float = 0.0

var _spinner_blades: Array[Node3D] = []
var _spinner_vel: Array[float] = []
var _spinner_player_cd: Array[float] = []
var _spinner_boss_cd: Array[float] = []
var _spinner_proj_cd: Array[float] = []

var _drop_visuals: Array[Node3D] = []
var _drop_mats: Array[StandardMaterial3D] = []
var _drop_hit_cd: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _prev_player_attack_cd: float = 0.0

var _brittle_walls: Array[WallSurface] = []
var _vault_orbs: Array[EnergyOrb] = []
var _vent_nodes: Array[Node3D] = []
var _vent_player_cd: Array[float] = [0.0, 0.0]
var _vent_boss_cd: Array[float] = [0.0, 0.0]
var _vent_steam_timer: float = 0.0
var _spring_pad_node: Node3D = null
var _spring_cd_player: float = 0.0
var _spring_cd_boss: float = 0.0

var _mini_bell_nodes: Array[Node3D] = []
var _mini_bell_mats: Array[StandardMaterial3D] = []
var _mini_bell_cd: Array[float] = [0.0, 0.0]

var _oneway_bodies: Array[Dictionary] = []
var _rail_cannons: Array[PinballRailCannon] = []
var _rail_cannons_root: Node3D = null

var _gear_nodes: Array[Node3D] = []
var _gear_speeds: Array[float] = []
var _guide_dash_mats: Array[StandardMaterial3D] = []
var _guide_phase: float = 0.0

var _jackpot_mat: StandardMaterial3D = null
var _jackpot_ring_mat: StandardMaterial3D = null
var _player_stuck_timer: float = 0.0
var _player_stuck_anchor: Vector3 = Vector3.ZERO
var _sys_font: SystemFont = null
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.16
var _hitstop_active: bool = false
var _hp_pips: Array[ColorRect] = []
var _base_light_color: Color = Color(1.0, 0.95, 0.86)
var _base_light_energy: float = 1.24


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_build_hp_pips()
	_build_deflectors()
	_build_bumpers()
	_build_slingshots()
	_build_player_spring_walls()
	_build_boss_targets()
	_build_spinners()
	_build_drop_targets()
	_build_brittle_vaults()
	_build_vents_and_spring_pad()
	_build_jackpot_and_mini_bells()
	_build_oneway_platforms()
	_build_rail_cannons()
	_build_hall_decor()
	_apply_cjk_system_font()

	if hall_light != null:
		_base_light_color = hall_light.light_color
		_base_light_energy = hall_light.light_energy

	player.audio_chime = audio_chime
	# Y 键归还给自由敲钟，严禁劫持成拨板！
	player.flipper_override_active = false
	player.respawn_position = Vector3(-8.4, 0.85, 0.0)
	player.stats_changed.connect(_refresh_player_hud)
	player.state_feedback.connect(_show_toast)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.hitstop_requested.connect(_on_hitstop)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	boss.audio_chime = audio_chime
	boss.set_player_ref(player)
	boss.set_arena_deflectors(DEFLECTOR_SPECS)
	boss.hp_changed.connect(_on_boss_hp_changed)
	boss.phase_changed.connect(_on_boss_phase_changed)
	boss.heavy_clash_started.connect(_on_heavy_clash_started)
	boss.defeated_signal.connect(_on_boss_defeated)
	boss.boss_feedback.connect(_show_toast)
	boss.camera_shake_requested.connect(_on_camera_shake)
	boss.hitstop_requested.connect(_on_hitstop)

	if escape_door_area != null:
		escape_door_area.body_entered.connect(_on_escape_zone_entered)
		escape_door_area.body_exited.connect(_on_escape_zone_exited)
	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_refresh_player_hud()
	_refresh_boss_hud()
	_start_intro_demo()
	_show_toast("主反击：红激光按 B+LB 借满屋机关爆弹（18 伤）· 跳进发光轨道炮 10/14 伤！", Color(0.35, 0.96, 1.0))


func _exit_tree() -> void:
	PinballRailCannon.force_abort_active(false)
	Engine.time_scale = 1.0


func get_interactive_organ_counts() -> Dictionary:
	return {
		"bumpers": _bumper_nodes.size(),
		"deflectors": deflector_root.get_child_count() if deflector_root != null else 0,
		"slingshots": _slingshot_nodes.size(),
		"player_springs": _player_spring_nodes.size(),
		"boss_targets": _target_nodes.size(),
		"spinners": _spinner_blades.size(),
		"drop_targets": _drop_visuals.size(),
		"brittle_glass": _brittle_walls.size(),
		"vent_geysers": _vent_nodes.size(),
		"spring_pads": 1 if _spring_pad_node != null else 0,
		"jackpot_bell": 1 if jackpot_bell != null else 0,
		"mini_bells": _mini_bell_nodes.size(),
		"rail_cannons": _rail_cannons.size(),
	}


func get_total_interactive_organs() -> int:
	var counts: Dictionary = get_interactive_organ_counts()
	var total: int = 0
	for k in counts.keys():
		total += int(counts[k])
	return total


func _physics_process(delta: float) -> void:
	_tick_arena_timers(delta)
	_update_oneway_platforms()
	_check_bumpers()
	_check_slingshots()
	_check_player_spring_walls()
	_check_boss_targets()
	_check_spinners()
	_check_drop_targets()
	_check_brittle_vaults_boss()
	_check_vents_and_spring_pad()
	_check_mini_bells()
	_check_jackpot_bell()
	_check_player_anti_stuck(delta)


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_visuals(delta)

	if boss != null and boss_state_label != null:
		boss_state_label.text = boss.get_state_label()
	_refresh_top_banner()
	_refresh_meta_hud()

	# D-77 仪式退门：站在高位退门区内主动敲 Y（钟）才会脱战，彻底杜绝走位/弹飞误触！
	if _player_in_escape_zone and Input.is_action_just_pressed(&"chime") and not PinballRailCannon.is_any_capturing() and not player.is_pinball_rally_active():
		escape_reset()
		return

	if intro_demo_timer > 0.0:
		_tick_intro_demo(delta)

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer == 0.0:
			toast_label.text = ""

	if _quit_confirm_timer > 0.0:
		_quit_confirm_timer = maxf(0.0, _quit_confirm_timer - delta)

	if Input.is_action_just_pressed(&"pause"):
		if _quit_confirm_timer > 0.0:
			get_tree().quit()
			return
		_quit_confirm_timer = 1.5
		_show_toast("1.5 秒内再按一次 Esc / Start 退出（脱战回血请按 T）", Color(1.0, 0.82, 0.36))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.physical_keycode == KEY_R:
		full_retry_reset()
		get_viewport().set_input_as_handled()
	elif ke.physical_keycode == KEY_T:
		escape_reset()
		get_viewport().set_input_as_handled()


func _tick_arena_timers(delta: float) -> void:
	for i in range(_bumper_player_cd.size()):
		_bumper_player_cd[i] = maxf(0.0, _bumper_player_cd[i] - delta)
		_bumper_boss_cd[i] = maxf(0.0, _bumper_boss_cd[i] - delta)
		_bumper_pass_cd[i] = maxf(0.0, _bumper_pass_cd[i] - delta)
	for i in range(_slingshot_player_cd.size()):
		_slingshot_player_cd[i] = maxf(0.0, _slingshot_player_cd[i] - delta)
		_slingshot_boss_cd[i] = maxf(0.0, _slingshot_boss_cd[i] - delta)
		_slingshot_pass_cd[i] = maxf(0.0, _slingshot_pass_cd[i] - delta)
	for i in range(_player_spring_cd.size()):
		_player_spring_cd[i] = maxf(0.0, _player_spring_cd[i] - delta)
	for i in range(_target_boss_cd.size()):
		_target_boss_cd[i] = maxf(0.0, _target_boss_cd[i] - delta)
	for i in range(_spinner_player_cd.size()):
		_spinner_player_cd[i] = maxf(0.0, _spinner_player_cd[i] - delta)
		_spinner_boss_cd[i] = maxf(0.0, _spinner_boss_cd[i] - delta)
		_spinner_proj_cd[i] = maxf(0.0, _spinner_proj_cd[i] - delta)
	for i in range(_drop_hit_cd.size()):
		_drop_hit_cd[i] = maxf(0.0, _drop_hit_cd[i] - delta)
	for i in range(_vent_player_cd.size()):
		_vent_player_cd[i] = maxf(0.0, _vent_player_cd[i] - delta)
		_vent_boss_cd[i] = maxf(0.0, _vent_boss_cd[i] - delta)
	for i in range(_mini_bell_cd.size()):
		_mini_bell_cd[i] = maxf(0.0, _mini_bell_cd[i] - delta)

	_target_flash_timer = maxf(0.0, _target_flash_timer - delta)
	jackpot_cooldown_timer = maxf(0.0, jackpot_cooldown_timer - delta)
	fever_timer = maxf(0.0, fever_timer - delta)
	_spring_cd_player = maxf(0.0, _spring_cd_player - delta)
	_spring_cd_boss = maxf(0.0, _spring_cd_boss - delta)

	if drop_bonus_timer > 0.0:
		drop_bonus_timer = maxf(0.0, drop_bonus_timer - delta)
		if drop_bonus_timer == 0.0:
			reset_drop_targets()
			_show_toast("4 枚坠落靶已自动弹起重置！", Color(0.96, 0.86, 0.36))


func _on_heavy_clash_started(_b_vel: Vector3, _p_vel: Vector3) -> void:
	bumper_hits_this_wave = 0
	_player_stuck_timer = 0.0
	_player_stuck_anchor = player.global_position
	# 立即开启全景拉远锁定
	cam_panorama_active = true
	cam_zoom_hold_timer = CAM_ZOOM_HYSTERESIS
	_refresh_meta_hud()


## 规则 1（玩家被动弹射）：按住 B 且有真实初速度才会被弹球机关弹射（原地站着按 B 绝不弹！轨道炮接管期间屏蔽）
func _can_player_bounce(min_speed: float = EevoPlayer.PLAYER_BOUNCE_MIN_SPEED, min_down_speed: float = 0.0) -> bool:
	if PinballRailCannon.is_any_capturing():
		return false
	return player != null and player.can_bounce_off_pad(min_speed, min_down_speed)


## 规则 2（Boss 弹射）：唯有被玩家 B+LB 重钟弹反打进 pinball_vulnerable 才吃整屋弹球机关
func _can_boss_bounce() -> bool:
	return boss != null and boss.is_pinball_vulnerable()


## 兼容外部/测试调用的单一真相源入口：等价于 _can_player_bounce()
func is_player_bounceable() -> bool:
	return _can_player_bounce()


## ── 1. 构建 10 颗赤铜圆蘑菇撞柱（3 + 4 + 3）──
func _build_bumpers() -> void:
	if bumper_root == null:
		return
	_bumper_nodes.clear()
	_bumper_mats.clear()
	_bumper_player_cd.clear()
	_bumper_boss_cd.clear()
	_bumper_pass_cd.clear()

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.30)
	brass_mat.metallic = 0.80
	brass_mat.roughness = 0.26

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.82, 0.34)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.78, 0.26)
	ring_mat.emission_energy_multiplier = 1.0

	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.40
	stem_mesh.bottom_radius = 0.50
	stem_mesh.height = 0.90
	stem_mesh.radial_segments = 18

	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = BUMPER_RADIUS
	cap_mesh.bottom_radius = BUMPER_RADIUS
	cap_mesh.height = 0.46
	cap_mesh.radial_segments = 24

	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 0.56
	halo_mesh.outer_radius = 0.68
	halo_mesh.rings = 24
	halo_mesh.ring_segments = 8

	for i in range(BUMPER_POSITIONS.size()):
		var n := Node3D.new()
		n.name = "Bumper_%d" % i
		n.position = BUMPER_POSITIONS[i]
		bumper_root.add_child(n)

		var stem := MeshInstance3D.new()
		stem.mesh = stem_mesh
		stem.position = Vector3(0.0, 0.0, -0.45)
		stem.rotation.x = PI * 0.5
		stem.set_surface_override_material(0, brass_mat)
		n.add_child(stem)

		var cap := MeshInstance3D.new()
		cap.name = "Cap"
		cap.mesh = cap_mesh
		cap.rotation.x = PI * 0.5
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.86, 0.36, 0.18)
		cmat.metallic = 0.58
		cmat.roughness = 0.28
		cmat.emission_enabled = true
		cmat.emission = Color(0.95, 0.42, 0.16)
		cmat.emission_energy_multiplier = 0.65
		cap.set_surface_override_material(0, cmat)
		n.add_child(cap)

		var halo := MeshInstance3D.new()
		halo.mesh = halo_mesh
		halo.position = Vector3(0.0, 0.0, 0.25)
		halo.rotation.x = PI * 0.5
		halo.set_surface_override_material(0, ring_mat)
		n.add_child(halo)

		_bumper_nodes.append(n)
		_bumper_mats.append(cmat)
		_bumper_player_cd.append(0.0)
		_bumper_boss_cd.append(0.0)
		_bumper_pass_cd.append(0.0)


func compute_bumper_bounce_dir(raw_dir: Vector3, apply_random: bool = true) -> Vector3:
	var d := Vector3(raw_dir.x, raw_dir.y, 0.0)
	if d.length_squared() < 0.0001:
		d = Vector3(0.0, 1.0, 0.0)
	d = d.normalized()
	if apply_random:
		d = d.rotated(Vector3.BACK, deg_to_rad(randf_range(-15.0, 15.0)))
	if absf(d.y) < 0.28:
		var sign_y: float = signf(d.y)
		if absf(sign_y) < 0.01:
			sign_y = 1.0 if randf() >= 0.4 else -1.0
		d.y = sign_y * 0.35
	return d.normalized()


func _check_bumpers() -> void:
	var p_pos := Vector3(player.global_position.x, player.global_position.y, 0.0)
	var b_pos: Vector3 = boss.get_hit_center() if boss != null else Vector3(999.0, 999.0, 0.0)
	var player_can_bounce: bool = _can_player_bounce()
	var boss_can_bounce: bool = _can_boss_bounce()
	var boss_active_dash: bool = boss != null and not boss.is_defeated and boss.is_in_active_dash()

	for i in range(BUMPER_POSITIONS.size()):
		var c: Vector3 = BUMPER_POSITIONS[i]
		if player_can_bounce and _bumper_player_cd[i] <= 0.0:
			var p_diff: Vector3 = p_pos - c
			p_diff.z = 0.0
			if p_diff.length() <= BUMPER_RADIUS + 0.48:
				apply_bumper_hit_to_player(i, p_diff)

		if not boss_can_bounce:
			if boss_active_dash and _bumper_pass_cd[i] <= 0.0:
				var pass_diff: Vector3 = b_pos - c
				pass_diff.z = 0.0
				if pass_diff.length() <= BUMPER_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
					_bumper_pass_cd[i] = 0.30
					_spawn_pass_dust(c)
			continue

		if _bumper_boss_cd[i] <= 0.0:
			var b_diff: Vector3 = b_pos - c
			b_diff.z = 0.0
			if b_diff.length() <= BUMPER_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
				apply_bumper_hit_to_boss(i, b_diff)


func apply_bumper_hit_to_player(idx: int, outward_dir: Vector3) -> bool:
	if idx < 0 or idx >= BUMPER_POSITIONS.size() or _bumper_player_cd[idx] > 0.0 or not _can_player_bounce():
		return false
	_bumper_player_cd[idx] = BUMPER_COOLDOWN
	var dir: Vector3 = compute_bumper_bounce_dir(outward_dir, true)
	var spd: float = randf_range(24.0, 26.0) if player.is_pinball_rally_active() else 17.5
	player.velocity = dir * spd
	var push_n: Vector3 = outward_dir.normalized() if outward_dir.length_squared() > 0.001 else Vector3.UP
	player.global_position = BUMPER_POSITIONS[idx] + push_n * (BUMPER_RADIUS + 0.56)
	player.global_position.z = 0.0
	_pulse_bumper(idx)

	if bumper_hits_this_wave < BUMPER_WAVE_HIT_CAP:
		bumper_hits_this_wave += 1
		player._refill_normal_energy(10.0)
		if audio_chime != null:
			audio_chime.play_bumper_pentatonic(bumper_hits_this_wave - 1)
		_refresh_meta_hud()
		return true
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	return false


func apply_bumper_hit_to_boss(idx: int, outward_dir: Vector3) -> bool:
	if idx < 0 or idx >= BUMPER_POSITIONS.size() or _bumper_boss_cd[idx] > 0.0 or not _can_boss_bounce():
		return false
	_bumper_boss_cd[idx] = BUMPER_COOLDOWN
	var dir: Vector3 = compute_bumper_bounce_dir(outward_dir, true)
	var spd: float = randf_range(24.0, 27.0)
	boss.set_pinball_velocity(dir * spd)
	var push_n: Vector3 = outward_dir.normalized() if outward_dir.length_squared() > 0.001 else Vector3.UP
	var pushed: Vector3 = BUMPER_POSITIONS[idx] + push_n * (BUMPER_RADIUS + BossPinballBeetle.PINBALL_RADIUS + 0.14)
	boss.global_position = Vector3(
		clampf(pushed.x, BossPinballBeetle.ARENA_MIN_X, BossPinballBeetle.ARENA_MAX_X),
		clampf(pushed.y - BossPinballBeetle.HIT_CENTER_OFFSET_Y, BossPinballBeetle.ARENA_MIN_Y, BossPinballBeetle.ARENA_MAX_Y),
		0.0
	)
	_pulse_bumper(idx)

	if bumper_hits_this_wave < BUMPER_WAVE_HIT_CAP:
		bumper_hits_this_wave += 1
		var dmg: int = 2 if fever_timer > 0.0 else 1
		var dealt: int = boss.apply_damage_with_phase_lock(dmg, &"bumper")
		if dealt > 0:
			boss.spawn_wave_popup("-%d 撞柱!" % dealt, Color(1.0, 0.88, 0.30))
		player._refill_normal_energy(10.0)
		if audio_chime != null:
			audio_chime.play_bumper_pentatonic(bumper_hits_this_wave - 1)
		_on_camera_shake(0.14, 0.09)
		_refresh_meta_hud()
		return true
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	return false


func _pulse_bumper(idx: int) -> void:
	if idx < 0 or idx >= _bumper_nodes.size():
		return
	var node: Node3D = _bumper_nodes[idx]
	node.scale = Vector3(1.26, 1.26, 1.15)
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## ── 2. 构建 4 块橙边斜角导流板（SOLID 背 + 柿子橙弹性包边，零拨板！）──
func _build_deflectors() -> void:
	if deflector_root == null:
		return
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.18, 0.22, 0.28)
	body_mat.metallic = 0.52
	body_mat.roughness = 0.46

	var orange_mat := StandardMaterial3D.new()
	orange_mat.albedo_color = Color(1.0, 0.50, 0.14)
	orange_mat.metallic = 0.30
	orange_mat.roughness = 0.26
	orange_mat.emission_enabled = true
	orange_mat.emission = Color(1.0, 0.46, 0.12)
	orange_mat.emission_energy_multiplier = 1.20

	for spec in DEFLECTOR_SPECS:
		var w: float = float(spec["half_len"]) * 2.0
		var h: float = float(spec["half_thick"]) * 2.0
		var body := StaticBody3D.new()
		body.name = String(spec["name"])
		body.position = spec["center"]
		body.rotation = Vector3(0.0, 0.0, float(spec["rot_z"]))
		body.set_script(preload("res://scripts/wall_surface.gd"))
		body.set("surface_kind", WallSurface.SurfaceKind.ORANGE_BOUNCE)
		deflector_root.add_child(body)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(w, h, 2.4)
		col.shape = box
		body.add_child(col)

		var vis := Node3D.new()
		vis.name = "VisualRoot"
		body.add_child(vis)

		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, 2.2)
		var bmesh := MeshInstance3D.new()
		bmesh.mesh = bm
		bmesh.set_surface_override_material(0, body_mat)
		vis.add_child(bmesh)

		var tm := BoxMesh.new()
		tm.size = Vector3(w + 0.04, 0.26, 2.34)
		var tmesh := MeshInstance3D.new()
		tmesh.mesh = tm
		tmesh.position = Vector3(0.0, float(spec["trim_side"]) * float(spec["half_thick"]), 0.0)
		tmesh.set_surface_override_material(0, orange_mat)
		vis.add_child(tmesh)


## ── 3. 构建 2 块中低三角弹射板 Slingshots ──
func _build_slingshots() -> void:
	if slingshot_root == null:
		return
	_slingshot_nodes.clear()
	_slingshot_strip_mats.clear()
	_slingshot_specs.clear()

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.24, 0.28, 0.34)
	body_mat.metallic = 0.55
	body_mat.roughness = 0.38

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.30)
	brass_mat.metallic = 0.80
	brass_mat.roughness = 0.25

	for i in range(SLINGSHOT_POSITIONS.size()):
		var pos: Vector3 = SLINGSHOT_POSITIONS[i]
		var is_left: bool = (i == 0)
		var sx: float = 1.0 if is_left else -1.0
		var p_outer_bot := Vector3(-0.85 * sx, -0.75, 0.0)
		var p_outer_top := Vector3(-0.85 * sx, 0.95, 0.0)
		var p_inner_bot := Vector3(0.95 * sx, -0.75, 0.0)
		var face_dir: Vector3 = (p_inner_bot - p_outer_top).normalized()
		var face_n := Vector3(0.686 * sx, 0.727, 0.0).normalized()

		var body := StaticBody3D.new()
		body.name = "SlingshotL" if is_left else "SlingshotR"
		body.position = pos
		body.set_script(preload("res://scripts/wall_surface.gd"))
		body.set("surface_kind", WallSurface.SurfaceKind.ORANGE_BOUNCE)
		slingshot_root.add_child(body)

		var hz: float = 0.95
		var pts := PackedVector3Array([
			p_outer_bot + Vector3(0, 0, -hz), p_outer_top + Vector3(0, 0, -hz), p_inner_bot + Vector3(0, 0, -hz),
			p_outer_bot + Vector3(0, 0, hz), p_outer_top + Vector3(0, 0, hz), p_inner_bot + Vector3(0, 0, hz),
		])
		var col := CollisionShape3D.new()
		var convex := ConvexPolygonShape3D.new()
		convex.points = pts
		col.shape = convex
		body.add_child(col)

		var visual := Node3D.new()
		visual.name = "VisualRoot"
		body.add_child(visual)

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = _build_triangle_prism_mesh(p_outer_bot, p_outer_top, p_inner_bot, hz)
		mesh_inst.set_surface_override_material(0, body_mat)
		visual.add_child(mesh_inst)

		var strip_mat := StandardMaterial3D.new()
		strip_mat.albedo_color = Color(1.0, 0.48, 0.14)
		strip_mat.emission_enabled = true
		strip_mat.emission = Color(1.0, 0.46, 0.12)
		strip_mat.emission_energy_multiplier = 1.45
		var strip := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(p_outer_top.distance_to(p_inner_bot), 0.20, hz * 2.04)
		strip.mesh = sb
		strip.position = (p_outer_top + p_inner_bot) * 0.5 + face_n * 0.06
		strip.rotation.z = atan2(face_dir.y, face_dir.x)
		strip.set_surface_override_material(0, strip_mat)
		visual.add_child(strip)

		for corner in [p_outer_bot, p_outer_top, p_inner_bot]:
			var post := MeshInstance3D.new()
			var pc := CylinderMesh.new()
			pc.top_radius = 0.14
			pc.bottom_radius = 0.14
			pc.height = hz * 2.12
			post.mesh = pc
			post.rotation.x = PI * 0.5
			post.position = corner
			post.set_surface_override_material(0, brass_mat)
			visual.add_child(post)

		_slingshot_nodes.append(visual)
		_slingshot_strip_mats.append(strip_mat)
		_slingshot_specs.append({"a": pos + p_outer_top, "b": pos + p_inner_bot, "normal": face_n})


func _build_triangle_prism_mesh(a: Vector3, b: Vector3, c: Vector3, hz: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var af := a + Vector3(0, 0, hz)
	var bf := b + Vector3(0, 0, hz)
	var cf := c + Vector3(0, 0, hz)
	var ab := a + Vector3(0, 0, -hz)
	var bb := b + Vector3(0, 0, -hz)
	var cb := c + Vector3(0, 0, -hz)
	if (b - a).cross(c - a).z >= 0.0:
		_add_tri(st, af, bf, cf)
		_add_tri(st, ab, cb, bb)
	else:
		_add_tri(st, af, cf, bf)
		_add_tri(st, ab, bb, cb)
	_add_quad(st, af, ab, bb, bf)
	_add_quad(st, bf, bb, cb, cf)
	_add_quad(st, cf, cb, ab, af)
	st.generate_normals()
	return st.commit()


func _add_tri(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3) -> void:
	st.add_vertex(v0)
	st.add_vertex(v1)
	st.add_vertex(v2)


func _add_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3) -> void:
	st.add_vertex(v0)
	st.add_vertex(v1)
	st.add_vertex(v2)
	st.add_vertex(v0)
	st.add_vertex(v2)
	st.add_vertex(v3)


func _closest_point_on_segment_xy(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab := Vector3(b.x - a.x, b.y - a.y, 0.0)
	var ap := Vector3(p.x - a.x, p.y - a.y, 0.0)
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return a
	var t: float = clampf(ap.dot(ab) / len_sq, 0.0, 1.0)
	return Vector3(a.x + ab.x * t, a.y + ab.y * t, 0.0)


func _check_slingshots() -> void:
	var p_pos := Vector3(player.global_position.x, player.global_position.y, 0.0)
	var b_pos: Vector3 = boss.get_hit_center() if boss != null else Vector3(999.0, 999.0, 0.0)
	var player_can_bounce: bool = _can_player_bounce()
	var boss_can_bounce: bool = _can_boss_bounce()
	var boss_active_dash: bool = boss != null and not boss.is_defeated and boss.is_in_active_dash()

	for i in range(_slingshot_specs.size()):
		var spec: Dictionary = _slingshot_specs[i]
		var a: Vector3 = spec["a"]
		var b: Vector3 = spec["b"]
		var n: Vector3 = spec["normal"]

		if player_can_bounce and _slingshot_player_cd[i] <= 0.0:
			var cp_p: Vector3 = _closest_point_on_segment_xy(p_pos, a, b)
			var diff_p: Vector3 = p_pos - cp_p
			if diff_p.length() <= 0.72 and diff_p.dot(n) >= -0.15:
				apply_slingshot_hit_to_player(i)

		if not boss_can_bounce:
			if boss_active_dash and _slingshot_pass_cd[i] <= 0.0:
				var cp_pass: Vector3 = _closest_point_on_segment_xy(b_pos, a, b)
				if (b_pos - cp_pass).length() <= BossPinballBeetle.PINBALL_RADIUS + 0.16:
					_slingshot_pass_cd[i] = 0.30
					_spawn_pass_dust(SLINGSHOT_POSITIONS[i])
			continue

		if _slingshot_boss_cd[i] <= 0.0:
			var cp_b: Vector3 = _closest_point_on_segment_xy(b_pos, a, b)
			var diff_b: Vector3 = b_pos - cp_b
			if diff_b.length() <= BossPinballBeetle.PINBALL_RADIUS + 0.16 and diff_b.dot(n) >= -0.25:
				apply_slingshot_hit_to_boss(i)


func apply_slingshot_hit_to_player(idx: int) -> bool:
	if idx < 0 or idx >= _slingshot_specs.size() or _slingshot_player_cd[idx] > 0.0 or not _can_player_bounce():
		return false
	_slingshot_player_cd[idx] = SLINGSHOT_COOLDOWN
	slingshot_hit_count += 1
	var n: Vector3 = _slingshot_specs[idx]["normal"]
	player.velocity = n * SLINGSHOT_SPEED
	player._refill_normal_energy(SLINGSHOT_ENERGY_GAIN)
	_flash_slingshot(idx)
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	_on_camera_shake(0.16, 0.09)
	return true


func apply_slingshot_hit_to_boss(idx: int) -> bool:
	if idx < 0 or idx >= _slingshot_specs.size() or _slingshot_boss_cd[idx] > 0.0 or not _can_boss_bounce():
		return false
	_slingshot_boss_cd[idx] = SLINGSHOT_COOLDOWN
	slingshot_hit_count += 1
	var n: Vector3 = _slingshot_specs[idx]["normal"]
	boss.set_pinball_velocity(n * SLINGSHOT_SPEED)
	var pushed: Vector3 = SLINGSHOT_POSITIONS[idx] + n * 1.45
	boss.global_position = Vector3(
		clampf(pushed.x, BossPinballBeetle.ARENA_MIN_X, BossPinballBeetle.ARENA_MAX_X),
		clampf(pushed.y - BossPinballBeetle.HIT_CENTER_OFFSET_Y, BossPinballBeetle.ARENA_MIN_Y, BossPinballBeetle.ARENA_MAX_Y),
		0.0
	)
	var dmg: int = 2 if fever_timer > 0.0 else 1
	var dealt: int = boss.apply_damage_with_phase_lock(dmg, &"slingshot")
	if dealt > 0:
		boss.spawn_wave_popup("-%d 三角弹!" % dealt, Color(1.0, 0.72, 0.24))
	player._refill_normal_energy(SLINGSHOT_ENERGY_GAIN)
	_flash_slingshot(idx)
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	_on_camera_shake(0.18, 0.10)
	return true


func _flash_slingshot(idx: int) -> void:
	if idx < 0 or idx >= _slingshot_nodes.size():
		return
	var vis: Node3D = _slingshot_nodes[idx]
	vis.scale = Vector3(1.16, 1.16, 1.08)
	var tw := create_tween()
	tw.tween_property(vis, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var mat: StandardMaterial3D = _slingshot_strip_mats[idx]
	mat.emission_energy_multiplier = 4.2
	var mtw := create_tween()
	mtw.tween_property(mat, "emission_energy_multiplier", 1.45, 0.18)


## ── 4. 构建 2 块左右青瓷「只弹玩家」回蓝弹簧板（±18.6, 7.0）──
func _build_player_spring_walls() -> void:
	if player_spring_root == null:
		return
	_player_spring_nodes.clear()

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.32, 0.90, 0.88)
	pad_mat.roughness = 0.25
	pad_mat.emission_enabled = true
	pad_mat.emission = Color(0.30, 0.94, 0.96)
	pad_mat.emission_energy_multiplier = 1.45

	var coil_mat := StandardMaterial3D.new()
	coil_mat.albedo_color = Color(0.84, 0.94, 0.96)
	coil_mat.metallic = 0.72
	coil_mat.roughness = 0.28

	for i in range(PLAYER_SPRING_POSITIONS.size()):
		var pos: Vector3 = PLAYER_SPRING_POSITIONS[i]
		var inward_x: float = 1.0 if i == 0 else -1.0
		var area := Area3D.new()
		area.name = "PlayerSpringL" if i == 0 else "PlayerSpringR"
		area.position = pos
		area.collision_layer = 0
		area.collision_mask = 0
		player_spring_root.add_child(area)

		var visual := Node3D.new()
		area.add_child(visual)

		var plate := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.36, 3.0, 2.0)
		plate.mesh = pm
		plate.set_surface_override_material(0, pad_mat)
		visual.add_child(plate)

		for cy in [-0.90, 0.0, 0.90]:
			var coil := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.14
			cm.bottom_radius = 0.14
			cm.height = 0.36
			coil.mesh = cm
			coil.rotation.z = PI * 0.5
			coil.position = Vector3(-inward_x * 0.24, cy, 0.0)
			coil.set_surface_override_material(0, coil_mat)
			visual.add_child(coil)

		var tag := Label3D.new()
		tag.text = "玩家(B)\n+35蓝"
		tag.font_size = 26
		tag.pixel_size = 0.011
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.outline_size = 6
		tag.outline_modulate = Color(0.04, 0.08, 0.12, 0.95)
		tag.modulate = Color(0.46, 0.98, 1.0)
		tag.position = Vector3(inward_x * 1.10, 0.0, 0.55)
		tag.add_to_group(&"cjk_label3d")
		visual.add_child(tag)

		_player_spring_nodes.append(visual)


func _check_player_spring_walls() -> void:
	if not _can_player_bounce():
		return
	var p := player.global_position
	for i in range(PLAYER_SPRING_POSITIONS.size()):
		if _player_spring_cd[i] > 0.0:
			continue
		var sp: Vector3 = PLAYER_SPRING_POSITIONS[i]
		if absf(p.x - sp.x) <= PLAYER_SPRING_HALF_SIZE.x + 0.45 and absf(p.y - sp.y) <= PLAYER_SPRING_HALF_SIZE.y:
			apply_player_spring_wall_hit(i)


func apply_player_spring_wall_hit(idx: int) -> bool:
	if idx < 0 or idx >= PLAYER_SPRING_POSITIONS.size() or _player_spring_cd[idx] > 0.0 or not _can_player_bounce():
		return false
	_player_spring_cd[idx] = PLAYER_SPRING_COOLDOWN
	player_spring_hit_count += 1
	var inward_x: float = 1.0 if idx == 0 else -1.0
	var launch_dir := Vector3(inward_x * 0.88, 0.47, 0.0).normalized()
	player.velocity = launch_dir * PLAYER_SPRING_SPEED
	player._refill_normal_energy(PLAYER_SPRING_ENERGY)
	player._air_dash_available = true
	if idx < _player_spring_nodes.size():
		var vis: Node3D = _player_spring_nodes[idx]
		vis.scale = Vector3(1.45, 0.90, 1.0)
		var tw := create_tween()
		tw.tween_property(vis, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if audio_chime != null:
		audio_chime.play_orb_pickup()
		audio_chime.play_bounce_boing()
	_show_toast("青瓷弹簧板！26 m/s 弹回中场 +35 蓝！", Color(0.42, 0.98, 1.0))
	return true


## ── 5. 构建 4 组高处锻铁「只弹 Boss」破甲灯靶（玩家穿透，2 亮升 12 HP，4 亮升 16 HP/8s！）──
func _build_boss_targets() -> void:
	if boss_target_root == null:
		return
	_target_nodes.clear()
	_target_bulb_mats.clear()

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.20, 0.20, 0.23)
	iron_mat.metallic = 0.85
	iron_mat.roughness = 0.34

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.86, 0.46, 0.20)
	rim_mat.metallic = 0.65
	rim_mat.roughness = 0.28

	for i in range(BOSS_TARGET_POSITIONS.size()):
		var pos: Vector3 = BOSS_TARGET_POSITIONS[i]
		var area := Area3D.new()
		area.name = "BossTarget_%d" % i
		area.position = pos
		area.collision_layer = 0
		area.collision_mask = 0
		boss_target_root.add_child(area)

		var visual := Node3D.new()
		area.add_child(visual)

		var plate := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.80
		pm.bottom_radius = 0.80
		pm.height = 0.26
		pm.radial_segments = 16
		plate.mesh = pm
		plate.rotation.x = PI * 0.5
		plate.set_surface_override_material(0, iron_mat)
		visual.add_child(plate)

		var rim := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = 0.70
		rm.outer_radius = 0.86
		rm.rings = 24
		rm.ring_segments = 8
		rim.mesh = rm
		rim.rotation.x = PI * 0.5
		rim.position = Vector3(0.0, 0.0, 0.08)
		rim.set_surface_override_material(0, rim_mat)
		visual.add_child(rim)

		var bulbs: Array[StandardMaterial3D] = []
		for bi in range(3):
			var ang: float = deg_to_rad(90.0 + float(bi) * 120.0)
			var bulb := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.19
			bm.height = 0.38
			bulb.mesh = bm
			bulb.position = Vector3(cos(ang) * 0.34, sin(ang) * 0.34, 0.18)
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(0.45, 0.26, 0.18)
			bmat.emission_enabled = true
			bmat.emission = Color(0.85, 0.38, 0.14)
			bmat.emission_energy_multiplier = 0.45
			bulb.set_surface_override_material(0, bmat)
			visual.add_child(bulb)
			bulbs.append(bmat)

		if i == 1 or i == 3:
			var tag := Label3D.new()
			tag.text = "Boss\n破甲灯"
			tag.font_size = 24
			tag.pixel_size = 0.011
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.no_depth_test = true
			tag.outline_size = 6
			tag.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
			tag.modulate = Color(1.0, 0.68, 0.28)
			tag.position = Vector3(0.0, 1.15, 0.35)
			tag.add_to_group(&"cjk_label3d")
			visual.add_child(tag)

		_target_nodes.append(visual)
		_target_bulb_mats.append(bulbs)


func _check_boss_targets() -> void:
	if not _can_boss_bounce():
		return
	var b_pos: Vector3 = boss.get_hit_center()
	for i in range(BOSS_TARGET_POSITIONS.size()):
		if _target_boss_cd[i] > 0.0:
			continue
		if (b_pos - BOSS_TARGET_POSITIONS[i]).length() <= BOSS_TARGET_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
			apply_boss_target_hit(i)


func _count_lit_targets() -> int:
	var n: int = 0
	for lit in target_lit:
		if lit:
			n += 1
	return n


func apply_boss_target_hit(idx: int) -> bool:
	if idx < 0 or idx >= BOSS_TARGET_POSITIONS.size() or _target_boss_cd[idx] > 0.0 or not _can_boss_bounce():
		return false
	_target_boss_cd[idx] = BOSS_TARGET_COOLDOWN
	target_lit[idx] = true

	var to_center: Vector3 = (HALL_CENTER - BOSS_TARGET_POSITIONS[idx]).normalized()
	boss.set_pinball_velocity(to_center * 25.0)

	var dmg: int = BOSS_TARGET_FEVER_DAMAGE if fever_timer > 0.0 else BOSS_TARGET_DAMAGE
	var dealt: int = boss.apply_damage_with_phase_lock(dmg, &"boss_target")
	if dealt > 0:
		boss.spawn_wave_popup("-%d 破甲灯!" % dealt, Color(1.0, 0.78, 0.24))

	if audio_chime != null:
		audio_chime.play_iron_clang()
		audio_chime.play_parry_ding()
	_on_camera_shake(0.24, 0.14)
	_spawn_target_sparks(BOSS_TARGET_POSITIONS[idx])

	if idx < _target_nodes.size():
		var vis: Node3D = _target_nodes[idx]
		vis.scale = Vector3(1.28, 1.28, 1.15)
		var tw := create_tween()
		tw.tween_property(vis, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	var lit_count: int = _count_lit_targets()
	if lit_count >= 4:
		jackpot_boost_tier = 2
		target_boost_triggers += 1
		target_lit.assign([false, false, false, false])
		_target_flash_timer = 0.70
		if audio_chime != null:
			audio_chime.play_star_pickup()
		_show_toast("4 盏破甲灯全亮！！顶棚金钟升至 16 HP / 8.0s 狂热！", Color(1.0, 0.94, 0.30))
	elif lit_count >= 2 and jackpot_boost_tier < 1:
		jackpot_boost_tier = 1
		target_boost_triggers += 1
		_target_flash_timer = 0.45
		if audio_chime != null:
			audio_chime.play_star_pickup()
		_show_toast("点亮 2 盏灯靶！金钟升至 12 HP / 7.0s 狂热（再亮 2 盏直冲 16！）", Color(1.0, 0.88, 0.28))
	else:
		_show_toast("破甲灯靶 %d/4 亮灯！-%d HP" % [lit_count, dealt], Color(1.0, 0.72, 0.26))
	_refresh_meta_hud()
	return true


## ── 6. 构建 6 个高速旋转风车叶 Spinners ──
func _build_spinners() -> void:
	if spinner_root == null:
		return
	_spinner_blades.clear()
	_spinner_vel.clear()
	_spinner_player_cd.clear()
	_spinner_boss_cd.clear()
	_spinner_proj_cd.clear()

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.30)
	brass_mat.metallic = 0.82
	brass_mat.roughness = 0.26

	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color(1.0, 0.56, 0.16)
	blade_mat.emission_enabled = true
	blade_mat.emission = Color(1.0, 0.48, 0.14)
	blade_mat.emission_energy_multiplier = 1.25

	var frame_box := BoxMesh.new()
	frame_box.size = Vector3(0.14, 1.55, 0.22)
	var blade_box := BoxMesh.new()
	blade_box.size = Vector3(1.45, 0.24, 0.08)

	for i in range(SPINNER_POSITIONS.size()):
		var holder := Node3D.new()
		holder.name = "Spinner_%d" % i
		holder.position = SPINNER_POSITIONS[i]
		spinner_root.add_child(holder)

		for sx in [-0.82, 0.82]:
			var post := MeshInstance3D.new()
			post.mesh = frame_box
			post.position = Vector3(sx, 0.0, 0.0)
			post.set_surface_override_material(0, brass_mat)
			holder.add_child(post)

		var pivot := Node3D.new()
		pivot.name = "BladePivot"
		holder.add_child(pivot)
		for ang in [0.0, PI * 0.5]:
			var blade := MeshInstance3D.new()
			blade.mesh = blade_box
			blade.rotation.z = ang
			blade.set_surface_override_material(0, blade_mat)
			pivot.add_child(blade)

		_spinner_blades.append(pivot)
		_spinner_vel.append(0.8)
		_spinner_player_cd.append(0.0)
		_spinner_boss_cd.append(0.0)
		_spinner_proj_cd.append(0.0)


func _check_spinners() -> void:
	var p_pos := Vector3(player.global_position.x, player.global_position.y, 0.0)
	var p_can_spin: bool = _can_player_bounce()
	var b_pos: Vector3 = boss.get_hit_center() if boss != null else Vector3(999.0, 999.0, 0.0)
	var b_vuln: bool = _can_boss_bounce()

	var reflected_shots: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if node is EnemyProjectile and (node as EnemyProjectile).is_player_reflected:
			reflected_shots.append(node as Node3D)

	for i in range(SPINNER_POSITIONS.size()):
		var c: Vector3 = SPINNER_POSITIONS[i]
		if p_can_spin and _spinner_player_cd[i] <= 0.0 and (p_pos - c).length() <= SPINNER_RADIUS + 0.45:
			trigger_spinner(i, false)
		if b_vuln and _spinner_boss_cd[i] <= 0.0 and (b_pos - c).length() <= SPINNER_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
			trigger_spinner(i, true)
		if _spinner_proj_cd[i] <= 0.0:
			for shot in reflected_shots:
				if (shot.global_position - c).length() <= SPINNER_RADIUS + 0.40:
					_spinner_proj_cd[i] = SPINNER_COOLDOWN
					trigger_spinner(i, false, true)
					break


func trigger_spinner(idx: int, hit_by_boss: bool, hit_by_proj: bool = false) -> bool:
	if idx < 0 or idx >= SPINNER_POSITIONS.size():
		return false
	if hit_by_boss:
		if _spinner_boss_cd[idx] > 0.0 or not _can_boss_bounce():
			return false
		_spinner_boss_cd[idx] = SPINNER_COOLDOWN
	elif not hit_by_proj:
		if _spinner_player_cd[idx] > 0.0:
			return false
		_spinner_player_cd[idx] = SPINNER_COOLDOWN

	spinner_hit_count += 1
	_spinner_vel[idx] = maxf(_spinner_vel[idx], 34.0)
	player._refill_normal_energy(SPINNER_ENERGY_GAIN)
	if audio_chime != null:
		audio_chime.play_flipper_snap()
		audio_chime.play_bumper_pentatonic(spinner_hit_count % 10)
	if hit_by_boss:
		var dmg: int = 2 if fever_timer > 0.0 else 1
		var dealt: int = boss.apply_damage_with_phase_lock(dmg, &"spinner")
		if dealt > 0:
			boss.spawn_wave_popup("-%d 风车!" % dealt, Color(1.0, 0.78, 0.28))
	return true


## ── 7. 构建 4 枚成排坠落靶标 Drop Targets ──
func _build_drop_targets() -> void:
	if drop_target_root == null:
		return
	_drop_visuals.clear()
	_drop_mats.clear()

	var slot_mat := StandardMaterial3D.new()
	slot_mat.albedo_color = Color(0.14, 0.16, 0.20)
	slot_mat.metallic = 0.72
	slot_mat.roughness = 0.42

	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(0.92, 1.35, 0.24)
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(1.12, 0.20, 0.42)

	for i in range(DROP_TARGET_POSITIONS.size()):
		var holder := Node3D.new()
		holder.name = "DropTarget_%d" % i
		holder.position = DROP_TARGET_POSITIONS[i]
		drop_target_root.add_child(holder)

		var base := MeshInstance3D.new()
		base.mesh = base_mesh
		base.position = Vector3(0.0, -0.72, 0.0)
		base.set_surface_override_material(0, slot_mat)
		holder.add_child(base)

		var vis := Node3D.new()
		vis.name = "Plate"
		holder.add_child(vis)

		var dmat := StandardMaterial3D.new()
		dmat.albedo_color = Color(0.98, 0.80, 0.28)
		dmat.metallic = 0.42
		dmat.roughness = 0.28
		dmat.emission_enabled = true
		dmat.emission = Color(1.0, 0.78, 0.22)
		dmat.emission_energy_multiplier = 1.05

		var plate := MeshInstance3D.new()
		plate.mesh = plate_mesh
		plate.set_surface_override_material(0, dmat)
		vis.add_child(plate)

		if i == 0 or i == 3:
			var tag := Label3D.new()
			tag.text = "坠靶\n(X/J可打)"
			tag.font_size = 24
			tag.pixel_size = 0.010
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.no_depth_test = true
			tag.outline_size = 6
			tag.outline_modulate = Color(0.05, 0.06, 0.09, 0.95)
			tag.modulate = Color(1.0, 0.88, 0.34)
			tag.position = Vector3(0.0, 1.12, 0.35)
			tag.add_to_group(&"cjk_label3d")
			holder.add_child(tag)

		_drop_visuals.append(vis)
		_drop_mats.append(dmat)


func _check_drop_targets() -> void:
	# 监听 EevoPlayer X/J 挥鞭上升沿（零修改 eevo_player.gd！）
	var cur_cd: float = float(player.get("_attack_cooldown")) if player != null else 0.0
	var whip_fired: bool = (_prev_player_attack_cd <= 0.08 and cur_cd >= 0.20)
	_prev_player_attack_cd = cur_cd

	var whip_center := Vector3.ZERO
	var whip_half := Vector2.ZERO
	if whip_fired:
		var aim_input: Vector2 = player.get_dash_aim_vector()
		var slash_dir := Vector3(player.facing if absf(player.facing) > 0.05 else 1.0, 0.0, 0.0)
		if Input.is_action_pressed(&"move_up") or aim_input.y > 0.5:
			slash_dir = Vector3.UP
		elif (Input.is_action_pressed(&"move_down") or aim_input.y < -0.5) and not player.is_on_floor():
			slash_dir = Vector3.DOWN
		if absf(slash_dir.y) > 0.5:
			whip_center = player.global_position + Vector3(0.0, slash_dir.y * 1.25, 0.0)
			whip_half = Vector2(1.10, 1.35)
		else:
			whip_center = player.global_position + Vector3(slash_dir.x * 1.35, 0.15, 0.0)
			whip_half = Vector2(1.40, 1.05)

	var p_pos: Vector3 = player.global_position
	var p_ball: bool = _can_player_bounce()
	var b_pos: Vector3 = boss.get_hit_center() if boss != null else Vector3(999.0, 999.0, 0.0)
	var b_vuln: bool = _can_boss_bounce()

	var shots: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if node is EnemyProjectile and (node as EnemyProjectile).is_player_reflected:
			shots.append(node as Node3D)

	for i in range(DROP_TARGET_POSITIONS.size()):
		if drop_down[i] or _drop_hit_cd[i] > 0.0:
			continue
		var c: Vector3 = DROP_TARGET_POSITIONS[i]
		var hit: bool = false
		var from_boss: bool = false
		if whip_fired and absf(whip_center.x - c.x) <= whip_half.x + DROP_TARGET_HALF_SIZE.x and absf(whip_center.y - c.y) <= whip_half.y + DROP_TARGET_HALF_SIZE.y:
			hit = true
		elif p_ball and absf(p_pos.x - c.x) <= DROP_TARGET_HALF_SIZE.x + 0.50 and absf(p_pos.y - c.y) <= DROP_TARGET_HALF_SIZE.y + 0.50:
			hit = true
		elif b_vuln and absf(b_pos.x - c.x) <= DROP_TARGET_HALF_SIZE.x + BossPinballBeetle.PINBALL_RADIUS and absf(b_pos.y - c.y) <= DROP_TARGET_HALF_SIZE.y + BossPinballBeetle.PINBALL_RADIUS:
			hit = true
			from_boss = true
		else:
			for s in shots:
				if absf(s.global_position.x - c.x) <= DROP_TARGET_HALF_SIZE.x + 0.40 and absf(s.global_position.y - c.y) <= DROP_TARGET_HALF_SIZE.y + 0.40:
					hit = true
					break
		if hit:
			knock_down_drop_target(i, from_boss)


func knock_down_drop_target(idx: int, from_boss: bool = false) -> bool:
	if idx < 0 or idx >= DROP_TARGET_POSITIONS.size() or drop_down[idx]:
		return false
	drop_down[idx] = true
	_drop_hit_cd[idx] = 0.20
	if audio_chime != null:
		audio_chime.play_iron_clang()
	if from_boss and _can_boss_bounce():
		boss.apply_damage_with_phase_lock(1, &"drop_target")
	if idx < _drop_visuals.size():
		var vis: Node3D = _drop_visuals[idx]
		var tw := create_tween()
		tw.tween_property(vis, "position:y", -0.82, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(vis, "scale:y", 0.12, 0.14)

	var down_count: int = _count_drop_down()
	if down_count >= DROP_TARGET_POSITIONS.size():
		drop_clear_count += 1
		drop_bonus_timer = DROP_RESET_DURATION
		player.normal_energy = player.max_normal_energy
		player.energy_exhausted = false
		player.gain_overcharge(1)
		for orb in _vault_orbs:
			if is_instance_valid(orb):
				orb.reset_orb()
		# 打开/震碎两侧高空脆金库门奖励！
		for wall in _brittle_walls:
			if is_instance_valid(wall) and not wall.is_broken:
				wall.shatter(Vector3.UP)
		if audio_chime != null:
			audio_chime.play_star_pickup()
		_show_toast("坠落靶 4/4 全倒！+1 爆槽 · 满蓝 · 开启脆金库 & 全屋金灯（18s 后重置）！", Color(1.0, 0.94, 0.30))
	else:
		_show_toast("坠落靶倒下 %d/4！（全倒送 +1 爆槽与金库！）" % down_count, Color(1.0, 0.86, 0.32))
	_refresh_meta_hud()
	return true


func _count_drop_down() -> int:
	var n: int = 0
	for d in drop_down:
		if d:
			n += 1
	return n


func reset_drop_targets() -> void:
	drop_bonus_timer = 0.0
	drop_down.assign([false, false, false, false])
	for i in range(_drop_visuals.size()):
		var vis: Node3D = _drop_visuals[i]
		var tw := create_tween()
		tw.tween_property(vis, "position:y", 0.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(vis, "scale:y", 1.0, 0.18)


## ── 8. 构建 2 块 BRITTLE 乳白脆玻璃护壁 + 4 颗回蓝能量珠 ──
func _build_brittle_vaults() -> void:
	if brittle_glass_root == null or vault_orb_root == null:
		return
	_brittle_walls.clear()
	_vault_orbs.clear()

	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.84, 0.97, 0.92, 0.72)
	glass_mat.roughness = 0.14
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(0.50, 0.92, 0.78)
	glass_mat.emission_energy_multiplier = 0.55

	var crack_mat := StandardMaterial3D.new()
	crack_mat.albedo_color = Color(0.98, 1.0, 0.98)
	crack_mat.emission_enabled = true
	crack_mat.emission = Color(0.86, 1.0, 0.94)
	crack_mat.emission_energy_multiplier = 1.2

	for spec in BRITTLE_VAULT_SPECS:
		var wall := StaticBody3D.new()
		wall.name = String(spec["name"])
		wall.position = spec["pos"]
		wall.set_script(preload("res://scripts/wall_surface.gd"))
		wall.set("surface_kind", WallSurface.SurfaceKind.BRITTLE)
		brittle_glass_root.add_child(wall)

		var sz: Vector3 = spec["size"]
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		col.shape = box
		wall.add_child(col)

		var vis := Node3D.new()
		vis.name = "VisualRoot"
		wall.add_child(vis)

		var panel := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = sz
		panel.mesh = pm
		panel.set_surface_override_material(0, glass_mat)
		vis.add_child(panel)

		var crack := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.08, 1.8, sz.z + 0.08)
		crack.mesh = cm
		crack.rotation.z = deg_to_rad(28.0)
		crack.set_surface_override_material(0, crack_mat)
		vis.add_child(crack)

		var tag := Label3D.new()
		tag.text = "脆金库\n(B/D-60)"
		tag.font_size = 24
		tag.pixel_size = 0.010
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.outline_size = 6
		tag.outline_modulate = Color(0.04, 0.08, 0.10, 0.95)
		tag.modulate = Color(0.84, 0.98, 0.92)
		tag.position = Vector3(0.0, 1.85, 0.35)
		tag.add_to_group(&"cjk_label3d")
		vis.add_child(tag)

		_brittle_walls.append(wall as WallSurface)

	# 4 颗金库回蓝能量珠
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = Color(0.38, 0.95, 1.0)
	orb_mat.emission_enabled = true
	orb_mat.emission = Color(0.35, 0.96, 1.0)
	orb_mat.emission_energy_multiplier = 2.0

	for i in range(VAULT_ORB_POSITIONS.size()):
		var orb := Area3D.new()
		orb.name = "VaultOrb_%d" % i
		orb.position = VAULT_ORB_POSITIONS[i]
		orb.set_script(preload("res://scripts/energy_orb.gd"))
		orb.set("restore_amount", 35.0)
		orb.set("respawn_time", 12.0)
		vault_orb_root.add_child(orb)

		var ocol := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.55
		ocol.shape = sph
		orb.add_child(ocol)

		var ovis := Node3D.new()
		ovis.name = "VisualRoot"
		orb.add_child(ovis)

		var mesh_inst := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.34
		sm.height = 0.68
		mesh_inst.mesh = sm
		mesh_inst.set_surface_override_material(0, orb_mat)
		ovis.add_child(mesh_inst)

		_vault_orbs.append(orb as EnergyOrb)


func _check_brittle_vaults_boss() -> void:
	if not _can_boss_bounce():
		return
	var b_pos: Vector3 = boss.get_hit_center()
	for wall in _brittle_walls:
		if not is_instance_valid(wall) or wall.is_broken:
			continue
		if absf(b_pos.x - wall.global_position.x) <= 0.6 + BossPinballBeetle.PINBALL_RADIUS and absf(b_pos.y - wall.global_position.y) <= 1.6 + BossPinballBeetle.PINBALL_RADIUS:
			wall.shatter(boss.velocity)
			if audio_chime != null:
				audio_chime.play_brittle_shatter()
			_on_camera_shake(0.24, 0.14)
			_show_toast("Boss 撞碎脆玻璃金库！捷径与回蓝珠已开放！", Color(0.84, 0.98, 0.92))


## ── 9. 构建 2 处底槽热蒸汽喷口 + 1 块底中青蓝软弹簧垫 ──
func _build_vents_and_spring_pad() -> void:
	if vent_root == null or spring_pad_root == null:
		return
	_vent_nodes.clear()

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.82, 0.56, 0.24)
	brass_mat.metallic = 0.78
	brass_mat.roughness = 0.32

	var steam_glow := StandardMaterial3D.new()
	steam_glow.albedo_color = Color(0.95, 0.68, 0.30)
	steam_glow.emission_enabled = true
	steam_glow.emission = Color(1.0, 0.58, 0.18)
	steam_glow.emission_energy_multiplier = 1.25

	for i in range(VENT_POSITIONS.size()):
		var v := Node3D.new()
		v.name = "VentGeyser_%d" % i
		v.position = VENT_POSITIONS[i]
		vent_root.add_child(v)

		var pipe := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 1.05
		pm.bottom_radius = 1.18
		pm.height = 0.42
		pipe.mesh = pm
		pipe.set_surface_override_material(0, brass_mat)
		v.add_child(pipe)

		var grate := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(1.8, 0.12, 1.4)
		grate.mesh = gm
		grate.position = Vector3(0.0, 0.22, 0.0)
		grate.set_surface_override_material(0, steam_glow)
		v.add_child(grate)

		var tag := Label3D.new()
		tag.text = "蒸汽口(B)"
		tag.font_size = 24
		tag.pixel_size = 0.010
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.outline_size = 6
		tag.outline_modulate = Color(0.05, 0.06, 0.09, 0.95)
		tag.modulate = Color(1.0, 0.78, 0.36)
		tag.position = Vector3(0.0, 0.72, 0.4)
		tag.add_to_group(&"cjk_label3d")
		v.add_child(tag)

		_vent_nodes.append(v)

	# 底中青蓝软弹簧垫
	_spring_pad_node = Node3D.new()
	_spring_pad_node.name = "SpringPad"
	_spring_pad_node.position = SPRING_PAD_POS
	spring_pad_root.add_child(_spring_pad_node)

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.28, 0.86, 0.82)
	pad_mat.roughness = 0.32
	pad_mat.emission_enabled = true
	pad_mat.emission = Color(0.35, 0.95, 1.0)
	pad_mat.emission_energy_multiplier = 0.98

	var pmesh := MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(SPRING_PAD_HALF_W * 2.0, 0.34, 2.2)
	pmesh.mesh = pbox
	pmesh.set_surface_override_material(0, pad_mat)
	_spring_pad_node.add_child(pmesh)


func _check_vents_and_spring_pad() -> void:
	_check_spring_pad()
	_check_vent_geysers()


## 软弹簧垫（被动弹垫）：必须按住 B 且有真实下落/冲撞初速度才弹起（原地站着按 B 绝不弹！）
func _check_spring_pad() -> void:
	var min_spd: float = EevoPlayer.PLAYER_BOUNCE_MIN_SPEED
	if _can_player_bounce(min_spd, min_spd) and _spring_cd_player <= 0.0 and absf(player.global_position.x - SPRING_PAD_POS.x) <= SPRING_PAD_HALF_W and player.global_position.y <= 1.05:
		_spring_cd_player = 0.25
		player.velocity.y = SPRING_PAD_VY
		player._refill_normal_energy(15.0)
		if audio_chime != null:
			audio_chime.play_bounce_boing()
		_pulse_node(_spring_pad_node, Vector3(1.15, 0.55, 1.0))

	if not _can_boss_bounce() or _spring_cd_boss > 0.0:
		return
	if absf(boss.global_position.x - SPRING_PAD_POS.x) <= SPRING_PAD_HALF_W and boss.global_position.y <= 0.85 and boss.velocity.y < 2.0:
		_spring_cd_boss = 0.25
		var bx: float = boss.velocity.x
		if absf(bx) < 3.0:
			bx = -signf(boss.global_position.x) * 6.5 if absf(boss.global_position.x) > 0.2 else 6.5
		boss.set_pinball_velocity(Vector3(bx, SPRING_PAD_VY, 0.0))
		if audio_chime != null:
			audio_chime.play_bounce_boing()
		_pulse_node(_spring_pad_node, Vector3(1.15, 0.55, 1.0))


## 热蒸汽喷口（主动喷风）：坐在口上按住 B 即可憋气蓄力喷飞，故意不要求初速度（不同于被动蓝垫）
func _check_vent_geysers() -> void:
	var player_plugging_vent: bool = (not PinballRailCannon.is_any_capturing()) and player != null and player.current_state != EevoPlayer.MoveState.RESPAWN and player.is_holding_iron_ball()
	var boss_can_bounce: bool = _can_boss_bounce()
	for i in range(VENT_POSITIONS.size()):
		var vp: Vector3 = VENT_POSITIONS[i]
		if player_plugging_vent and _vent_player_cd[i] <= 0.0 and absf(player.global_position.x - vp.x) <= VENT_HALF_W and player.global_position.y <= 1.25:
			_vent_player_cd[i] = 0.35
			vent_launch_count += 1
			player.velocity.y = VENT_LAUNCH_VY_PLAYER
			player._air_dash_available = true
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
			_spawn_vent_steam(vp, 5)
			_pulse_node(_vent_nodes[i], Vector3(1.22, 0.65, 1.22))
			_show_toast("热蒸汽喷口！直冲上层星群！", Color(1.0, 0.82, 0.42))

		if not boss_can_bounce or _vent_boss_cd[i] > 0.0:
			continue
		if absf(boss.global_position.x - vp.x) <= VENT_HALF_W + 0.65 and boss.global_position.y <= 1.1:
			_vent_boss_cd[i] = 0.35
			vent_launch_count += 1
			var vx: float = clampf(boss.velocity.x * 0.7, -9.0, 9.0)
			boss.set_pinball_velocity(Vector3(vx, VENT_LAUNCH_VY_BOSS, 0.0))
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
			_spawn_vent_steam(vp, 6)
			_pulse_node(_vent_nodes[i], Vector3(1.22, 0.65, 1.22))


func _spawn_vent_steam(origin: Vector3, count: int) -> void:
	var sph := SphereMesh.new()
	sph.radius = 0.32
	sph.height = 0.64
	for i in range(count):
		var puff := MeshInstance3D.new()
		puff.mesh = sph
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.96, 0.98, 1.0, 0.72)
		puff.set_surface_override_material(0, mat)
		add_child(puff)
		puff.global_position = origin + Vector3(randf_range(-0.6, 0.6), 0.35, 0.25)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "global_position:y", origin.y + randf_range(2.6, 5.2), 0.50)
		tw.tween_property(puff, "scale", Vector3(2.2, 2.2, 1.0), 0.50)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.50)
		tw.chain().tween_callback(puff.queue_free)


## ── 10. 构建 1 口顶棚巨型 JACKPOT 金钟 + 2 口伴鸣小金钟 ──
func _build_jackpot_and_mini_bells() -> void:
	# 主巨钟
	if jackpot_bell != null:
		jackpot_bell.position = JACKPOT_POS
		var body_mesh := MeshInstance3D.new()
		body_mesh.name = "BellBody"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.58
		cyl.bottom_radius = 1.38
		cyl.height = 1.72
		cyl.radial_segments = 32
		body_mesh.mesh = cyl
		_jackpot_mat = StandardMaterial3D.new()
		_jackpot_mat.albedo_color = Color(0.98, 0.80, 0.24)
		_jackpot_mat.metallic = 0.82
		_jackpot_mat.roughness = 0.20
		_jackpot_mat.emission_enabled = true
		_jackpot_mat.emission = Color(1.0, 0.82, 0.22)
		_jackpot_mat.emission_energy_multiplier = 1.6
		body_mesh.set_surface_override_material(0, _jackpot_mat)
		jackpot_bell.add_child(body_mesh)

		var ring := MeshInstance3D.new()
		ring.name = "GlowRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 1.38
		torus.outer_radius = 1.58
		torus.rings = 36
		torus.ring_segments = 10
		ring.mesh = torus
		ring.rotation.x = PI * 0.5
		_jackpot_ring_mat = StandardMaterial3D.new()
		_jackpot_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_jackpot_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_jackpot_ring_mat.albedo_color = Color(1.0, 0.90, 0.34, 0.92)
		ring.set_surface_override_material(0, _jackpot_ring_mat)
		jackpot_bell.add_child(ring)

		var sign_lbl := Label3D.new()
		sign_lbl.text = "JACKPOT 金钟"
		sign_lbl.font_size = 44
		sign_lbl.pixel_size = 0.011
		sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign_lbl.no_depth_test = true
		sign_lbl.outline_size = 8
		sign_lbl.outline_modulate = Color(0.05, 0.06, 0.1, 0.95)
		sign_lbl.modulate = Color(1.0, 0.90, 0.32)
		sign_lbl.position = Vector3(0.0, 1.48, 0.5)
		sign_lbl.add_to_group(&"cjk_label3d")
		jackpot_bell.add_child(sign_lbl)

	# 2 口伴鸣小金钟
	if mini_bell_root == null:
		return
	_mini_bell_nodes.clear()
	_mini_bell_mats.clear()
	var mini_cyl := CylinderMesh.new()
	mini_cyl.top_radius = 0.34
	mini_cyl.bottom_radius = 0.80
	mini_cyl.height = 1.05
	mini_cyl.radial_segments = 24
	for i in range(MINI_BELL_POSITIONS.size()):
		var mb := Node3D.new()
		mb.name = "MiniBell_%d" % i
		mb.position = MINI_BELL_POSITIONS[i]
		mini_bell_root.add_child(mb)

		var mmat := StandardMaterial3D.new()
		mmat.albedo_color = Color(0.95, 0.78, 0.32)
		mmat.metallic = 0.82
		mmat.roughness = 0.24
		mmat.emission_enabled = true
		mmat.emission = Color(1.0, 0.80, 0.26)
		mmat.emission_energy_multiplier = 1.1

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = mini_cyl
		mesh_inst.set_surface_override_material(0, mmat)
		mb.add_child(mesh_inst)

		_mini_bell_nodes.append(mb)
		_mini_bell_mats.append(mmat)


func _check_mini_bells() -> void:
	if not _can_boss_bounce():
		return
	var b_pos: Vector3 = boss.get_hit_center()
	for i in range(MINI_BELL_POSITIONS.size()):
		if _mini_bell_cd[i] > 0.0:
			continue
		if (b_pos - MINI_BELL_POSITIONS[i]).length() <= MINI_BELL_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
			trigger_mini_bell(i)


func trigger_mini_bell(idx: int) -> bool:
	if idx < 0 or idx >= MINI_BELL_POSITIONS.size() or _mini_bell_cd[idx] > 0.0 or not _can_boss_bounce():
		return false
	_mini_bell_cd[idx] = MINI_BELL_COOLDOWN
	mini_bell_hit_count += 1
	var to_jackpot: Vector3 = (JACKPOT_POS - MINI_BELL_POSITIONS[idx]).normalized()
	boss.set_pinball_velocity(to_jackpot * 25.0)
	var dmg: int = 6 if fever_timer > 0.0 else MINI_BELL_DAMAGE
	var dealt: int = boss.apply_damage_with_phase_lock(dmg, &"mini_bell")
	if dealt > 0:
		boss.spawn_wave_popup("伴鸣 -%d!" % dealt, Color(1.0, 0.90, 0.34))
	_pulse_node(_mini_bell_nodes[idx], Vector3(1.28, 1.28, 1.28))
	if audio_chime != null:
		audio_chime.play_parry_ding()
		audio_chime.play_bumper_pentatonic(9)
	_spawn_resonance_ring(MINI_BELL_POSITIONS[idx], 3.8, Color(1.0, 0.88, 0.32))
	_on_camera_shake(0.22, 0.14)
	return true


func _check_jackpot_bell() -> void:
	if not _can_boss_bounce() or jackpot_cooldown_timer > 0.0:
		return
	var dist: float = (boss.get_hit_center() - JACKPOT_POS).length()
	if dist <= JACKPOT_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
		trigger_boss_jackpot()


func trigger_boss_jackpot() -> bool:
	if jackpot_cooldown_timer > 0.0 or not _can_boss_bounce():
		return false
	jackpot_cooldown_timer = JACKPOT_COOLDOWN
	jackpot_hit_count += 1

	var raw_dmg: int = JACKPOT_DAMAGE_BASE
	var fever_dur: float = FEVER_DURATION_BASE
	var tier_label: String = "JACKPOT"
	if jackpot_boost_tier >= 2:
		raw_dmg = JACKPOT_DAMAGE_ALL
		fever_dur = FEVER_DURATION_ALL
		tier_label = "SUPER JACKPOT"
	elif jackpot_boost_tier == 1:
		raw_dmg = JACKPOT_DAMAGE_PAIR
		fever_dur = FEVER_DURATION_PAIR
		tier_label = "BOOST JACKPOT"
	jackpot_boost_tier = 0
	last_jackpot_fever_dur = fever_dur
	fever_timer = fever_dur

	boss.set_pinball_velocity(Vector3(randf_range(-11.0, 11.0), -19.0, 0.0))
	var dealt: int = boss.apply_damage_with_phase_lock(raw_dmg, &"jackpot")
	last_jackpot_damage = dealt
	if dealt > 0:
		boss.spawn_wave_popup("%s -%d!" % [tier_label, dealt], Color(1.0, 0.94, 0.34))
	player.normal_energy = player.max_normal_energy
	player.energy_exhausted = false
	player.gain_overcharge(1)
	if audio_chime != null:
		audio_chime.play_jackpot_chime()
	_on_hitstop(JACKPOT_HITSTOP)
	_on_camera_shake(0.45, 0.28)
	last_jackpot_particle_count = _spawn_jackpot_gold_flakes(JACKPOT_POS)
	_spawn_resonance_ring(JACKPOT_POS, 6.2, Color(1.0, 0.92, 0.34))
	_show_toast("%s！！重弹 -%d HP · 满蓝+1爆槽 · %.1fs 双倍狂热！" % [tier_label, dealt, fever_dur], Color(1.0, 0.94, 0.34))
	_refresh_meta_hud()
	return true


## ── 2 个高处非阻挡 one_way 钢制落脚跳台（绝不阻挡 Boss！）──
func _build_oneway_platforms() -> void:
	if oneway_root == null:
		return
	_oneway_bodies.clear()
	var steel_mat := StandardMaterial3D.new()
	steel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steel_mat.albedo_color = Color(0.32, 0.48, 0.58, 0.72)
	steel_mat.metallic = 0.65
	steel_mat.roughness = 0.34

	for spec in ONEWAY_PLATFORM_SPECS:
		var pos: Vector3 = spec["pos"]
		var sz: Vector3 = spec["size"]
		var body := StaticBody3D.new()
		body.name = String(spec["name"])
		body.position = pos
		body.set_script(preload("res://scripts/wall_surface.gd"))
		body.set("surface_kind", WallSurface.SurfaceKind.SOLID)
		oneway_root.add_child(body)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		col.shape = box
		body.add_child(col)

		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mesh.mesh = bm
		mesh.set_surface_override_material(0, steel_mat)
		body.add_child(mesh)

		_oneway_bodies.append({"body": body, "col": col, "top_y": pos.y + sz.y * 0.5})


func _update_oneway_platforms() -> void:
	var drop_pressed: bool = Input.is_action_pressed(&"move_down")
	var p_y: float = player.global_position.y
	var p_vy: float = player.velocity.y
	for item in _oneway_bodies:
		var col := item["col"] as CollisionShape3D
		var top_y: float = float(item["top_y"])
		# 仅当玩家脚在跳台上方且非上跳/非按下穿透时才启用碰撞
		col.disabled = drop_pressed or p_vy > 0.5 or p_y < top_y + 0.25


## ── 11. 数据驱动挂载 3 条长弯轨道 → 高空瞄准发射炮筒 ──
func _build_rail_cannons() -> void:
	var parts_root := get_node_or_null("PinballParts") as Node3D
	if parts_root == null:
		return
	_rail_cannons.clear()
	_rail_cannons_root = parts_root.get_node_or_null("RailCannons") as Node3D
	if _rail_cannons_root == null:
		_rail_cannons_root = Node3D.new()
		_rail_cannons_root.name = "RailCannons"
		parts_root.add_child(_rail_cannons_root)
	else:
		for child in _rail_cannons_root.get_children():
			child.queue_free()

	for spec in RAIL_CANNON_SPECS:
		var cannon := PinballRailCannon.new()
		cannon.name = String(spec["name"])
		_rail_cannons_root.add_child(cannon)
		cannon.setup(spec, player, boss, audio_chime, _sys_font)
		cannon.feedback_requested.connect(_show_toast)
		cannon.camera_shake_requested.connect(_on_camera_shake)
		cannon.hitstop_requested.connect(_on_hitstop)
		_rail_cannons.append(cannon)


func get_rail_cannons() -> Array[PinballRailCannon]:
	return _rail_cannons


func get_rail_cannon_by_name(cannon_name: String) -> PinballRailCannon:
	for c in _rail_cannons:
		if is_instance_valid(c) and c.name == cannon_name:
			return c
	return null


func _abort_all_rail_cannons(reset_cooldown: bool) -> void:
	for c in _rail_cannons:
		if is_instance_valid(c):
			c.force_abort(reset_cooldown)
	PinballRailCannon.force_abort_active(reset_cooldown)


## ── G+E 远景工业大厅（5 座旋转巨型古铜齿轮 + 拱顶钢桁架 + 4 道天窗斜阳 + 流动虚线灯带）──
func _build_hall_decor() -> void:
	if hall_decor_root == null:
		return
	_gear_nodes.clear()
	_gear_speeds.clear()
	_guide_dash_mats.clear()

	var gear_configs: Array[Dictionary] = [
		{"pos": Vector3(-13.8, 12.6, -4.6), "radius": 4.6, "teeth": 16, "speed": 0.12},
		{"pos": Vector3(14.0, 12.2, -4.8), "radius": 5.0, "teeth": 18, "speed": -0.10},
		{"pos": Vector3(-4.5, 5.2, -5.0), "radius": 3.4, "teeth": 12, "speed": 0.15},
		{"pos": Vector3(5.0, 4.8, -5.2), "radius": 3.8, "teeth": 14, "speed": -0.13},
		{"pos": Vector3(0.0, 16.5, -5.4), "radius": 5.4, "teeth": 20, "speed": 0.08},
	]
	var bronze_mat := StandardMaterial3D.new()
	bronze_mat.albedo_color = Color(0.24, 0.18, 0.13)
	bronze_mat.metallic = 0.72
	bronze_mat.roughness = 0.42
	for cfg in gear_configs:
		var gear := _create_bronze_gear(float(cfg["radius"]), int(cfg["teeth"]), bronze_mat)
		gear.position = cfg["pos"]
		hall_decor_root.add_child(gear)
		_gear_nodes.append(gear)
		_gear_speeds.append(float(cfg["speed"]))

	var truss_mat := StandardMaterial3D.new()
	truss_mat.albedo_color = Color(0.11, 0.16, 0.22)
	truss_mat.metallic = 0.65
	truss_mat.roughness = 0.50
	var col_mesh := BoxMesh.new()
	col_mesh.size = Vector3(0.60, 23.0, 0.55)
	var rib_mesh := BoxMesh.new()
	rib_mesh.size = Vector3(38.0, 0.30, 0.42)
	for tx in [-15.0, -7.5, 0.0, 7.5, 15.0]:
		var c := MeshInstance3D.new()
		c.mesh = col_mesh
		c.position = Vector3(tx, 11.0, -3.0)
		c.set_surface_override_material(0, truss_mat)
		hall_decor_root.add_child(c)
	for ry in [4.5, 10.5, 16.5, 20.5]:
		var r := MeshInstance3D.new()
		r.mesh = rib_mesh
		r.position = Vector3(0.0, ry, -3.2)
		r.set_surface_override_material(0, truss_mat)
		hall_decor_root.add_child(r)

	# 4 道天窗斜射暖阳光束
	var beam_mat := StandardMaterial3D.new()
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color = Color(1.0, 0.88, 0.60, 0.07)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3(3.4, 26.0, 0.05)
	for bx in [-12.0, -4.0, 4.0, 12.0]:
		var beam := MeshInstance3D.new()
		beam.mesh = beam_mesh
		beam.position = Vector3(bx, 11.5, -1.9)
		beam.rotation.z = deg_to_rad(18.0)
		beam.set_surface_override_material(0, beam_mat)
		hall_decor_root.add_child(beam)

	# 沿边界流动发光虚线灯带
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(1.1, 0.08, 0.14)
	for di in range(-14, 15, 2):
		var m := _make_guide_dash_mat()
		var d := MeshInstance3D.new()
		d.mesh = dash_mesh
		d.position = Vector3(float(di), 0.05, 0.20)
		d.set_surface_override_material(0, m)
		hall_decor_root.add_child(d)
		_guide_dash_mats.append(m)

	var vdash_mesh := BoxMesh.new()
	vdash_mesh.size = Vector3(0.08, 0.90, 0.14)
	for sx in [-18.92, 18.92]:
		for vy in [4.0, 9.2, 11.4, 13.6, 15.8]:
			var mv := _make_guide_dash_mat()
			var dv := MeshInstance3D.new()
			dv.mesh = vdash_mesh
			dv.position = Vector3(sx, vy, 0.20)
			dv.set_surface_override_material(0, mv)
			hall_decor_root.add_child(dv)
			_guide_dash_mats.append(mv)


func _make_guide_dash_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.32, 0.88, 0.94)
	return m


func _create_bronze_gear(radius: float, teeth: int, mat: Material) -> Node3D:
	var g := Node3D.new()
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius * 0.78
	tm.outer_radius = radius
	tm.rings = 32
	tm.ring_segments = 8
	ring.mesh = tm
	ring.rotation.x = PI * 0.5
	ring.set_surface_override_material(0, mat)
	g.add_child(ring)

	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = radius * 0.26
	hm.bottom_radius = radius * 0.26
	hm.height = 0.45
	hub.mesh = hm
	hub.rotation.x = PI * 0.5
	hub.set_surface_override_material(0, mat)
	g.add_child(hub)

	var spoke_mesh := BoxMesh.new()
	spoke_mesh.size = Vector3(radius * 1.65, radius * 0.14, 0.28)
	for si in range(3):
		var sp := MeshInstance3D.new()
		sp.mesh = spoke_mesh
		sp.rotation.z = deg_to_rad(float(si) * 60.0)
		sp.set_surface_override_material(0, mat)
		g.add_child(sp)

	var tooth_mesh := BoxMesh.new()
	tooth_mesh.size = Vector3(radius * 0.18, radius * 0.24, 0.34)
	for ti in range(teeth):
		var ang: float = TAU * float(ti) / float(teeth)
		var tooth := MeshInstance3D.new()
		tooth.mesh = tooth_mesh
		tooth.position = Vector3(cos(ang) * (radius + radius * 0.08), sin(ang) * (radius + radius * 0.08), 0.0)
		tooth.rotation.z = ang - PI * 0.5
		tooth.set_surface_override_material(0, mat)
		g.add_child(tooth)
	return g


## ── 特效工具 ──
func _spawn_pass_dust(origin: Vector3) -> void:
	var dust := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.24
	sph.height = 0.48
	dust.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.86, 0.82, 0.74, 0.55)
	dust.set_surface_override_material(0, mat)
	add_child(dust)
	dust.global_position = origin + Vector3(0.0, 0.0, 0.38)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(dust, "scale", Vector3(2.2, 2.2, 1.0), 0.22)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.chain().tween_callback(dust.queue_free)


func _spawn_target_sparks(origin: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.16, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.80, 0.24)
	for i in range(10):
		var sp := MeshInstance3D.new()
		sp.mesh = mesh
		sp.set_surface_override_material(0, mat)
		add_child(sp)
		sp.global_position = origin + Vector3(0.0, 0.0, 0.4)
		var ang: float = TAU * float(i) / 10.0 + randf_range(-0.2, 0.2)
		var target: Vector3 = origin + Vector3(cos(ang), sin(ang), 0.0) * randf_range(1.6, 3.0) + Vector3(0.0, 0.0, 0.4)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "global_position", target, 0.34)
		tw.tween_property(sp, "scale", Vector3.ZERO, 0.34)
		tw.chain().tween_callback(sp.queue_free)


func _spawn_resonance_ring(origin: Vector3, target_radius: float, col: Color) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 8
	ring.mesh = torus
	ring.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(col.r, col.g, col.b, 0.90)
	ring.set_surface_override_material(0, mat)
	add_child(ring)
	ring.global_position = origin + Vector3(0.0, 0.0, 0.35)
	ring.scale = Vector3(0.4, 0.4, 0.4)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_radius, target_radius, 1.0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_jackpot_gold_flakes(origin: Vector3) -> int:
	var count: int = JACKPOT_PARTICLE_CAP
	var flake_mesh := BoxMesh.new()
	flake_mesh.size = Vector3(0.24, 0.14, 0.05)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.88, 0.26, 0.95)
	for i in range(count):
		var flake := MeshInstance3D.new()
		flake.mesh = flake_mesh
		flake.set_surface_override_material(0, mat)
		add_child(flake)
		flake.global_position = origin + Vector3(0.0, 0.0, 0.4)
		var ang: float = (TAU * float(i) / float(count)) + randf_range(-0.15, 0.15)
		var dist: float = randf_range(2.6, 6.2)
		var target: Vector3 = origin + Vector3(cos(ang) * dist, sin(ang) * dist - 1.5, 0.4)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(flake, "global_position", target, 0.68).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(flake, "rotation:z", randf_range(-6.0, 6.0), 0.68)
		tw.tween_property(flake, "scale", Vector3(0.15, 0.15, 0.15), 0.68)
		tw.chain().tween_callback(flake.queue_free)
	return count


func _pulse_node(node: Node3D, peak_scale: Vector3) -> void:
	if node == null:
		return
	node.scale = peak_scale
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## ── 主角防卡死保底 ──
func _check_player_anti_stuck(delta: float) -> void:
	if PinballRailCannon.is_any_capturing() or not player.is_pinball_rally_active():
		_player_stuck_timer = 0.0
		_player_stuck_anchor = player.global_position
		return
	if player.global_position.distance_to(_player_stuck_anchor) < STUCK_DISP_LIMIT:
		_player_stuck_timer += delta
		if _player_stuck_timer >= STUCK_TIME_LIMIT:
			rescue_player_to_center()
	else:
		_player_stuck_timer = 0.0
		_player_stuck_anchor = player.global_position


func rescue_player_to_center() -> void:
	_player_stuck_timer = 0.0
	_player_stuck_anchor = player.global_position
	player_stuck_rescues += 1
	var to_center := Vector3(HALL_CENTER.x - player.global_position.x, HALL_CENTER.y - player.global_position.y, 0.0)
	if to_center.length_squared() < 0.04:
		to_center = Vector3(-1.0, 1.0, 0.0)
	player.velocity = to_center.normalized() * 19.0


## ── 脱战 & R 秒重打（D-77 仪式门：站上高位带护栏门龛并主动敲 Y 才退战，彻底防误触！）──
func _on_escape_zone_entered(body: Node3D) -> void:
	if not body.is_in_group(&"player"):
		return
	_player_in_escape_zone = true
	if not PinballRailCannon.is_any_capturing() and not player.is_pinball_rally_active():
		_show_toast("高位退门：按 [Y] 敲钟脱战回满血（碰门绝不误退！）", Color(0.46, 0.96, 1.0))


func _on_escape_zone_exited(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_player_in_escape_zone = false


## ── D-85 / D-92 舱室环境接口（Tier 2 手动拼舱兼容）──
func set_chamber_gravity(g_ratio: float) -> void:
	chamber_gravity_ratio = clampf(g_ratio, 0.0, 2.5)
	var effective_ratio: float = 0.0 if chamber_gravity_ratio < 0.15 else chamber_gravity_ratio
	if player != null:
		player.gravity_strength = BASE_PLAYER_GRAVITY * effective_ratio
	if boss != null and boss.has_method("set_gravity_ratio"):
		boss.set_gravity_ratio(effective_ratio)
	_refresh_top_banner()


func set_vacuum_mode(vac: bool) -> void:
	chamber_in_vacuum = vac
	if player != null:
		player.set_in_vacuum(vac)
	_refresh_top_banner()


## 开场 1.3s 无害声光预演（逐波点亮撞柱与 3 条追光轨道炮 + Boss 喷汽闪灯，不阻挡任何操作！）
func _start_intro_demo() -> void:
	intro_demo_timer = INTRO_DEMO_DURATION
	intro_demo_triggered = true
	_bumper_intro_wave_idx = -1
	for c in _rail_cannons:
		if is_instance_valid(c):
			c.pulse_intro_wave()
	if boss != null and boss.has_method("play_intro_demo"):
		boss.play_intro_demo()


func _tick_intro_demo(delta: float) -> void:
	intro_demo_timer = maxf(0.0, intro_demo_timer - delta)
	var progress: float = 1.0 - (intro_demo_timer / INTRO_DEMO_DURATION)
	var wave_idx: int = clampi(int(progress * float(_bumper_nodes.size())), 0, _bumper_nodes.size() - 1)
	if wave_idx != _bumper_intro_wave_idx and wave_idx < _bumper_nodes.size():
		_bumper_intro_wave_idx = wave_idx
		_pulse_bumper(wave_idx)


func escape_reset() -> void:
	_abort_all_rail_cannons(true)
	_hitstop_gen += 1
	Engine.time_scale = 1.0
	_hitstop_active = false
	_player_in_escape_zone = false
	_clear_projectiles()
	player.reset_for_playground(Vector3(-8.4, 0.85, 0.0))
	player.gravity_strength = BASE_PLAYER_GRAVITY * (0.0 if chamber_gravity_ratio < 0.15 else chamber_gravity_ratio)
	player.set_in_vacuum(chamber_in_vacuum)
	if boss != null:
		boss.reset_to_full()
	bumper_hits_this_wave = 0
	jackpot_cooldown_timer = 0.0
	jackpot_boost_tier = 0
	target_lit.assign([false, false, false, false])
	fever_timer = 0.0
	cam_panorama_active = false
	cam_zoom_hold_timer = 0.0
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已脱战回满血（D-32）· 已击败的 Boss 不会误复活", Color(0.64, 0.90, 0.98))


func full_retry_reset() -> void:
	_abort_all_rail_cannons(true)
	_hitstop_gen += 1
	Engine.time_scale = 1.0
	_hitstop_active = false
	_player_in_escape_zone = false
	_clear_projectiles()
	bumper_hits_this_wave = 0
	jackpot_cooldown_timer = 0.0
	jackpot_boost_tier = 0
	last_jackpot_damage = 0
	last_jackpot_fever_dur = 0.0
	fever_timer = 0.0
	jackpot_hit_count = 0
	mini_bell_hit_count = 0
	slingshot_hit_count = 0
	player_spring_hit_count = 0
	spinner_hit_count = 0
	vent_launch_count = 0
	target_boost_triggers = 0
	drop_clear_count = 0
	target_lit.assign([false, false, false, false])
	reset_drop_targets()
	for wall in _brittle_walls:
		if is_instance_valid(wall):
			wall.reset_surface()
	for orb in _vault_orbs:
		if is_instance_valid(orb):
			orb.reset_orb()
	cam_panorama_active = false
	cam_zoom_hold_timer = 0.0
	cam_zoom_t = 0.0
	player.reset_for_playground(Vector3(-8.4, 0.85, 0.0))
	player.gravity_strength = BASE_PLAYER_GRAVITY * (0.0 if chamber_gravity_ratio < 0.15 else chamber_gravity_ratio)
	player.set_in_vacuum(chamber_in_vacuum)
	player.flipper_override_active = false
	boss.force_retry_reset()
	_start_intro_demo()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重打！100/100 HP · 全厅机关、轨道炮筒与金库已复原！", Color(0.35, 0.96, 1.0))


func _clear_projectiles() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		node.queue_free()


## ── 动态防晕跟镜（0.35s 拉远全景 / 0.80s 滞回防抖 / 0.65s 缓回跟镜）──
func _update_camera(delta: float) -> void:
	var want_panorama: bool = _can_boss_bounce() or player.is_pinball_rally_active() or PinballRailCannon.is_any_capturing()
	if want_panorama:
		cam_panorama_active = true
		cam_zoom_hold_timer = CAM_ZOOM_HYSTERESIS
	else:
		cam_zoom_hold_timer = maxf(0.0, cam_zoom_hold_timer - delta)
		if cam_zoom_hold_timer <= 0.0:
			cam_panorama_active = false

	if cam_panorama_active:
		cam_zoom_t = move_toward(cam_zoom_t, 1.0, delta / CAM_ZOOM_OUT_TIME)
	else:
		cam_zoom_t = move_toward(cam_zoom_t, 0.0, delta / CAM_ZOOM_IN_TIME)

	var eased_t: float = cam_zoom_t * cam_zoom_t * (3.0 - 2.0 * cam_zoom_t)
	var cur_z: float = lerpf(CAM_BATTLE_Z, CAM_PANORAMA_Z, eased_t)
	var half_h: float = tan(deg_to_rad(CAM_FOV_DEG * 0.5)) * cur_z
	var vp := get_viewport()
	var aspect: float = 16.0 / 9.0
	if vp != null:
		var vrect: Rect2 = vp.get_visible_rect()
		if vrect.size.y > 1.0:
			aspect = vrect.size.x / vrect.size.y
	var half_w: float = half_h * aspect

	# 战斗态柔和跟镜（偏一点 Boss 方向保持双焦点可读性），且严格钳制不露黑边
	var focus_x: float = player.global_position.x
	var focus_y: float = player.global_position.y + 3.2
	if boss != null and not boss.is_defeated:
		focus_x = lerpf(player.global_position.x, boss.global_position.x, 0.22)
		focus_y = lerpf(player.global_position.y + 3.4, boss.global_position.y + 4.4, 0.16)

	var battle_x: float = 0.0 if half_w >= (HALL_OUTER_MAX_X - HALL_OUTER_MIN_X) * 0.5 else clampf(focus_x, HALL_OUTER_MIN_X + half_w, HALL_OUTER_MAX_X - half_w)
	var battle_y: float = 11.0 if half_h >= (HALL_OUTER_MAX_Y - HALL_OUTER_MIN_Y) * 0.5 else clampf(focus_y, HALL_OUTER_MIN_Y + half_h, HALL_OUTER_MAX_Y - half_h)

	var desired := Vector3(
		lerpf(battle_x, CAM_PANORAMA_POS.x, eased_t),
		lerpf(battle_y, CAM_PANORAMA_POS.y, eased_t),
		cur_z
	)
	camera.position = camera.position.lerp(desired, minf(1.0, delta * 9.0))
	camera.position.z = cur_z

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _update_visuals(delta: float) -> void:
	for i in range(_gear_nodes.size()):
		_gear_nodes[i].rotation.z += _gear_speeds[i] * delta

	# 6 个高速风车叶惯性旋转
	for i in range(_spinner_blades.size()):
		_spinner_blades[i].rotation.z += _spinner_vel[i] * delta
		_spinner_vel[i] = move_toward(_spinner_vel[i], 0.8, 18.0 * delta)

	# 喷口常驻微弱提示蒸汽
	_vent_steam_timer -= delta
	if _vent_steam_timer <= 0.0:
		_vent_steam_timer = 0.55
		for vp in VENT_POSITIONS:
			_spawn_vent_steam(vp, 1)

	var in_fever: bool = fever_timer > 0.0 or drop_bonus_timer > 0.0
	var boss_launched: bool = _can_boss_bounce()
	for m in _bumper_mats:
		if in_fever:
			m.albedo_color = Color(1.0, 0.88, 0.24)
			m.emission = Color(1.0, 0.78, 0.16)
			m.emission_energy_multiplier = 2.6
		elif boss_launched:
			m.albedo_color = Color(1.0, 0.56, 0.18)
			m.emission = Color(1.0, 0.60, 0.18)
			m.emission_energy_multiplier = 1.65
		else:
			m.albedo_color = Color(0.72, 0.34, 0.20)
			m.emission = Color(0.85, 0.38, 0.16)
			m.emission_energy_multiplier = 0.36

	_guide_phase += delta * (7.5 if in_fever else 3.2)
	for i in range(_guide_dash_mats.size()):
		var wave: float = 0.45 + 0.55 * maxf(0.0, sin(_guide_phase - float(i) * 0.6))
		if in_fever:
			_guide_dash_mats[i].albedo_color = Color(1.0, 0.88, 0.26).lerp(Color(1.0, 0.56, 0.12), 1.0 - wave)
		else:
			_guide_dash_mats[i].albedo_color = Color(0.14, 0.38, 0.46).lerp(Color(0.38, 0.96, 1.0), wave)

	for i in range(_target_bulb_mats.size()):
		var lit: bool = target_lit[i] or _target_flash_timer > 0.0
		for bmat in _target_bulb_mats[i]:
			if lit:
				bmat.albedo_color = Color(1.0, 0.94, 0.42)
				bmat.emission = Color(1.0, 0.84, 0.22)
				bmat.emission_energy_multiplier = 3.8 if _target_flash_timer > 0.0 else 2.6
			else:
				bmat.albedo_color = Color(0.45, 0.26, 0.18)
				bmat.emission = Color(0.85, 0.38, 0.14)
				bmat.emission_energy_multiplier = 0.45

	if hall_light != null:
		if in_fever:
			hall_light.light_color = hall_light.light_color.lerp(Color(1.0, 0.90, 0.56), minf(1.0, delta * 6.0))
			hall_light.light_energy = lerpf(hall_light.light_energy, 1.62, minf(1.0, delta * 6.0))
		else:
			hall_light.light_color = hall_light.light_color.lerp(_base_light_color, minf(1.0, delta * 4.0))
			hall_light.light_energy = lerpf(hall_light.light_energy, _base_light_energy, minf(1.0, delta * 4.0))

	if _jackpot_mat != null:
		if jackpot_cooldown_timer <= 0.0:
			var base_e: float = 3.1 if jackpot_boost_tier >= 2 else (2.3 if jackpot_boost_tier == 1 else 1.6)
			_jackpot_mat.emission = Color(1.0, 0.95, 0.56) if jackpot_boost_tier >= 1 else Color(1.0, 0.82, 0.22)
			_jackpot_mat.emission_energy_multiplier = base_e + 0.5 * sin(Time.get_ticks_msec() * 0.010)
		else:
			_jackpot_mat.emission_energy_multiplier = 0.22
	if _jackpot_ring_mat != null:
		_jackpot_ring_mat.albedo_color = Color(1.0, 0.98, 0.62, 0.96) if jackpot_boost_tier >= 1 else Color(1.0, 0.90, 0.34, 0.92 if jackpot_cooldown_timer <= 0.0 else 0.18)


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or player.has_swallowed_projectile or PinballRailCannon.is_any_aim_freezing() or (boss != null and boss.is_tutorial_slowmo_active):
		return
	_hitstop_active = true
	_hitstop_gen += 1
	var my_gen: int = _hitstop_gen
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_gen != _hitstop_gen:
		return
	_hitstop_active = false
	if not player.has_swallowed_projectile and not PinballRailCannon.is_any_aim_freezing() and (boss == null or not boss.is_tutorial_slowmo_active):
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.72, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(_new_phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_refresh_boss_hud()


func _build_hp_pips() -> void:
	for child in hp_row.get_children():
		if child is ColorRect:
			child.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.35, 0.95, 1.0)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	energy_bar.max_value = maxf(1.0, player.max_normal_energy)
	energy_bar.value = player.normal_energy
	energy_label.text = "%d" % int(roundf(player.normal_energy))
	var oc_float: float = player.overcharge_energy / 100.0
	overcharge_text.text = "爆槽 %.1f / %d" % [oc_float, player.overcharge_max]
	if PinballRailCannon.is_any_capturing():
		state_label.text = "状态：追光轨道炮筒发射中！（A/B/RB/X 可提前抢射）"
	elif player.is_pinball_rally_active():
		state_label.text = "状态：全景弹球狂欢！（松开 B 立刻停弹！）"
	elif _can_player_bounce():
		state_label.text = "状态：" + player.get_state_label_text() + "（可被弹射）"
	else:
		state_label.text = "状态：" + player.get_state_label_text() + "（按住 B + 初速度吃弹射）"


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	boss_hp_bar.max_value = boss.max_hp
	boss_hp_bar.value = boss.hp
	boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss.is_defeated:
		boss_phase_label.text = "✓ 试航合格"
		boss_phase_label.add_theme_color_override("font_color", Color(0.98, 0.96, 0.80))
	elif boss.phase == 2:
		boss_phase_label.text = "P2 · 朱红✗加速"
		boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.38, 0.22))
	else:
		boss_phase_label.text = "P1 · 黄旗测航"
		boss_phase_label.add_theme_color_override("font_color", Color(0.96, 0.86, 0.44))
	_refresh_meta_hud()


func _refresh_meta_hud() -> void:
	if combo_label != null:
		var wd: int = boss.wave_damage_dealt if boss != null else 0
		combo_label.text = "本波 %d/%d · 连撞 %d/%d" % [wd, BossPinballBeetle.WAVE_DAMAGE_CAP, bumper_hits_this_wave, BUMPER_WAVE_HIT_CAP]
	if target_label != null:
		var lit_count: int = _count_lit_targets()
		if jackpot_boost_tier >= 2:
			target_label.text = "灯靶 MAX!"
			target_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.34))
		elif jackpot_boost_tier == 1:
			target_label.text = "灯靶 %d/4 UP" % lit_count
			target_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
		else:
			target_label.text = "灯靶 %d/4" % lit_count
			target_label.add_theme_color_override("font_color", Color(1.0, 0.68, 0.30))
	if drop_label != null:
		var down_c: int = _count_drop_down()
		if drop_bonus_timer > 0.0:
			drop_label.text = "金灯 %.0fs" % drop_bonus_timer
			drop_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.42))
		else:
			drop_label.text = "坠靶 %d/4" % down_c
			drop_label.add_theme_color_override("font_color", Color(0.96, 0.86, 0.34))
	if fever_label != null:
		if fever_timer > 0.0:
			fever_label.text = "狂热 %.1fs (×2伤)" % fever_timer
			fever_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.26))
		else:
			fever_label.text = "狂热 0.0s"
			fever_label.add_theme_color_override("font_color", Color(0.68, 0.76, 0.84))
	if jackpot_label != null:
		if jackpot_cooldown_timer > 0.0:
			jackpot_label.text = "金钟 %.1fs" % jackpot_cooldown_timer
			jackpot_label.add_theme_color_override("font_color", Color(0.74, 0.72, 0.64))
		elif jackpot_boost_tier >= 2:
			jackpot_label.text = "金钟 16伤/8s!"
			jackpot_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.42))
		elif jackpot_boost_tier == 1:
			jackpot_label.text = "金钟 12伤/7s!"
			jackpot_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.34))
		else:
			jackpot_label.text = "金钟 就绪!"
			jackpot_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28))
	if rail_label != null:
		var parts: Array[String] = []
		var labels: Array[String] = ["左", "右", "中"]
		for i in range(mini(_rail_cannons.size(), 3)):
			var c: PinballRailCannon = _rail_cannons[i]
			if is_instance_valid(c):
				if c.state == PinballRailCannon.RailState.COOLDOWN:
					parts.append("%s%ds" % [labels[i], int(ceilf(c.cooldown_timer))])
				elif c.is_capturing():
					parts.append("%s发射" % labels[i])
				else:
					parts.append("%s✓" % labels[i])
		rail_label.text = "炮:" + " ".join(parts)
		rail_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0) if "✓" in rail_label.text else Color(0.68, 0.76, 0.84))


## 置顶主反击提示（随 Boss 状态/轨道炮实时切换，确保玩家任何瞬间一眼看懂最优反制！）
func _refresh_top_banner() -> void:
	if top_banner_label == null or boss == null:
		return
	var env_tag: String = ""
	if chamber_gravity_ratio < 0.15:
		env_tag += "[0g 失重] "
	elif not is_equal_approx(chamber_gravity_ratio, 1.0):
		env_tag += "[%.1fg] " % chamber_gravity_ratio
	if chamber_in_vacuum:
		env_tag += "[真空] "

	var txt: String = "主招：红激光按 [B+LB] 借满屋机关爆弹(18伤) · 跳进发光轨道炮 10/14 伤"
	var col: Color = Color(1.0, 0.90, 0.36)
	if PinballRailCannon.is_any_aim_freezing():
		txt = "轨道炮真时停！摇杆 360° 瞄准 Boss · 按 [A/B/RB/X] 立刻发射！"
		col = Color(1.0, 0.96, 0.38)
	elif PinballRailCannon.is_any_capturing():
		txt = "追光轨道滚轨中（无敌）！到炮口进入真时停瞄准！"
		col = Color(0.42, 0.96, 1.0)
	elif player != null and player.has_swallowed_projectile:
		txt = "吞弹真时停！摇杆 360° 选向（不推自动锁 Boss）· 反吐 4 伤！"
		col = Color(0.45, 0.98, 0.92)
	elif boss.is_defeated:
		txt = "试航合格！按 [R] 秒重打，或按 ` 切换其他 Boss"
		col = Color(0.96, 0.98, 0.82)
	elif boss.is_pinball_vulnerable():
		txt = "★ 弹球狂欢！按住 [B] 同弹（松开 B 停），撞满 18 HP！（追击炮/反吐不打断）"
		col = Color(0.42, 0.98, 1.0)
	else:
		match boss.state:
			BossPinballBeetle.BossState.HEAVY_TELEGRAPH, BossPinballBeetle.BossState.HEAVY_CHARGE, BossPinballBeetle.BossState.AERIAL_TELEGRAPH, BossPinballBeetle.BossState.AERIAL_DIVE, BossPinballBeetle.BossState.UPWARD_TELEGRAPH, BossPinballBeetle.BossState.UPWARD_RICOCHET:
				txt = "⚠ 红激光重冲！迎击按 [B+LB] 爆弹狂欢（或 [RB] 高速闪开）！"
				col = Color(1.0, 0.42, 0.24)
			BossPinballBeetle.BossState.TAIL_SWEEP_TELEGRAPH, BossPinballBeetle.BossState.TAIL_SWEEP_ACTIVE:
				txt = "黄光轻扫！单按 [LB] 0耗弹反震晕 1.1s！"
				col = Color(1.0, 0.92, 0.30)
			BossPinballBeetle.BossState.RIVET_TELEGRAPH, BossPinballBeetle.BossState.RIVET_FIRE:
				txt = "火星弹！单按 [LB] 吞弹真时停反吐 4 伤（B+LB 不吞弹！）"
				col = Color(1.0, 0.72, 0.30)
			BossPinballBeetle.BossState.HOP_SHOCKWAVE:
				txt = "贴地金波不可弹反！按 [A] 跳躲 / 空中 [X/J] 下劈！"
				col = Color(1.0, 0.84, 0.32)
			BossPinballBeetle.BossState.COOLING_VENT:
				txt = "散热破防！安全贴身 [X/J] 连斩 2 伤 / [B] 砸背 5 伤！"
				col = Color(1.0, 0.94, 0.42)
			BossPinballBeetle.BossState.STUN_FLIPPED:
				txt = "震晕掀盖！快接 [X/J] 连斩 2 伤 / [B] 重砸 5 伤！"
				col = Color(0.50, 0.98, 0.92)
			_:
				pass
	top_banner_label.text = env_tag + txt
	top_banner_label.add_theme_color_override("font_color", col)
	if top_banner != null:
		var style := top_banner.get_theme_stylebox("panel") as StyleBoxFlat
		if style != null:
			style.border_color = col


func _show_toast(message: String, color: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 3.0


func _create_cjk_system_font() -> SystemFont:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])
	return sf


func _apply_cjk_system_font() -> void:
	if _sys_font == null:
		return
	var hud_node := get_node_or_null("HUD")
	if hud_node != null:
		_apply_font_recursive(hud_node, _sys_font)
	for n in get_tree().get_nodes_in_group(&"cjk_label3d"):
		if n is Label3D:
			(n as Label3D).font = _sys_font


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
