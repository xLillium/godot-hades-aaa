class_name StyxActorRig
extends Node2D

## All silhouettes are drawn in a right-facing pose, anchored at the feet.
##
## Animation model: every actor owns a table of clips (idle, locomotion, attack
## phases, recoil...). A clip is an ordered list of keyframes. A keyframe names
## the painted canvas to show (a cell of a horizontal strip sheet from
## assets/sprites/sheets/manifest.json when present, otherwise one of the master
## paintings) plus procedural layering: volume-preserving squash, lean and
## offset. Keyframe channels are eased between frames and exponentially
## smoothed across clip changes, so transitions never pop. Secondary layers
## (Verlet cloth, embers, foot dust, sword glint, breathing) ride on top.
const INK: Color = Color("#110e1b")
const GOLD: Color = Color("#f0ba61")
const IVORY: Color = Color("#ffedc5")
const SKIN: Color = Color("#d79570")
const IRON: Color = Color("#4b5267")
const SILVER: Color = Color("#c1d5cd")
const RED: Color = Color("#d93049")
const JADE: Color = Color("#64e7b6")
const VIOLET: Color = Color("#ae78ff")

var identity: String = "kaelen"
var facing: Vector2 = Vector2.RIGHT
var gait: float = 0.0
var pace: float = 0.0
var strike: float = 0.0
var flash: float = 0.0
var anticipation: bool = false
var sprite: Sprite2D
const ACTOR_INK := preload("res://scripts/entities/actor_ink.gdshader")
static var _ink: ShaderMaterial
var stature: float = 1.0
var height: float = 112.0
var head_socket: Node2D
var _painted_head: Vector2
var _rest_scale: float = 1.0
var _rest_rim := 0.45
var _dash_lift := 0.0
var _hub_lighting := false
var _hovers: bool
var _side_margin := 4
var _rim_color := Color("#c84228")
var _shadow: StyxContactShadow
var _rear_foot: Vector2
var _lead_foot: Vector2
# Boot positions on the source canvases, including the flying figures' ground projection.
const FOOTPRINTS := {
	"kaelen": Vector4(91, 244, 197, 230),
	"cinder_skull": Vector4(77, 249, 167, 249),
	"stygian_brute": Vector4(106, 215, 191, 244),
	"aegis_hoplite": Vector4(108, 199, 193, 244),
	"ashen_bombardier": Vector4(76, 244, 181, 222),
	"wraith_weaver": Vector4(98, 249, 151, 249),
	"shade_stalker": Vector4(77, 196, 209, 246),
	"nyxara": Vector4(185, 315, 229, 373),
}
var rest_art: Texture2D
var strike_art: Texture2D
var dash_art: Texture2D
var windup_art: Texture2D
var recover_art: Texture2D
var impact_frames: int = 0
var hit_recoil: float = 0.0
var _impact_direction: Vector2
var _flash_tween: Tween
const ENEMY_FLASH_TIME := 0.075
const ENEMY_FLASH_PEAK := 0.58
const RECOIL_TIME := 0.13
## Tiered enemy recoil: (lean degrees, squash/shear gain, settle seconds) per tier.
## Hit 1 and Hit 2 stagger crisply too, so a foe never stands frozen between swings.
const RECOIL_TIERS: Array[Vector3] = [Vector3(13.0, 1.35, 0.16), Vector3(-16.0, 1.15, 0.19), Vector3(18.0, 1.6, 0.22)]
## Struck foes render above combat VFX (air_fx = 40) while the flash reads.
const HIT_FLASH_Z := 46
const FLASH_Z_THRESHOLD := 0.04
# Horizontal head registration on the 256px rest/strike paintings.
const HEAD_X := {
	"cinder_skull": Vector2(77, 77), "shade_stalker": Vector2(103, 172),
	"aegis_hoplite": Vector2(139, 137), "ashen_bombardier": Vector2(182, 182),
	"wraith_weaver": Vector2(143, 111), "stygian_brute": Vector2(130, 168),
}

# Rear and leading sole contacts in the action paintings' original pixel coordinates.
const ATTACK_FEET := {
	"kaelen": Vector4(25, 245, 124, 234),
	"nyxara": Vector4(186, 373, 214, 329),
	"stygian_brute": Vector4(93, 244, 201, 227),
	"aegis_hoplite": Vector4(48, 243, 139, 227),
	"shade_stalker": Vector4(30, 244, 144, 203),
	"wraith_weaver": Vector4(69, 244, 153, 217),
}

const KAELEN_CLIPS: Array[String] = ["idle", "run", "hit1", "hit2", "hit3", "dash_strike", "dash", "cast", "special", "hitstun"]
const FOE_CLIPS: Array[String] = ["idle", "move", "windup", "strike", "recoil"]
const ATTACK_CLIPS: Array[String] = ["hit1", "hit2", "hit3", "dash_strike"]
const SNAPPY_CLIPS: Array[String] = ["hit1", "hit2", "hit3", "dash_strike", "dash", "cast", "special", "hitstun", "windup", "strike", "recoil", "dead"]
# Neck/back sockets for the scarf root and blade tips on Kaelen's 256px paintings.
const SCARF_ROOT := {
	"rest": Vector2(124, 78), "windup": Vector2(170, 96), "strike": Vector2(102, 124),
	"dash": Vector2(182, 104), "recover": Vector2(182, 104),
}
const SWORD_TIP := {
	"rest": Vector2(196, 186), "windup": Vector2(158, 188), "strike": Vector2(243, 156),
	"dash": Vector2(109, 62), "recover": Vector2(108, 65),
}
const NYX_RIBBON_ROOT := Vector2(198, 150)
const CLOTH_NODES := 7
const EMBER_CAP := 40
const DUST_CAP := 24
## Rig moved further than this in one tick (room load, respawn): reset secondaries.
const TELEPORT_JUMP := 160.0
## The 2px Hades ink contour is specified in screen pixels at 1080p; the room
## camera draws the world at this zoom.
const OUTLINE_SCREEN_PX := 2.0
const CAMERA_ZOOM := 1.44
## Kaelen never reads shorter than this fraction of his rest stature on any frame.
const KAELEN_MIN_STATURE := 0.97
## Painted-scale normalisation per Kaelen strip cell, measured offline from each
## cell's opaque non-cape body area vs. the idle cells (sqrt area ratio). The
## lunge/dash cells were painted ~0.68x smaller; this keeps head-to-foot scale
## constant across clips. Floor 0.97 = never trimmed more than 3%.
const KAELEN_CELL_NORM := {
	"idle": [1.002, 0.987, 1.010, 1.002],
	"run": [0.971, 0.981, 0.972, 0.970, 0.973, 0.970],
	"hit1": [0.970, 1.084, 1.087, 0.997],
	"hit2": [0.974, 1.075, 1.072, 1.001],
	"hit3": [0.987, 1.475, 1.482, 0.995],
	"dash_strike": [1.123, 1.480, 1.479, 1.079],
	"dash": [1.145, 1.179, 1.134, 1.002],
	"cast": [0.970, 0.994, 1.000, 1.002],
	"special": [0.978, 1.077, 0.979, 1.001],
	"hitstun": [1.070, 0.970, 1.000],
}
## Nyxara holds her last hover cell this long while her hips descend into the
## windup coil (two anim frames), then eases the crouch cell in.
const NYX_BRIDGE_TIME := 0.11
const NYX_SETTLE_RATE := 27.0
## Body lean/hips glide between Nyxara's stances (slower than the cell settle so
## hover -> mantle crouch -> whip flourish reads as weighted in-betweens).
const NYX_GLIDE_RATE := 15.0
## Kaelen's run cadence is locked to real ground travel: one strip cell per
## RUN_CELL_PX of world distance (6 cells = one two-footfall cycle per 114px).
const RUN_CELL_PX := 19.0
const RUN_MIN_CADENCE := 9.0
## Shadow Dash progress bands: launch push-off, airborne lunge, brake/exit.
const DASH_LAUNCH_END := 0.28
const DASH_BRAKE_START := 0.72
const DASH_SPAN_DEFAULT := 0.165
## Dash body targets (squash, lean, reach x, lift px) per band; skew rides in w of DASH_SKEW.
const DASH_LAUNCH := Vector4(0.10, 0.22, -3.0, 0.0)
const DASH_MID := Vector4(0.17, 0.12, 8.0, 6.0)
const DASH_BRAKE_IN := Vector4(-0.02, -0.12, -4.0, 0.0)
const DASH_BRAKE_OUT := Vector4(0.04, 0.06, 2.0, 0.0)
const DASH_SKEW := Vector4(0.12, 0.07, -0.11, 0.05)
## Follow-through: the first part of every melee recovery holds the last active
## cell (lunge extended, cape still travelling) before easing to guard.
const FOLLOW_THROUGH_HOLD := 0.42
const LOCO_CLIPS: Array[String] = ["run", "move", "dash"]
const STRIDE_CLIPS: Array[String] = ["run", "move"]
const PHASES: Array[String] = ["windup", "strike", "recover"]
const KAELEN_BOOST_RIM := Color("#fff2cf")
const SURROUND_RADIUS := 230.0
const SURROUND_COUNT := 3
# Rhythm per archetype: breathing rate (Hz), breathing depth, hover bob (px).
const RHYTHM := {
	"kaelen": Vector3(0.42, 0.013, 0.0), "nyxara": Vector3(0.30, 0.016, 5.0),
	"cinder_skull": Vector3(1.10, 0.020, 5.5), "stygian_brute": Vector3(0.34, 0.024, 0.0),
	"aegis_hoplite": Vector3(0.48, 0.012, 0.0), "ashen_bombardier": Vector3(0.62, 0.016, 0.0),
	"wraith_weaver": Vector3(0.40, 0.014, 4.5), "shade_stalker": Vector3(0.85, 0.012, 0.0),
}

var _canvas_w: float = 256.0
var _reg: String = ""
var _clips: Dictionary = {}
var _clip_name: String = "idle"
var _subphase: String = ""
var _clip_phase: float = 0.0
var _seg_phase: float = 0.0
var _frame: int = -1
var _frame_mix: float = 0.0
var _want_clip: String = "idle"
var _want_sub: String = ""
# Sampled keyframe, mutated in place every tick (no per-tick Dictionary allocation).
var _key_now: Dictionary = {}
var _clip_time: float = 0.0
var _sub_progress: float = 0.0
var _reach_peak: float = 0.0
var _recover_progress: float = -1.0
var _phase0: float = 0.0
var _air_now: float = 0.0
var _float_y: float = 0.0
var _float_x: float = 0.0
var _wing_phase: float = 0.0
var _nyx_wing: float = 0.0
var _nyx_layer: Vector4 = Vector4.ZERO
var _biome: String = ""
var _rim_boost: float = 0.0
var _surround_goal: float = 0.0
var _surround_clock: float = 0.0
var _last_gp: Vector2 = Vector2.ZERO
var _gp_valid: bool = false
var _time: float = 0.0
var _sq: float = 0.0
var _rot: float = 0.0
var _off: Vector2 = Vector2.ZERO
var _pose_ready: bool = false
var _impact_sq: float = 0.0
var _hurt_time: float = 0.0
var _z_boosted: bool = false
var _dissolve: float = 0.0
var _recoil_tier: int = 1
var _recoil_span: float = RECOIL_TIME
var _bridge_tex: Texture2D
var _bridge_reg: String = "rest"
var _bridge_span: float = 0.0
var _nyx_settle: float = 0.0
var _nyx_settle_sign: float = 0.0
var _settle_clip: String = ""
var _follow_whipped: bool = false
# Distance-locked stride, articulated dash and combo shear layers (value types only).
var _travel: float = 0.0
var _stride_w: float = 0.0
var _dash_w: float = 0.0
var _dash_span: float = DASH_SPAN_DEFAULT
var _dash_stage: int = -1
var _dash_pose: Vector4 = Vector4.ZERO
var _dash_skew: float = 0.0
var _banner: float = 0.0
var _combo_skew_goal: float = 0.0
var _skew: float = 0.0
var _nyx_lean_lag: float = 0.0
var _nyx_skew: float = 0.0
var _stride_now: Vector4 = Vector4.ZERO
var _run_cells: float = 6.0
var _rng := RandomNumberGenerator.new()
# Secondary motion
var _cloth_pts: PackedVector2Array = PackedVector2Array()
var _cloth_prev: PackedVector2Array = PackedVector2Array()
var _cloth_seg: float = 8.5
var _cloth_lines: Array[Line2D] = []
var _cloth_anchor: Vector2
var _front: Node2D
var _glint: float = 0.0
var _glint_local: Vector2
var _glint_drawn: bool = false
var _glint_poly_a: PackedVector2Array = PackedVector2Array()
var _glint_poly_b: PackedVector2Array = PackedVector2Array()
# Fixed-capacity particle pools (swap-remove); nothing is allocated while they run.
var _ember_p: PackedVector2Array = PackedVector2Array()
var _ember_v: PackedVector2Array = PackedVector2Array()
var _ember_t: PackedFloat32Array = PackedFloat32Array()
var _ember_max: PackedFloat32Array = PackedFloat32Array()
var _ember_n: int = 0
var _dust_p: PackedVector2Array = PackedVector2Array()
var _dust_v: PackedVector2Array = PackedVector2Array()
var _dust_t: PackedFloat32Array = PackedFloat32Array()
var _dust_max: PackedFloat32Array = PackedFloat32Array()
var _dust_r: PackedFloat32Array = PackedFloat32Array()
var _dust_n: int = 0
var _ember_clock: float = 0.0
var _last_speed: float = 0.0


func _ready() -> void:
	_rng.seed = hash(get_instance_id())
	# Desynchronise breathing/stride so neighbouring foes never move in lockstep.
	_phase0 = _rng.randf() * TAU
	_time = _rng.randf() * 8.0
	_hovers = identity == "cinder_skull" or identity == "wraith_weaver"
	_ember_p.resize(EMBER_CAP)
	_ember_v.resize(EMBER_CAP)
	_ember_t.resize(EMBER_CAP)
	_ember_max.resize(EMBER_CAP)
	_dust_p.resize(DUST_CAP)
	_dust_v.resize(DUST_CAP)
	_dust_t.resize(DUST_CAP)
	_dust_max.resize(DUST_CAP)
	_dust_r.resize(DUST_CAP)
	_glint_poly_a.resize(4)
	_glint_poly_b.resize(4)
	# Nyxara stands ~1.45x Kaelen (a Fury over the hero, never swallowing him).
	stature = 1.365 if identity == "nyxara" else (1.3 if identity == "stygian_brute" else 1.0)
	height = 126.0
	match identity:
		"kaelen":
			height = 152.0
			_rest_rim = 0.88
			_rim_color = Color("#ffcf96")
			windup_art = AssetRegistry.get_texture("sprites/hero_kaelen_windup.png")
			strike_art = AssetRegistry.get_texture("sprites/hero_kaelen_lunge.png")
			recover_art = AssetRegistry.get_texture("sprites/hero_kaelen_recover.png")
			dash_art = AssetRegistry.get_texture("sprites/hero_kaelen_dash.png")
		"nyxara":
			height = 222.0
			_rest_rim = 0.98
			# Warm magenta key rim: she is lit by the room, not self-lit lavender.
			_rim_color = Color("#ff6f9f")
			strike_art = AssetRegistry.get_texture("sprites/boss_nyxara_attack.png")
			windup_art = AssetRegistry.get_texture("sprites/boss_nyxara_whip_windup.png")
		"cinder_skull":
			height = 82.0
			_side_margin = 34
		"stygian_brute":
			height = 158.0
			_side_margin = 26
		"shade_stalker":
			_side_margin = 13
			_rim_color = Color("#9854e8")
		"wraith_weaver":
			_side_margin = 30
			_rim_color = Color("#9854e8")
		"aegis_hoplite":
			_side_margin = 17
			_rim_color = Color("#c48d3b")
		"ashen_bombardier":
			_side_margin = 51
	if identity in ["stygian_brute", "shade_stalker", "wraith_weaver", "aegis_hoplite"]:
		strike_art = AssetRegistry.get_texture("sprites/enemy_%s_attack.png" % identity)
	var radius := 34.0 if identity == "nyxara" else (30.0 if identity == "kaelen" else 24.0 * stature)
	_shadow = StyxContactShadow.new(radius)
	add_child(_shadow)
	_shadow.set_caster_height(height * (0.82 if identity == "nyxara" else 1.0))
	var prefix: String = "hero" if identity == "kaelen" else ("boss" if identity == "nyxara" else "enemy")
	rest_art = AssetRegistry.get_texture("sprites/%s_%s.png" % [prefix, identity])
	_key_now = {"tex": rest_art, "reg": "rest", "socket": "rest", "sq": 0.0, "rot": 0.0, "off": Vector2.ZERO, "glint": false, "contact": false, "norm": 1.0}
	_build_clips()
	if rest_art != null:
		_canvas_w = float(rest_art.get_width())
		if _ink == null:
			_ink = ShaderMaterial.new()
			_ink.shader = ACTOR_INK
		sprite = Sprite2D.new()
		sprite.material = _ink
		sprite.set_instance_shader_parameter("rim_strength", _rest_rim)
		sprite.set_instance_shader_parameter("rim_color", _rim_color)
		sprite.set_instance_shader_parameter("enemy_flash", identity != "kaelen")
		sprite.set_instance_shader_parameter("dissolve_color", _rim_color.lightened(0.25))
		match identity:
			"kaelen": sprite.modulate = Color(1.24, 1.20, 1.16)
			"stygian_brute": sprite.modulate = Color(1.22, 1.18, 1.14)
			"nyxara":
				sprite.modulate = Color(1.08, 1.0, 1.05)
				sprite.set_instance_shader_parameter(&"rim_floor", 0.32)
				sprite.set_instance_shader_parameter(&"ambient_tint", _nyx_ambient("tartarus"))
				sprite.set_instance_shader_parameter(&"floor_bounce", _nyx_bounce("tartarus"))
		_build_secondary_back()
		_set_art(rest_art, "rest")
		sprite.scale = Vector2.ONE * _rest_scale
		add_child(sprite)
		_front = Node2D.new()
		_front.name = "FrontFx"
		_front.draw.connect(_draw_front)
		add_child(_front)
		_update_rim()
		_ground_shadow(1.0, 0.0, 0.0, 0.0)
		_reset_cloth(1.0)
	if identity != "kaelen":
		head_socket = Node2D.new()
		add_child(head_socket)
		head_socket.position = Vector2(0, -height)
		_update_head_socket(1.0)


func _notification(what: int) -> void:
	# EnemyBase.die() hides the health socket and reparents a still-flashing rig to
	# play out its final beat: burn it away instead of a flat fade.
	if what == NOTIFICATION_PARENTED and identity != "kaelen" and head_socket != null and not head_socket.visible and _dissolve <= 0.0:
		banish(ENEMY_FLASH_TIME)


# ---------------------------------------------------------------- clip tables

func _key(tex: Texture2D, reg: String, sq: float, rot: float, off: Vector2, flags: String = "") -> Dictionary:
	if tex == null:
		tex = rest_art
		reg = "rest"
	return {"tex": tex, "reg": reg, "socket": reg, "sq": sq, "rot": rot, "off": off, "glint": flags.contains("g"), "contact": flags.contains("c"), "norm": 1.0}


func _clip(frames: Array, fps: float, loop: bool, segs: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	return {"frames": frames, "fps": fps, "loop": loop, "segs": segs, "sheet": false}


func _build_clips() -> void:
	_clips.clear()
	if identity == "kaelen":
		_build_kaelen_clips()
	else:
		_build_foe_clips()
	_apply_sheet_manifest()
	if _clips.has("run"):
		_run_cells = float(((_clips["run"] as Dictionary)["frames"] as Array).size())


func _build_kaelen_clips() -> void:
	var r := rest_art
	var w := windup_art
	var l := strike_art
	var d := dash_art
	var v := recover_art
	# Idle: a slow inhale lifts the chest (stretch) and settles back.
	_clips["idle"] = _clip([
		_key(r, "rest", 0.0, 0.0, Vector2(0, 0)),
		_key(r, "rest", -0.006, 0.004, Vector2(0, -0.4)),
		_key(r, "rest", -0.012, 0.008, Vector2(0, -0.9)),
		_key(r, "rest", -0.015, 0.008, Vector2(0, -1.2)),
		_key(r, "rest", -0.009, 0.004, Vector2(0, -0.7)),
		_key(r, "rest", -0.002, 0.0, Vector2(0, -0.2)),
	], 7.0, true)
	# Run: contact (squash, dust) -> down -> passing (stretch) -> up, twice per cycle.
	_clips["run"] = _clip([
		_key(r, "rest", 0.040, 0.07, Vector2(1, 0), "c"),
		_key(r, "rest", 0.055, 0.08, Vector2(2, 1.5)),
		_key(r, "rest", -0.020, 0.07, Vector2(1, -3.0)),
		_key(r, "rest", -0.038, 0.06, Vector2(0, -5.5)),
		_key(r, "rest", 0.040, 0.07, Vector2(1, 0), "c"),
		_key(r, "rest", 0.055, 0.08, Vector2(2, 1.5)),
		_key(r, "rest", -0.020, 0.07, Vector2(1, -3.0)),
		_key(r, "rest", -0.038, 0.06, Vector2(0, -5.5)),
	], 16.0, true)
	# Hit 1 cleave: coil back, smear forward, follow through, overshoot, recover.
	_clips["hit1"] = _clip([
		_key(w, "windup", 0.040, -0.05, Vector2(-4, 0)),
		_key(w, "windup", 0.085, -0.10, Vector2(-9, 1)),
		_key(l, "strike", -0.100, 0.06, Vector2(6, 0), "g"),
		_key(l, "strike", -0.040, 0.045, Vector2(12, 0), "g"),
		_key(l, "strike", 0.060, 0.02, Vector2(15, 0)),
		_key(v, "recover", 0.030, -0.01, Vector2(8, 0)),
		_key(v, "recover", 0.005, 0.0, Vector2(3, 0)),
		_key(r, "rest", 0.0, 0.0, Vector2.ZERO),
	], 22.0, false, Vector2i(2, 3))
	# Hit 2 reverse sweep: blade cocked high-back, whipped through to a low guard.
	_clips["hit2"] = _clip([
		_key(v, "recover", 0.030, 0.04, Vector2(-2, 0)),
		_key(v, "recover", 0.070, 0.08, Vector2(-6, 1)),
		_key(l, "strike", -0.080, -0.05, Vector2(8, 0), "g"),
		_key(w, "windup", -0.030, -0.06, Vector2(12, 0), "g"),
		_key(w, "windup", 0.050, -0.02, Vector2(13, 0)),
		_key(w, "windup", 0.020, -0.01, Vector2(8, 0)),
		_key(r, "rest", 0.010, 0.0, Vector2(3, 0)),
		_key(r, "rest", 0.0, 0.0, Vector2.ZERO),
	], 22.0, false, Vector2i(2, 3))
	# Hit 3 heavy lunge: deep coiled crouch, long stretch, heavy overshoot.
	_clips["hit3"] = _clip([
		_key(w, "windup", 0.050, -0.08, Vector2(-6, 0)),
		_key(w, "windup", 0.100, -0.16, Vector2(-13, 2)),
		_key(d, "dash", 0.120, -0.10, Vector2(-12, 3)),
		_key(l, "strike", -0.160, 0.08, Vector2(12, 0), "g"),
		_key(l, "strike", -0.060, 0.06, Vector2(22, 0), "g"),
		_key(l, "strike", 0.090, 0.03, Vector2(26, 1)),
		_key(v, "recover", 0.040, 0.0, Vector2(16, 0)),
		_key(v, "recover", 0.010, 0.0, Vector2(7, 0)),
		_key(r, "rest", 0.0, 0.0, Vector2.ZERO),
	], 20.0, false, Vector2i(3, 3))
	_clips["dash_strike"] = _clip([
		_key(d, "dash", -0.140, 0.10, Vector2(4, 0)),
		_key(l, "strike", -0.120, 0.07, Vector2(14, 0), "g"),
		_key(l, "strike", 0.070, 0.03, Vector2(20, 0), "g"),
		_key(v, "recover", 0.030, 0.0, Vector2(12, 0)),
		_key(v, "recover", 0.005, 0.0, Vector2(5, 0)),
		_key(r, "rest", 0.0, 0.0, Vector2.ZERO),
	], 22.0, false, Vector2i(0, 3))
	# Shadow Dash: stretched along the line of travel, easing back at the end.
	_clips["dash"] = _clip([
		_key(d, "dash", -0.100, 0.10, Vector2(2, -1)),
		_key(d, "dash", -0.160, 0.12, Vector2(4, -2)),
		_key(d, "dash", -0.140, 0.11, Vector2(4, -2)),
		_key(d, "dash", -0.070, 0.06, Vector2(2, -1)),
	], 24.0, false)
	_clips["cast"] = _clip([
		_key(w, "windup", 0.040, -0.05, Vector2(-3, 0)),
		_key(w, "windup", 0.080, -0.10, Vector2(-7, 1)),
		_key(l, "strike", -0.100, 0.05, Vector2(6, 0), "g"),
		_key(l, "strike", -0.030, 0.03, Vector2(9, 0)),
		_key(v, "recover", 0.020, 0.0, Vector2(4, 0)),
		_key(r, "rest", 0.0, 0.0, Vector2.ZERO),
	], 16.0, false)
	_clips["special"] = _clip([
		_key(v, "recover", 0.050, 0.05, Vector2(-2, 0)),
		_key(w, "windup", 0.100, -0.12, Vector2(-8, 2)),
		_key(d, "dash", -0.120, 0.12, Vector2(8, 0)),
		_key(l, "strike", -0.080, 0.06, Vector2(16, 0), "g"),
		_key(l, "strike", 0.070, 0.02, Vector2(18, 0)),
		_key(v, "recover", 0.020, 0.0, Vector2(8, 0)),
		_key(r, "rest", 0.0, 0.0, Vector2.ZERO),
	], 18.0, false)
	_clips["hitstun"] = _clip([
		_key(r, "rest", -0.060, -0.12, Vector2(-8, 0)),
		_key(r, "rest", 0.050, -0.08, Vector2(-6, 0)),
		_key(r, "rest", 0.020, -0.03, Vector2(-3, 0)),
		_key(r, "rest", 0.0, 0.0, Vector2.ZERO),
	], 18.0, false)
	_clips["dead"] = _clip([
		_key(r, "rest", 0.040, -0.10, Vector2(-2, 0)),
		_key(r, "rest", 0.080, -0.24, Vector2(-5, 2)),
		_key(r, "rest", 0.120, -0.40, Vector2(-8, 4)),
		_key(r, "rest", 0.140, -0.46, Vector2(-9, 5)),
	], 10.0, false)


func _build_foe_clips() -> void:
	var r := rest_art
	var s := strike_art
	var s_reg := "strike" if strike_art != null else "rest"
	var w := windup_art if windup_art != null else s
	var w_reg := "windup" if windup_art != null else s_reg
	var rhythm: Vector3 = RHYTHM.get(identity, Vector3(0.5, 0.014, 0.0))
	var hover: float = rhythm.z
	var depth: float = rhythm.y
	var idle: Array[Dictionary] = []
	for i: int in 6:
		var wave := sin(TAU * float(i) / 6.0)
		idle.append(_key(r, "rest", -depth * (0.5 + 0.5 * wave), 0.012 * wave, Vector2(0, -hover * (0.5 + 0.5 * wave) - 0.6 * (0.5 + 0.5 * wave))))
	_clips["idle"] = _clip(idle, 6.0 * rhythm.x / 0.5, true)
	var move: Array[Dictionary] = []
	for i: int in 6:
		var stride := float(i) / 6.0
		var contact := i % 3 == 0
		var lift := absf(sin(PI * stride * 2.0))
		if _hovers:
			move.append(_key(r, "rest", -0.02 * lift, 0.05 + 0.03 * sin(TAU * stride), Vector2(1, -hover - 3.0 * lift)))
		else:
			move.append(_key(r, "rest", 0.035 if contact else -0.03 * lift, 0.05, Vector2(1, -4.0 * lift), "c" if contact else ""))
	_clips["move"] = _clip(move, 11.0, true)
	# Anticipation: an unmistakable coil away from the target that holds and trembles.
	_clips["windup"] = _clip([
		_key(r, "rest", 0.050, -0.05, Vector2(-4, 0)),
		_key(w, w_reg, 0.090, -0.09, Vector2(-8, 1)),
		_key(w, w_reg, 0.120, -0.12, Vector2(-11, 2)),
		_key(w, w_reg, 0.135, -0.13, Vector2(-12, 2)),
	], 10.0, false)
	# Strike: lunge stretch, overshoot squash, settle.
	_clips["strike"] = _clip([
		_key(s, s_reg, -0.120, 0.08, Vector2(8, 0)),
		_key(s, s_reg, -0.060, 0.06, Vector2(14, 0)),
		_key(s, s_reg, 0.060, 0.02, Vector2(12, 0)),
		_key(s, s_reg, 0.020, 0.0, Vector2(8, 0)),
	], 18.0, false)
	_clips["recoil"] = _clip([
		_key(r, "rest", -0.080, -0.12, Vector2(-6, 0)),
		_key(r, "rest", 0.040, -0.06, Vector2(-4, 0)),
		_key(r, "rest", 0.0, -0.02, Vector2(-1, 0)),
	], 16.0, false)


## Swap fallback keyframes for real strip-sheet cells when Lane A's sheets are on
## disk, keeping a damped copy of the procedural layering on each cell.
func _apply_sheet_manifest() -> void:
	var manifest: Dictionary = AssetRegistry.load_sprite_manifest()
	var actors: Dictionary = manifest.get("actors", {}) as Dictionary
	if not actors.has(identity):
		return
	var entry: Dictionary = actors[identity] as Dictionary
	var cell_w: int = int(entry.get("cell_w", 384 if identity == "nyxara" else 256))
	var cell_h: int = int(entry.get("cell_h", cell_w))
	var clips: Dictionary = entry.get("clips", {}) as Dictionary
	var norms: Dictionary = KAELEN_CELL_NORM if identity == "kaelen" else {}
	for clip_name: Variant in clips.keys():
		var spec: Dictionary = clips[clip_name] as Dictionary
		var sheet_path: String = String(spec.get("sheet", ""))
		var strip: Texture2D = AssetRegistry.get_sheet_texture(sheet_path)
		if strip == null or cell_w <= 0 or cell_h <= 0:
			continue
		var count: int = mini(int(spec.get("frames", 0)), int(float(strip.get_width()) / float(cell_w)))
		if count < 1:
			continue
		var fallback: Dictionary = _clips.get(String(clip_name), {}) as Dictionary
		var guide: Array = fallback.get("frames", []) as Array
		var frames: Array[Dictionary] = []
		for i: int in count:
			# Cells are shared per archetype (boot-preloaded by AssetRegistry).
			var cell: AtlasTexture = AssetRegistry.get_sheet_cell(sheet_path, i, cell_w, cell_h)
			if cell == null:
				break
			var key := _key(cell, "rest", 0.0, 0.0, Vector2.ZERO)
			var norm: Array = norms.get(String(clip_name), []) as Array
			if i < norm.size():
				key["norm"] = float(norm[i])
			if not guide.is_empty():
				var g: Dictionary = guide[roundi(float(i) * float(guide.size() - 1) / float(maxi(count - 1, 1)))] as Dictionary
				# The cells carry the pose; keep half the procedural layering for weight.
				key["sq"] = float(g["sq"]) * 0.5
				key["rot"] = float(g["rot"]) * 0.35
				key["off"] = (g["off"] as Vector2) * 0.5
				key["glint"] = g["glint"]
				key["contact"] = g["contact"]
				key["socket"] = g["socket"]
			frames.append(key)
		if frames.is_empty():
			continue
		var segs: Vector2i = fallback.get("segs", Vector2i(-1, -1)) as Vector2i
		if segs.x >= 0 and not guide.is_empty():
			var ratio := float(count) / float(guide.size())
			segs = Vector2i(roundi(segs.x * ratio), maxi(1, roundi(segs.y * ratio)))
		var clip := _clip(frames, float(spec.get("fps", fallback.get("fps", 12.0))), bool(spec.get("loop", fallback.get("loop", true))), segs)
		clip["sheet"] = true
		_clips[String(clip_name)] = clip


# ------------------------------------------------------------ registration

func set_biome(biome: String) -> void:
	_biome = biome
	_hub_lighting = identity == "kaelen" and biome == "hub"
	if sprite == null:
		return
	if identity in ["stygian_brute", "shade_stalker"] and biome == "asphodel":
		_rim_color = Color("#ffbe64")
		_rest_rim = 0.91
		if identity == "shade_stalker":
			sprite.modulate = Color(1.16, 1.13, 1.10)
	elif identity == "nyxara":
		# Seat the boss in the chamber light: dimmer warm ambient, hot magenta rim.
		_rim_color = Color("#ff7a92") if biome in ["tartarus", "fury"] else Color("#ff6fb4")
		sprite.set_instance_shader_parameter(&"ambient_tint", _nyx_ambient(biome))
		sprite.set_instance_shader_parameter(&"floor_bounce", _nyx_bounce(biome))
	elif identity == "kaelen" and biome == "asphodel":
		_rim_boost = maxf(_rim_boost, 1.0)
	_update_rim()


func _nyx_ambient(biome: String) -> Color:
	match biome:
		"asphodel":
			return Color(0.97, 0.86, 0.80)
		"sanctum", "hub":
			return Color(0.96, 0.92, 0.95)
	# Tartarus / Fury: cooler obsidian-violet ambient so the magenta rim carries her.
	return Color(0.88, 0.80, 0.93)


## Obsidian-violet floor bounce (alpha = strength) that seats her lower body in
## the chamber's shadow, so she never reads as a flat self-lit cut-out.
func _nyx_bounce(biome: String) -> Color:
	match biome:
		"asphodel":
			return Color(0.62, 0.36, 0.40, 0.30)
		"sanctum", "hub":
			return Color(0.64, 0.56, 0.74, 0.22)
	return Color(0.42, 0.28, 0.62, 0.42)


func _update_rim() -> void:
	var rim_strength := 0.95 if anticipation else _rest_rim
	var color := _rim_color
	if identity == "kaelen":
		# White-gold separation rim + halo when swarmed or in busy Asphodel.
		color = _rim_color.lerp(KAELEN_BOOST_RIM, _rim_boost)
		rim_strength += 0.34 * _rim_boost
		sprite.set_instance_shader_parameter(&"halo_color", Color(1.0, 0.9, 0.62, 0.55 * _rim_boost))
	sprite.set_instance_shader_parameter(&"rim_color", color)
	sprite.set_instance_shader_parameter(&"rim_strength", 0.14 if _hub_lighting else rim_strength)
	sprite.set_instance_shader_parameter(&"key_rim", _key_rim())
	if _shadow != null:
		_shadow.set_halo(_floor_halo())


## Hades figure-ground key: a crisp world-fixed top-left ink-edge rim (alpha =
## strength) that peels dark armour off dark basalt and off overlapping bodies.
func _key_rim() -> Color:
	match identity:
		"kaelen":
			return Color(1.0, 0.93, 0.78, 0.22 if _hub_lighting else 0.62 + 0.18 * _rim_boost)
		"nyxara":
			# Lilac-white: reads against Tartarus stone and her own magenta sigil.
			return Color(0.93, 0.86, 1.0, 0.95)
	var lift := 0.62 if anticipation else 0.48
	if _biome == "asphodel":
		return Color(1.0, 0.85, 0.64, lift)
	return Color(0.84, 0.89, 1.0, lift)


## Restrained ambient ground bounce around the contact shadow (alpha = strength):
## warm amber-ivory under Kaelen, a faint cool / ember ring under combatants.
func _floor_halo() -> Color:
	match identity:
		"kaelen":
			return Color(1.0, 0.80, 0.54, 0.09 if _hub_lighting else 0.17)
		"nyxara":
			return Color(0.80, 0.58, 1.0, 0.13)
	var energy := 1.6 if anticipation else 1.0
	if _biome == "asphodel":
		return Color(1.0, 0.48, 0.24, 0.09 * energy)
	return Color(0.52, 0.68, 1.0, 0.09 * energy)


## Counts nearby foes at 4 Hz (not per tick) and eases Kaelen's rim boost.
func _track_surround(delta: float) -> void:
	_surround_clock -= delta
	if _surround_clock <= 0.0 and is_inside_tree():
		_surround_clock = 0.25
		var near := 0
		var here := global_position
		for foe: Node in get_tree().get_nodes_in_group(&"enemies"):
			var body := foe as Node2D
			if body != null and body.global_position.distance_squared_to(here) < SURROUND_RADIUS * SURROUND_RADIUS:
				near += 1
		_surround_goal = 1.0 if near >= SURROUND_COUNT else 0.0
	var target := maxf(_surround_goal, 1.0 if _biome == "asphodel" else 0.0)
	var next := move_toward(_rim_boost, target, maxf(delta, 0.0) * 3.0)
	if not is_equal_approx(next, _rim_boost):
		_rim_boost = next
		_update_rim()


func _set_art(art: Texture2D, reg: String = "rest", norm: float = 1.0) -> void:
	if art == null or (art == sprite.texture and reg == _reg):
		return
	if identity == "nyxara" and _settle_clip != _clip_name:
		# A cross-clip cell swap eases in over ~0.11s instead of popping.
		_settle_clip = _clip_name
		_nyx_settle = 1.0
		match _clip_name:
			"windup":
				_nyx_settle_sign = 1.0
			"recoil":
				_nyx_settle_sign = 0.5
			"idle", "move":
				_nyx_settle_sign = -0.7
			_:
				_nyx_settle_sign = 0.0
	sprite.texture = art
	_reg = reg
	# All Master Kaelen canvases use the same registration and scale; strip cells
	# share the rest painting's registration, rescaled to their cell size.
	var k := float(art.get_width()) / maxf(_canvas_w, 1.0)
	var headroom := 10.0
	var pose_height := height
	var boots: Vector4 = FOOTPRINTS.get(identity, Vector4(104, 246, 147, 246))
	match reg:
		"rest":
			if identity == "nyxara":
				headroom = 21.0
		"windup":
			boots = Vector4(55, 245, 211, 231)
			if identity == "nyxara":
				headroom = 21.0
				pose_height *= 0.96
				boots = Vector4(162, 304, 325, 372)
		"dash", "recover":
			boots = Vector4(60, 245, 130, 225)
		"strike":
			boots = ATTACK_FEET.get(identity, boots)
			match identity:
				"aegis_hoplite":
					headroom = 70.0
					pose_height *= 0.82
				"shade_stalker":
					headroom = 55.0
					pose_height *= 0.83
	boots *= k
	headroom *= k
	_rest_scale = pose_height / (art.get_height() - headroom - 10.0)
	if art is AtlasTexture:
		# Painted-scale normalisation (strip cells drawn at different sizes).
		_rest_scale *= clampf(norm, KAELEN_MIN_STATURE, 1.6)
	if HEAD_X.has(identity):
		var columns: Vector2 = HEAD_X[identity]
		var on_strike := reg == "strike"
		var head_y := headroom
		if on_strike and identity in ["wraith_weaver", "stygian_brute"]:
			head_y = 68.0 * k # The orb or raised axe extends above the crown.
		_painted_head = Vector2((columns.y if on_strike else columns.x) * k, head_y) - Vector2(art.get_width() * 0.5, art.get_height() - 10.0)
	if art is AtlasTexture:
		# Strip cells are already tight frames: never crop them (static-master
		# gutters/headroom sliced hundreds of opaque texels off sheet poses).
		# Feet sit 10px above the cell bottom; the shader clamps every kernel
		# tap to this cell's U span so neighbouring frames never bleed in.
		var cell := art as AtlasTexture
		sprite.region_enabled = false
		sprite.offset.y = 10.0 - art.get_height() * 0.5
		var atlas_w := float(cell.atlas.get_width()) if cell.atlas != null else float(art.get_width())
		sprite.set_instance_shader_parameter(&"atlas_u_range", Vector2(cell.region.position.x / atlas_w, cell.region.end.x / atlas_w))
	else:
		# Keep six texels beyond the ink for the rim kernel, and skip shading the
		# wide transparent gutters around narrow figures in crowded encounters.
		sprite.region_enabled = true
		var gutter := _side_margin if art == rest_art else 4
		sprite.region_rect = Rect2(gutter, headroom - 6, art.get_width() - 2 * gutter, art.get_height() - headroom + 2)
		sprite.offset.y = 6.0 - sprite.region_rect.size.y * 0.5
		sprite.set_instance_shader_parameter(&"atlas_u_range", Vector2(0.0, 1.0))
	var foot_origin := Vector2(art.get_width() * 0.5, art.get_height() - 10.0)
	_rear_foot = Vector2(boots.x, boots.y) - foot_origin
	_lead_foot = Vector2(boots.z, boots.w) - foot_origin
	sprite.set_instance_shader_parameter(&"rim_px", clampf(3.0 / _rest_scale, 0.5, 6.0))
	sprite.set_instance_shader_parameter(&"outline_px", clampf(OUTLINE_SCREEN_PX / (_rest_scale * CAMERA_ZOOM), 1.0, 6.0))


## Canvas pixel on the current painting -> rig-local point (respects flip and pose).
func _canvas_to_local(canvas: Vector2, side: float) -> Vector2:
	var art := sprite.texture
	var k := float(art.get_width()) / maxf(_canvas_w, 1.0)
	var foot_origin := Vector2(art.get_width() * 0.5, art.get_height() - 10.0)
	return sprite.transform * ((canvas * k - foot_origin) * Vector2(side, 1.0))


# ------------------------------------------------------------------- posing

func pose(motion: Vector2, look: Vector2, reach: float, winding: bool, delta: float, stance: String = "") -> void:
	if absf(look.x) > 0.07:
		facing = look
	var speed := motion.length()
	_last_speed = speed
	pace = minf(speed / 360.0, 1.0)
	gait += delta * (3.3 + pace * 11.0)
	_time += delta
	var changed_pose := winding != anticipation
	strike = reach
	anticipation = winding
	if flash > 0.0 and identity == "kaelen":
		flash = maxf(0.0, flash - delta * 13.0)
		if sprite != null:
			sprite.set_instance_shader_parameter(&"flash_amount", flash)
	_hurt_time = maxf(0.0, _hurt_time - delta)
	if sprite != null and changed_pose:
		_update_rim()
	var side: float = -1.0 if facing.x < 0.0 else 1.0
	# Real ground travel since the last pose (drives Kaelen's stride cadence).
	_travel = 0.0
	if _gp_valid:
		var moved := global_position.distance_to(_last_gp)
		if moved < TELEPORT_JUMP:
			_travel = moved
	_resolve_clip(motion, winding, stance, reach)
	_advance_clip(delta, speed)
	if sprite == null:
		queue_redraw()
		return
	_watch_teleport(side)
	if identity == "kaelen":
		_track_surround(delta)
	var key := _sample_key()
	var art: Texture2D = key["tex"] as Texture2D
	var art_reg := String(key["reg"])
	if _bridge_tex != null and _clip_time < _bridge_span:
		# Nyxara: hips descend on the last hover cell before the crouch cell lands.
		art = _bridge_tex
		art_reg = _bridge_reg
	_set_art(art, art_reg, float(key["norm"]))
	var dashing := stance == "dash" or (identity == "nyxara" and stance == "strike" and motion.length_squared() > 90000.0)
	_dash_lift = move_toward(_dash_lift, 1.0 if dashing else 0.0, delta * 14.0)
	var t_sq: float = key["sq"]
	var t_rot: float = key["rot"]
	var t_off: Vector2 = key["off"]
	if _clip_name == "windup" and _frame >= 2:
		# Held coil trembles with stored energy.
		t_off.x += sin(_time * 57.0) * 0.9
	if identity == "kaelen" and _clip_name == "dash":
		# The articulated three-band dash layer owns the body; keep a trace of the cell keys.
		t_sq *= 0.25
		t_rot *= 0.25
		t_off *= 0.25
	elif _clip_name == "dash":
		t_sq -= 0.05 * clampf(speed / 1400.0, 0.0, 1.0)
	# Kaelen's combo body layer: elevation, reach, torso lean per subphase.
	var combo := _combo_layer() if identity == "kaelen" else Vector4.ZERO
	t_sq += combo.x
	t_rot += combo.y
	t_off.x += combo.z
	var rate := 34.0 if _clip_name in SNAPPY_CLIPS else 13.0
	var blend := 1.0 - exp(-rate * maxf(delta, 0.0))
	if not _pose_ready:
		blend = 1.0
		_pose_ready = true
	_sq = lerpf(_sq, t_sq, blend)
	_rot = lerpf(_rot, t_rot, blend)
	_off = _off.lerp(t_off, blend)
	_air_now = lerpf(_air_now, combo.w, blend)
	_skew = lerpf(_skew, _combo_skew_goal, blend)
	# Continuous layers: breathing, hover bob, impact squash and hit recoil.
	var rhythm: Vector3 = RHYTHM.get(identity, Vector3(0.5, 0.014, 0.0))
	var calm := 1.0 - 0.7 * pace
	var breath := sin(_time * TAU * rhythm.x + _phase0)
	# Foes breathe at full depth so idle crowds always read as alive.
	var breath_gain := 0.45 if identity == "kaelen" else 1.4
	var squash := _sq - breath * rhythm.y * breath_gain * calm
	var bob := 0.0
	if _hovers:
		bob = sin(gait * 0.9) * (1.0 + pace * 1.5)
	if impact_frames > 0 and identity == "kaelen":
		_impact_sq = 0.13 if impact_frames == 2 else minf(_impact_sq, -0.045)
		impact_frames -= 1
	else:
		_impact_sq = lerpf(_impact_sq, 0.0, 1.0 - exp(-26.0 * maxf(delta, 0.0)))
	squash += _impact_sq
	var wing := 0.0
	var rotation_now := side * _rot
	var extra_x := 0.0
	var body_skew := 0.0
	var reach_x := 0.0
	var layer_air := 0.0
	_float_y = 0.0
	if identity == "kaelen":
		# Continuous layers sampled after smoothing, so every 60 Hz step reads distinct.
		var run_layer := _stride_layer(delta)
		var dash_layer := _dash_layer(delta)
		squash += run_layer.x + dash_layer.x
		rotation_now += side * (run_layer.y + dash_layer.y)
		reach_x = dash_layer.z
		layer_air = run_layer.z + dash_layer.w
		body_skew = side * (_skew + run_layer.w + _dash_skew * _dash_w)
	elif identity == "nyxara":
		var nyx := _nyxara_layer(delta)
		squash += nyx.x
		rotation_now += side * nyx.y
		extra_x = nyx.z
		_float_y = nyx.w
		wing = _nyx_wing
		body_skew = side * _nyx_skew
	else:
		# Shoulder sway at rest, a weight-shifting rock in the pursuit stride.
		rotation_now += side * 0.024 * sin(_time * TAU * rhythm.x * 0.5 + _phase0 * 1.7) * calm
		if not _hovers:
			var stride := sin(gait)
			rotation_now += side * 0.035 * stride * pace
			squash += 0.028 * absf(stride) * pace
		if _clip_name == "windup":
			# Weapon heave: the coil pumps rhythmically, gaining weight as it holds,
			# with a fine tremble of stored energy (foot-registered, so it tips not slides).
			var coil := 1.0 - exp(-_clip_time * 5.0)
			var heave := sin(_clip_time * TAU * 2.6 + _phase0)
			squash += 0.04 * coil * heave
			rotation_now += side * (-0.045 * coil * (0.5 + 0.5 * heave) + 0.006 * coil * sin(_time * 57.0))
			body_skew = side * -0.05 * coil * (0.6 + 0.4 * heave)
	var recoil_sq := 0.0
	var shear := 0.0
	if hit_recoil > 0.0:
		var recoil := _recoil_layer(side)
		recoil_sq = recoil.x
		rotation_now += recoil.y
		shear = recoil.z
		hit_recoil = maxf(0.0, hit_recoil - delta)
	squash = clampf(squash, -0.32, 0.32)
	sprite.flip_h = side < 0
	var deform := Vector2((1.0 + squash) * (1.0 + wing), (1.0 - 0.25 * wing) / (1.0 + squash))
	deform *= Vector2(1.0 + recoil_sq, 1.0 / (1.0 + recoil_sq))
	if identity == "kaelen":
		# Squash reads through width and lean; head-to-foot never drops >3%.
		deform.y = maxf(deform.y, KAELEN_MIN_STATURE)
	elif identity == "nyxara" and _nyx_settle > 0.001:
		# Exponential vertical blend into the new stance cell (hips descend / rise).
		var settle := _nyx_settle * _nyx_settle_sign
		deform *= Vector2(1.0 - 0.03 * settle, 1.0 + 0.08 * settle)
		_nyx_settle *= exp(-NYX_SETTLE_RATE * maxf(delta, 0.0))
	sprite.scale = deform * _rest_scale
	sprite.skew = clampf(shear + body_skew, -0.5, 0.5)
	sprite.rotation = rotation_now
	sprite.position = Vector2(side * (_off.x + reach_x), _off.y + bob)
	_float_x = side * extra_x
	if identity == "kaelen" and _reg == "strike":
		# The lean is painted. Extend, then settle around the same planted toe.
		var planted := Vector2(side * (lerpf(21.0, 35.0, strike) + _off.x * 0.4), -4)
		sprite.position = planted - (_lead_foot * Vector2(side, 1) * sprite.scale).rotated(sprite.rotation)
	var air := 0.0
	if not _hovers and _clip_name in LOCO_CLIPS:
		air = clampf(-_off.y, 0.0, 8.0) * 0.6
	air += maxf(_air_now, 0.0) + maxf(layer_air, 0.0)
	var lift := 0.0
	if _hovers:
		lift = clampf(-(bob + minf(_off.y, 0.0)) / 24.0, 0.0, 1.0)
	elif identity == "nyxara":
		lift = clampf(-_float_y / 40.0, 0.0, 1.0)
	else:
		lift = air / 24.0
	_ground_shadow(side, squash, lift, delta, air)
	_update_head_socket(side)
	_step_secondary(side, motion, delta)


## Kaelen's per-subphase body layer (sq, rot, reach x, air); also sets the
## torso shear goal. Each swing owns a distinct silhouette so the combo reads
## without damage numbers: Hit 1 a low diagonal lunge, Hit 2 an elevated
## reverse overhead with shoulder torque, Hit 3 a deep coil into a full
## horizontal thrust that leaves the floor.
func _combo_layer() -> Vector4:
	_combo_skew_goal = 0.0
	if not (_clip_name in ATTACK_CLIPS) or _subphase.is_empty():
		return Vector4.ZERO
	var p := clampf(_sub_progress, 0.0, 1.0)
	var e := p * p * (3.0 - 2.0 * p)
	var out := 1.0 - (1.0 - p) * (1.0 - p)
	var land := sin(PI * minf(p * 2.5, 1.0)) * (1.0 - p)
	# Damped follow-through: reach and lean carry on, overshoot past guard, settle.
	var follow := exp(-3.2 * p) * cos(5.2 * p)
	match _clip_name:
		"hit2":
			match _subphase:
				"windup":
					# Rise onto the toes and cock the blade high behind the shoulder.
					_combo_skew_goal = -0.13 * e
					return Vector4(-0.08 * e, -0.17 * e, -4.0 * e, 4.0 * e)
				"strike":
					# Overhead reverse whip: shoulders torque through from back to front.
					_combo_skew_goal = lerpf(-0.13, 0.11, out)
					return Vector4(lerpf(-0.08, 0.06, out), lerpf(-0.17, 0.13, out), 10.0 * out, 4.0 * (1.0 - out) + 3.0 * sin(PI * p))
				"recover":
					_combo_skew_goal = 0.06 * follow
					return Vector4(0.04 * land, 0.07 * follow, 8.0 * follow, 0.0)
		"hit3":
			match _subphase:
				"windup":
					# Deep coiled crouch (width + lean back), tipping toward the target before release.
					var tell := smoothstep(0.62, 1.0, p)
					_combo_skew_goal = -0.15 * e * (1.0 - tell) + 0.06 * tell
					return Vector4(0.17 * e, -0.13 * e * (1.0 - tell) + 0.08 * tell, -9.0 * e + 4.0 * tell, 0.0)
				"strike":
					# Full extended horizontal thrust: long, low, airborne.
					_combo_skew_goal = 0.14 * (1.0 - 0.5 * out)
					return Vector4(0.21 * (1.0 - 0.3 * out), 0.09, 26.0 * out, 7.0 * sin(PI * p))
				"recover":
					_combo_skew_goal = 0.07 * follow
					return Vector4(0.09 * land, 0.08 * follow, 14.0 * follow, 0.0)
	# Hit 1 and the dash strike: a low diagonal lunge, chest driven over the lead knee.
	var heavy := 1.25 if _clip_name == "dash_strike" else 1.0
	match _subphase:
		"windup":
			_combo_skew_goal = -0.05 * e * heavy
			return Vector4(0.06 * e, -0.07 * e, -5.0 * e, 0.0) * heavy
		"strike":
			_combo_skew_goal = 0.09 * out * heavy
			return Vector4(0.10 * (1.0 - 0.4 * out), 0.15, 12.0 * out, 0.0) * heavy
		"recover":
			_combo_skew_goal = 0.05 * follow * heavy
			return Vector4(0.05 * land, 0.06 * follow, 10.0 * follow, 0.0) * heavy
	return Vector4.ZERO


## Kaelen's footfall layer (squash, lean, lift px, shear), phase-locked to the
## distance-driven run cells: a sharp plant spike on each contact, a lifted
## passing pose, rhythmic torso pitch and an alternating left/right weight.
func _stride_layer(delta: float) -> Vector4:
	var running := _clip_name == "run"
	_stride_w = move_toward(_stride_w, 1.0 if running else 0.0, maxf(delta, 0.0) * 9.0)
	if running:
		var steps := _clip_phase / maxf(_run_cells, 1.0) * 2.0
		var u := steps - floorf(steps)
		var alt := 1.0 if fmod(floorf(steps), 2.0) < 0.5 else -1.0
		var plant := pow(1.0 - u, 6.0)
		var flight := sin(PI * u)
		var drive := clampf(pace * 1.25, 0.35, 1.0)
		_stride_now = Vector4(
			(0.075 * plant * (1.0 + 0.2 * alt) - 0.035 * flight) * drive,
			(0.035 + 0.045 * sin(TAU * u + 0.7) + 0.012 * alt) * drive,
			5.0 * pow(flight, 1.4) * drive,
			(0.05 * plant - 0.025 * flight + 0.02 * alt * flight) * drive)
	return _stride_now * _stride_w


## Shadow Dash in three bands of real dash progress (sq, lean, reach x, lift px):
## crouched push-off -> elongated airborne lunge -> planted brake with forward
## weight transfer. Each band entry kicks the Verlet cape (taut, banner, whip).
func _dash_layer(delta: float) -> Vector4:
	var dashing := _clip_name == "dash"
	_dash_w = move_toward(_dash_w, 1.0 if dashing else 0.0, maxf(delta, 0.0) * (30.0 if dashing else 12.0))
	if not dashing:
		_dash_stage = -1
		_banner = move_toward(_banner, 0.0, maxf(delta, 0.0) * 8.0)
		return _dash_pose * _dash_w
	var p := _dash_progress()
	var stage := 0 if p < DASH_LAUNCH_END else (1 if p < DASH_BRAKE_START else 2)
	if stage != _dash_stage:
		_dash_stage = stage
		match stage:
			0:
				_whip_cloth(1.35)
			1:
				_whip_cloth(0.55)
			2:
				# Brake: the hem whips past the body and Verlet settles it over ~2 frames.
				_whip_cloth(-0.95)
	var a := smoothstep(0.14, 0.34, p)
	var b := smoothstep(0.66, 0.80, p)
	var c := smoothstep(0.80, 1.0, p)
	_dash_pose = DASH_LAUNCH.lerp(DASH_MID, a).lerp(DASH_BRAKE_IN.lerp(DASH_BRAKE_OUT, c), b)
	_dash_skew = lerpf(lerpf(DASH_SKEW.x, DASH_SKEW.y, a), lerpf(DASH_SKEW.z, DASH_SKEW.w, c), b)
	_banner = (0.45 + 0.55 * a) * (1.0 - b)
	return _dash_pose * _dash_w


## Real dash progress 0..1, read from the host's dash clock when it has one.
func _dash_progress() -> float:
	var host := get_parent()
	if host != null:
		var left: Variant = host.get(&"_dash_time")
		if left is float and float(left) > 0.0:
			return clampf(1.0 - float(left) / maxf(_dash_span, 0.001), 0.0, 1.0)
	return clampf(_clip_time / maxf(_dash_span, 0.001), 0.0, 1.0)


func _host_dash_span() -> float:
	var host := get_parent()
	if host != null:
		var cfg: Variant = host.get(&"config")
		if cfg is Resource:
			var span: Variant = (cfg as Resource).get(&"dash_duration")
			if span is float and float(span) > 0.0:
				return float(span)
	return DASH_SPAN_DEFAULT


## Dash cell position: launch cell, the airborne cells across the middle band,
## and the brake cell over the exit band.
func _dash_cell_pos(p: float, count: int) -> float:
	if count < 3:
		return minf(p * float(count), float(count) - 0.001)
	if p < DASH_LAUNCH_END:
		return p / DASH_LAUNCH_END * 0.999
	if p < DASH_BRAKE_START:
		return 1.0 + (p - DASH_LAUNCH_END) / (DASH_BRAKE_START - DASH_LAUNCH_END) * float(count - 2) * 0.999
	return float(count - 1) + minf((p - DASH_BRAKE_START) / (1.0 - DASH_BRAKE_START), 0.999)


## Nyxara's live articulation, eased so stance swaps never pop.
## Returns (squash, lean, forward x, float y); also sets the wing-beat breath.
func _nyxara_layer(delta: float) -> Vector4:
	var dt := maxf(delta, 0.0)
	var beat_hz := 1.05 + 0.55 * pace + (0.45 if _clip_name == "windup" else 0.0)
	_wing_phase = fmod(_wing_phase + dt * TAU * beat_hz, TAU * 64.0)
	var beat := sin(_wing_phase + _phase0)
	# Snappy downstroke, slower recovery stroke.
	var stroke := signf(beat) * pow(absf(beat), 0.65)
	var wing := 0.06 * stroke
	# The body rises just after each downstroke and drifts on a slow swell.
	var float_y := -9.0 - 5.0 * sin(_wing_phase + _phase0 - 0.9) - 2.0 * sin(_time * 0.83 + _phase0) - 3.0 * pace
	# Every beat squashes on the downstroke and tips the body into it, so even a
	# held hover cell breathes with weight frame to frame.
	var sq := -0.022 * stroke
	# Lean into the target she is facing, harder while she closes distance.
	var rot := 0.05 + 0.07 * pace + 0.03 * stroke
	var fwd := 4.0 * pace
	var t := _clip_time
	match _clip_name:
		"windup":
			# Wing-mantled crouch: the wings sweep wide and wrap as the hips sink, with
			# slow heavy beats that keep pumping (anticipation) while the coil deepens.
			var coil := 1.0 - exp(-t * 2.6)
			sq += 0.11 * coil + 0.025 * coil * stroke
			rot -= 0.21 * coil
			fwd -= 12.0 * coil
			float_y *= 1.0 - 0.45 * coil
			wing = wing * (1.0 - 0.25 * coil) + 0.05 * coil
			if coil > 0.7:
				fwd += sin(_time * 61.0) * 1.1 * coil
		"strike":
			# Rising whip flourish: a hard downstroke heaves her up and through, the
			# lunge springs past the mark, then the wings recover and she settles.
			var spring := 1.0 - exp(-t * 9.0) * cos(t * 16.0)
			var launch := exp(-t * 7.0)
			var rise := sin(PI * minf(t / 0.45, 1.0))
			sq -= 0.12 * launch
			rot += 0.20 * spring
			fwd += 22.0 * spring
			float_y -= 12.0 * rise
			wing += 0.09 * launch - 0.03 * rise
		"recoil":
			# Sharp knockback arc: thrown back and up, tipping away from the blow.
			var k := clampf(t / 0.38, 0.0, 1.0)
			fwd -= 18.0 * (1.0 - exp(-t * 7.0)) * (1.0 - 0.6 * k)
			float_y -= 16.0 * sin(PI * k)
			rot -= 0.24 * exp(-t * 6.0)
			sq += 0.07 * exp(-t * 9.0)
	# Hips/lean glide between stances (weighted in-betweens); the wing tips and
	# the upper body trail the hips (lag), read as a trailing shear.
	var glide := 1.0 - exp(-NYX_GLIDE_RATE * dt)
	var wing_follow := 1.0 - exp(-12.0 * dt)
	var trail := 1.0 - exp(-7.0 * dt)
	if not _pose_ready or _nyx_layer == Vector4.ZERO:
		glide = 1.0
		wing_follow = 1.0
		trail = 1.0
	_nyx_layer = _nyx_layer.lerp(Vector4(sq, rot, fwd, float_y), glide)
	_nyx_wing = lerpf(_nyx_wing, wing, wing_follow)
	_nyx_lean_lag = lerpf(_nyx_lean_lag, _nyx_layer.y, trail)
	_nyx_skew = clampf((_nyx_layer.y - _nyx_lean_lag) * 0.9 + 0.025 * stroke, -0.16, 0.16)
	return _nyx_layer


func _watch_teleport(side: float) -> void:
	var here := global_position
	if _gp_valid and here.distance_squared_to(_last_gp) > TELEPORT_JUMP * TELEPORT_JUMP:
		# Room change / respawn: never drag the cape or embers across the map.
		_reset_cloth(side)
		_ember_n = 0
		_dust_n = 0
		queue_redraw()
	_last_gp = here
	_gp_valid = true


func _resolve_clip(motion: Vector2, winding: bool, stance: String, reach: float = 0.0) -> void:
	var moving := motion.length() > 14.0
	var loco := ("run" if identity == "kaelen" else "move") if moving else "idle"
	var clip := loco
	var sub := ""
	match stance:
		"", "idle":
			clip = loco
		"run", "move":
			clip = "run" if identity == "kaelen" else "move"
		"windup", "strike", "recover":
			if identity == "kaelen":
				clip = _host_attack_clip()
				sub = stance
			elif stance == "recover":
				clip = loco
			elif winding or stance == "windup":
				clip = "windup"
			else:
				clip = "strike"
		_:
			clip = stance
			if identity == "kaelen" and stance in ATTACK_CLIPS:
				sub = _derive_attack_phase(stance, winding, reach)
	if identity == "kaelen" and _hurt_time > 0.0 and clip in ["idle", "run"]:
		clip = "hitstun"
	elif identity != "kaelen" and hit_recoil > 0.0 and clip in ["idle", "move"]:
		clip = "recoil"
	if not _clips.has(clip):
		clip = loco if _clips.has(loco) else "idle"
		sub = ""
	_want_clip = clip
	_want_sub = sub


## The multi-frame controller names the swing (hit1..dash_strike) and reports
## winding + reach; derive the anticipation/active/recovery subphase from them so
## the clip's segments stay locked to the real melee timers. Recovery progress
## follows the controller's reach decay, so hit3 never finishes early.
func _derive_attack_phase(clip: String, winding: bool, reach: float) -> String:
	if clip != _clip_name or winding:
		_reach_peak = 0.0 if winding else reach
		_recover_progress = -1.0
		return "windup" if winding else "strike"
	_reach_peak = maxf(_reach_peak, reach)
	if _subphase == "recover" or (_reach_peak > 0.3 and reach < _reach_peak - 0.01):
		var decay := clampf((_reach_peak - reach) / maxf(_reach_peak * 0.8, 0.001), 0.0, 1.0)
		_recover_progress = maxf(_recover_progress, decay)
		return "recover"
	return "strike"


## Kaelen's controller reports melee phases (windup/strike/recover); its state
## names which swing of the combo is playing.
func _host_attack_clip() -> String:
	var node: Node = get_parent()
	for _i: int in 3:
		if node == null:
			break
		var state: Variant = node.get("state")
		if state is String and String(state) in ATTACK_CLIPS and _clips.has(String(state)):
			return String(state)
		node = node.get_parent()
	return "hit1"


func _advance_clip(delta: float, speed: float) -> void:
	if not _clips.has(_want_clip):
		return
	var prior_sub := _subphase
	if _want_clip != _clip_name:
		_bridge_tex = null
		if identity == "nyxara" and sprite != null and _want_clip == "windup" and (_clip_name == "idle" or _clip_name == "move"):
			_bridge_tex = sprite.texture
			_bridge_reg = _reg
			_bridge_span = NYX_BRIDGE_TIME
		if identity == "kaelen" and _want_clip == "dash":
			_dash_span = _host_dash_span()
			_dash_stage = -1
		_clip_name = _want_clip
		_subphase = _want_sub
		_clip_phase = 0.0
		_seg_phase = 0.0
		_clip_time = 0.0
		_frame = -1
	elif _want_sub != _subphase:
		_subphase = _want_sub
		_seg_phase = 0.0
	if _subphase != prior_sub:
		_follow_whipped = false
	_clip_time += maxf(delta, 0.0)
	if _subphase != prior_sub and identity == "kaelen" and _clip_name in ATTACK_CLIPS:
		# Cape whip: fling the hem back on the active smear, let it drift forward on the coil.
		var heavy := 1.6 if _clip_name == "hit3" else 1.0
		match _subphase:
			"strike":
				_whip_cloth(heavy)
			"windup":
				_whip_cloth(-0.35 * heavy)
			"recover":
				_whip_cloth(0.3 * heavy)
	var clip: Dictionary = _clips[_clip_name] as Dictionary
	var frames: Array = clip["frames"] as Array
	var count := frames.size()
	if count == 0:
		return
	var fps: float = clip["fps"]
	var step := maxf(delta, 0.0) * fps
	if identity == "kaelen" and _clip_name == "run":
		# One cell per RUN_CELL_PX of real ground travel: planted boots never skate and
		# each 60 Hz step advances the stride (a floor keeps wall-pressed legs moving).
		step = maxf(_travel / RUN_CELL_PX, maxf(delta, 0.0) * RUN_MIN_CADENCE)
	elif _clip_name in STRIDE_CLIPS:
		# Stride tracks ground speed so planted feet never skate.
		step *= clampf(0.55 + speed / 420.0, 0.7, 1.6)
	if identity == "kaelen" and _clip_name == "dash":
		_clip_phase = _dash_cell_pos(_dash_progress(), count)
	else:
		_clip_phase += step
	_seg_phase += step
	var segs: Vector2i = clip["segs"]
	var pos := 0.0
	var last := count - 1
	_sub_progress = 0.0
	if segs.x >= 0 and _subphase in PHASES:
		var s0 := 0
		var s1 := segs.x
		if _subphase == "strike":
			s0 = segs.x
			s1 = segs.x + segs.y
		elif _subphase == "recover":
			s0 = segs.x + segs.y
			s1 = count
		s0 = clampi(s0, 0, last)
		s1 = clampi(maxi(s1, s0 + 1), 1, count)
		var span := float(s1 - s0)
		if _subphase == "recover" and s0 > 0:
			# Follow-through: hold the last active cell (lunge extended) for the first
			# part of recovery, blending its body layer toward guard, then ease out.
			# Locked to the controller's recovery timer when it reports one.
			var q := _recover_progress if _recover_progress >= 0.0 else minf(_seg_phase / (span + 1.0), 1.0)
			_sub_progress = q
			if q < FOLLOW_THROUGH_HOLD:
				pos = float(s0 - 1) + q / FOLLOW_THROUGH_HOLD * 0.999
			else:
				pos = float(s0) + minf((q - FOLLOW_THROUGH_HOLD) / (1.0 - FOLLOW_THROUGH_HOLD) * span, span - 0.001)
		elif _subphase == "recover" and _recover_progress >= 0.0:
			# Locked to the controller's recovery timer, not wall-clock fps.
			_sub_progress = _recover_progress
			pos = float(s0) + minf(_recover_progress * span, span - 0.001)
		else:
			_sub_progress = minf(_seg_phase / span, 1.0)
			pos = float(s0) + minf(_seg_phase, span - 0.001)
		last = s1 - 1
	elif bool(clip["loop"]):
		pos = fmod(_clip_phase, float(count))
	else:
		pos = minf(_clip_phase, float(count) - 0.001)
		_sub_progress = pos / float(count)
	var index := clampi(int(pos), 0, count - 1)
	var partner := index + 1
	if bool(clip["loop"]) and segs.x < 0:
		partner = partner % count
	else:
		partner = mini(partner, last)
	_frame_mix = pos - float(index)
	var entered := index != _frame
	_frame = index
	var a: Dictionary = frames[index] as Dictionary
	var b: Dictionary = frames[clampi(partner, 0, count - 1)] as Dictionary
	var e := _frame_mix * _frame_mix * (3.0 - 2.0 * _frame_mix)
	# Mutate the pre-built sample in place: no Dictionary is allocated per tick.
	_key_now["tex"] = a["tex"]
	_key_now["reg"] = a["reg"]
	_key_now["socket"] = a["socket"]
	_key_now["sq"] = lerpf(float(a["sq"]), float(b["sq"]), e)
	_key_now["rot"] = lerpf(float(a["rot"]), float(b["rot"]), e)
	_key_now["off"] = (a["off"] as Vector2).lerp(b["off"] as Vector2, e)
	_key_now["glint"] = a["glint"]
	_key_now["contact"] = a["contact"]
	_key_now["norm"] = a["norm"]
	if entered and sprite != null and _subphase == "recover" and not _follow_whipped and index >= segs.x + segs.y and identity == "kaelen":
		# Follow-through ends: the cape overshoots forward past the body, then settles.
		_follow_whipped = true
		_whip_cloth(-0.5 * (1.6 if _clip_name == "hit3" else 1.0))
	if entered and sprite != null:
		if bool(a["glint"]):
			_glint = 1.0
		if bool(a["contact"]) and speed > 60.0 and (identity == "kaelen" or identity == "stygian_brute"):
			_emit_foot_dust(index * 2 < count)
			if identity == "kaelen":
				# Each footfall kicks the trailing cape hem.
				_whip_cloth(0.28)


func _sample_key() -> Dictionary:
	if _key_now.is_empty():
		_key_now = _key(rest_art, "rest", 0.0, 0.0, Vector2.ZERO)
	return _key_now


func _ground_shadow(side: float, squash: float, lift: float, delta: float, air: float = 0.0) -> void:
	var facing_scale := Vector2(side, 1)
	var rear := sprite.transform * (_rear_foot * facing_scale)
	var lead := sprite.transform * (_lead_foot * facing_scale)
	# Project raised feet onto the floor rather than tilting a shadow up a lifted shin.
	var sole_y := maxf(rear.y, lead.y)
	var toe_planted := identity == "kaelen" and _reg == "strike"
	if not _hovers and not toe_planted and _reg != "dash":
		# Plant the soles, then let the stride's flight phase lift the body clear.
		sprite.position.y -= sole_y + air
	# In a one-legged stance concentrate the contact near the weight-bearing boot.
	var support := smoothstep(13.0, 40.0, absf(rear.y - lead.y)) * 0.52
	var rear_supports := rear.y > lead.y
	if rear_supports:
		lead.x = lerpf(lead.x, rear.x, support)
	else:
		rear.x = lerpf(rear.x, lead.x, support)
	# Enemy paintings can lean far off-center. Register their supporting feet
	# to the attack origin so the luminous first beat always starts under them.
	if identity != "kaelen":
		var contact_x := (rear.x + lead.x) * 0.5
		sprite.position.x -= contact_x
		rear.x -= contact_x
		lead.x -= contact_x
	# Nyxara's flight (hover, lunge, knockback arc) rides on top of her planted,
	# registered ground projection, so the shadow stays on the floor beneath.
	sprite.position += Vector2(_float_x, _float_y)
	rear.y = clampf(rear.y - sole_y, -10.0, 0.0)
	lead.y = clampf(lead.y - sole_y, -10.0, 0.0)
	var center := (rear + lead) * 0.5 + Vector2.DOWN * 2.0
	var axis := lead - rear
	# The footprint is symmetric: keep its axis pointing right so turning never spins it.
	if axis.x < 0.0:
		axis = -axis
	var support_point := rear if rear_supports else lead
	var weight := 0.0
	if axis.length() > 0.5:
		weight = signf((support_point - center).dot(axis.normalized())) * support * 1.9
	var width := maxf(axis.length() + 18.0 * stature, 44.0 * stature) * 1.25 * (1.0 + 0.35 * squash)
	var footprint := StyxContactShadow.FOOTPRINT_SCALE * width * (1.0 - 0.15 * _dash_lift) * (1.0 - 0.22 * lift) / 64.0
	_shadow.track(center, axis.angle(), footprint, (1.0 - 0.24 * _dash_lift) * (1.0 - 0.3 * lift), maxf(lift, _dash_lift * 0.6), weight, delta)


func _update_head_socket(side: float) -> void:
	if head_socket != null and sprite != null and identity != "nyxara":
		head_socket.position = sprite.transform * (_painted_head * Vector2(side, 1.0))


# -------------------------------------------------------- secondary motion

func _build_secondary_back() -> void:
	if identity != "kaelen" and identity != "nyxara":
		return
	var hero := identity == "kaelen"
	_cloth_seg = 8.5 if hero else 15.0
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(0.55, 0.72))
	taper.add_point(Vector2(1.0, 0.2))
	var widths := PackedFloat32Array([12.0, 8.6, 2.4]) if hero else PackedFloat32Array([15.0, 11.0, 2.6])
	var tints := PackedColorArray([INK, Color("#9c1c2b"), Color("#e8505c", 0.85)]) if hero else PackedColorArray([Color("#0b0612"), Color("#24122f"), Color("#fc5dbe", 0.78)])
	for i: int in 3:
		var line := Line2D.new()
		line.name = "Cloth%d" % i
		line.width = widths[i]
		line.width_curve = taper
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.antialiased = true
		if i == 1:
			var shade := Gradient.new()
			shade.colors = PackedColorArray([tints[1], tints[1].darkened(0.42)])
			line.gradient = shade
		else:
			line.default_color = tints[i]
		# Pre-size the point buffers once; _sync_cloth_lines() only moves points.
		for _j: int in (CLOTH_NODES - 1 if i == 2 else CLOTH_NODES):
			line.add_point(Vector2.ZERO)
		add_child(line)
		_cloth_lines.append(line)
	# The Shadow Dash afterimage/ribbon is owned by VfxManager (single unified trail).


func _cloth_root(side: float) -> Vector2:
	if identity == "kaelen":
		var socket := String(_sample_key().get("socket", _reg))
		return _canvas_to_local(SCARF_ROOT.get(socket, SCARF_ROOT["rest"]) as Vector2, side)
	return _canvas_to_local(NYX_RIBBON_ROOT, side)


func _reset_cloth(side: float) -> void:
	if _cloth_lines.is_empty() or sprite == null:
		return
	var root := to_global(_cloth_root(side))
	_cloth_pts.resize(CLOTH_NODES)
	_cloth_prev.resize(CLOTH_NODES)
	for i: int in CLOTH_NODES:
		var p := root + Vector2(-side * 2.0 * i, _cloth_seg * i)
		_cloth_pts[i] = p
		_cloth_prev[i] = p
	_cloth_anchor = root
	_sync_cloth_lines()


func _step_secondary(side: float, motion: Vector2, delta: float) -> void:
	if not _cloth_lines.is_empty():
		_step_cloth(side, motion, delta)
	_step_particles(motion, delta)
	if _glint > 0.0:
		_glint = maxf(0.0, _glint - delta * 7.5)
		var tip: Vector2 = SWORD_TIP.get(String(_sample_key().get("socket", _reg)), SWORD_TIP["strike"])
		_glint_local = _canvas_to_local(tip, side)
		_front.queue_redraw()
		_glint_drawn = true
	elif _glint_drawn:
		_glint_drawn = false
		_front.queue_redraw()


func _step_cloth(side: float, motion: Vector2, delta: float) -> void:
	var anchor := to_global(_cloth_root(side))
	if _cloth_pts.size() != CLOTH_NODES or anchor.distance_to(_cloth_pts[0]) > 160.0:
		_reset_cloth(side)
		return
	_cloth_anchor = anchor
	if delta > 0.0:
		var dt := minf(delta, 1.0 / 30.0)
		var gust := 0.6 + 0.4 * sin(_time * 1.7)
		# Mid-dash the cape streams flat behind as a full banner.
		var breeze := Vector2(-side * ((45.0 + 150.0 * pace) * gust + 900.0 * _banner), -40.0 * pace)
		var gravity := Vector2(0.0, (520.0 if identity == "kaelen" else 380.0) * (1.0 - 0.8 * _banner))
		# Running, the hem wave is locked to the footfalls and swells with pace.
		var wave := _time * 9.0
		var wave_amp := 22.0 + 90.0 * pace
		if identity == "kaelen" and _clip_name == "run":
			wave = _clip_phase / maxf(_run_cells, 1.0) * TAU * 2.0
			wave_amp *= 1.0 + 0.8 * _stride_w
		for i: int in range(1, CLOTH_NODES):
			var p := _cloth_pts[i]
			var velocity := (p - _cloth_prev[i]) * 0.93
			_cloth_prev[i] = p
			var flutter := Vector2(0.0, sin(wave - i * 0.9) * wave_amp * float(i) / CLOTH_NODES)
			_cloth_pts[i] = p + velocity + (gravity + breeze + flutter - motion * 0.25) * dt * dt
	_cloth_pts[0] = anchor
	_cloth_prev[0] = anchor
	for _pass: int in 4:
		for i: int in range(1, CLOTH_NODES):
			var a := _cloth_pts[i - 1]
			var b := _cloth_pts[i]
			var span := b - a
			var length := span.length()
			if length < 0.0001:
				continue
			var fix := span * ((length - _cloth_seg) / length)
			if i == 1:
				_cloth_pts[i] = b - fix
			else:
				_cloth_pts[i - 1] = a + fix * 0.5
				_cloth_pts[i] = b - fix * 0.5
		_cloth_pts[0] = anchor
	# Keep the hem above the floor plane under the actor.
	var floor_y := global_position.y + 2.0
	for i: int in range(1, CLOTH_NODES):
		var hem := _cloth_pts[i]
		if hem.y > floor_y:
			hem.y = floor_y
			_cloth_pts[i] = hem
	_sync_cloth_lines()


func _sync_cloth_lines() -> void:
	# In-place point moves on pre-sized Line2D buffers: zero per-frame allocation.
	var lines := _cloth_lines.size()
	for j: int in _cloth_pts.size():
		var p := to_local(_cloth_pts[j])
		for i: int in lines:
			var line := _cloth_lines[i]
			if i == 2:
				# Highlight fold rides the upper edge of the ribbon.
				if j < line.get_point_count():
					line.set_point_position(j, p + Vector2(0.0, -1.6))
			elif j < line.get_point_count():
				line.set_point_position(j, p)


func _whip_cloth(power: float) -> void:
	if _cloth_pts.size() != CLOTH_NODES:
		return
	var side: float = -1.0 if facing.x < 0.0 else 1.0
	for i: int in range(1, CLOTH_NODES):
		var w := float(i) / float(CLOTH_NODES - 1)
		# Verlet velocity is (pos - prev): offset prev to inject a back-and-up fling.
		_cloth_prev[i] = _cloth_pts[i] + Vector2(side * 7.0, 3.5) * power * w


func _emit_foot_dust(lead_foot: bool = true) -> void:
	if sprite == null:
		return
	var side: float = -1.0 if facing.x < 0.0 else 1.0
	var foot := to_global(Vector2(side * (9.0 if lead_foot else -9.0) * stature, -1.0))
	for _i: int in 3:
		if _dust_n >= DUST_CAP:
			break
		var k := _dust_n
		_dust_p[k] = foot + Vector2(_rng.randf_range(-5.0, 5.0), 0.0)
		_dust_v[k] = Vector2(-side * _rng.randf_range(18.0, 52.0), _rng.randf_range(-26.0, -8.0))
		_dust_t[k] = 0.0
		_dust_max[k] = _rng.randf_range(0.28, 0.42)
		_dust_r[k] = _rng.randf_range(3.0, 5.5) * stature
		_dust_n += 1


func _step_particles(motion: Vector2, delta: float) -> void:
	var had := _ember_n > 0 or _dust_n > 0
	if identity == "kaelen" and delta > 0.0 and not _cloth_pts.is_empty():
		var fast := _clip_name == "dash" or _clip_name == "dash_strike" or _last_speed > 380.0
		if fast:
			_ember_clock -= delta * (34.0 if _clip_name == "dash" or _clip_name == "dash_strike" else 9.0)
			while _ember_clock <= 0.0:
				_ember_clock += 1.0
				if _ember_n >= EMBER_CAP:
					continue
				var k := _ember_n
				_ember_p[k] = _cloth_pts[CLOTH_NODES - 1]
				_ember_v[k] = -motion * 0.12 + Vector2(_rng.randf_range(-20.0, 20.0), _rng.randf_range(-60.0, -24.0))
				_ember_t[k] = 0.0
				_ember_max[k] = _rng.randf_range(0.3, 0.6)
				_ember_n += 1
	var i := _ember_n - 1
	while i >= 0:
		var life := _ember_t[i] + delta
		if life >= _ember_max[i]:
			# Swap-remove: the tail slot was already advanced this tick.
			_ember_n -= 1
			_ember_p[i] = _ember_p[_ember_n]
			_ember_v[i] = _ember_v[_ember_n]
			_ember_t[i] = _ember_t[_ember_n]
			_ember_max[i] = _ember_max[_ember_n]
		else:
			_ember_t[i] = life
			var v := _ember_v[i] * (1.0 - 1.8 * delta) + Vector2(0.0, -30.0) * delta
			_ember_v[i] = v
			_ember_p[i] = _ember_p[i] + v * delta
		i -= 1
	i = _dust_n - 1
	while i >= 0:
		var life := _dust_t[i] + delta
		if life >= _dust_max[i]:
			_dust_n -= 1
			_dust_p[i] = _dust_p[_dust_n]
			_dust_v[i] = _dust_v[_dust_n]
			_dust_t[i] = _dust_t[_dust_n]
			_dust_max[i] = _dust_max[_dust_n]
			_dust_r[i] = _dust_r[_dust_n]
		else:
			_dust_t[i] = life
			var v := _dust_v[i] * (1.0 - 4.0 * delta)
			_dust_v[i] = v
			_dust_p[i] = _dust_p[i] + v * delta
		i -= 1
	if had or _ember_n > 0 or _dust_n > 0:
		queue_redraw()


func _draw_front() -> void:
	if _glint <= 0.0 or _front == null:
		return
	var a := _glint * _glint
	var size := 3.0 + 9.0 * _glint
	var c := Color(1.0, 0.97, 0.86, a)
	_glint_poly_a[0] = _glint_local + Vector2(-size, 0)
	_glint_poly_a[1] = _glint_local + Vector2(0, -1.4)
	_glint_poly_a[2] = _glint_local + Vector2(size, 0)
	_glint_poly_a[3] = _glint_local + Vector2(0, 1.4)
	_front.draw_colored_polygon(_glint_poly_a, c)
	_glint_poly_b[0] = _glint_local + Vector2(0, -size * 0.7)
	_glint_poly_b[1] = _glint_local + Vector2(1.2, 0)
	_glint_poly_b[2] = _glint_local + Vector2(0, size * 0.7)
	_glint_poly_b[3] = _glint_local + Vector2(-1.2, 0)
	_front.draw_colored_polygon(_glint_poly_b, c)
	_front.draw_circle(_glint_local, 1.8 + 1.6 * _glint, Color(1.0, 0.86, 0.55, a * 0.85))


func _draw_particles() -> void:
	for i: int in _dust_n:
		var t := _dust_t[i] / _dust_max[i]
		var radius := _dust_r[i] * (1.0 + 1.6 * t)
		draw_circle(to_local(_dust_p[i]), radius, Color(0.72, 0.64, 0.56, 0.30 * (1.0 - t) * (1.0 - t)))
	for i: int in _ember_n:
		var t := _ember_t[i] / _ember_max[i]
		var tint := Color(1.0, 0.78, 0.36).lerp(Color(0.86, 0.16, 0.12), t)
		tint.a = 1.0 - t
		draw_circle(to_local(_ember_p[i]), 1.1 + 1.3 * (1.0 - t), tint)


# ------------------------------------------------------------ hit feedback

## `tier` shapes the enemy recoil silhouette: 1 = light snappy flinch, 2 =
## reverse-sweep counter-twist with lateral shear, 3+ = heavy knockback arch
## (finisher / crit / wall-slam). A default-tier call is escalated from the
## hero's live combo swing, so legacy hit_flash(dir) callers stay tiered.
func hit_flash(direction: Vector2 = Vector2.ZERO, tier: int = 1) -> void:
	if identity != "kaelen":
		_recoil_tier = clampi(maxi(tier, _attacker_combo_tier()), 1, 3)
		_recoil_span = RECOIL_TIERS[_recoil_tier - 1].z
		hit_recoil = _recoil_span
		_impact_direction = -facing if direction.is_zero_approx() else direction.normalized()
		if _flash_tween != null:
			_flash_tween.kill()
		_set_flash(ENEMY_FLASH_PEAK)
		# Room hit-stop disables physics processing. Keep the 75ms flash clock
		# running across those held poses, while respecting an actual menu pause.
		_flash_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
		_flash_tween.tween_method(_set_flash, ENEMY_FLASH_PEAK, 0.0, ENEMY_FLASH_TIME)
	else:
		_hurt_time = 0.24
		_set_flash(0.65)


func _attacker_combo_tier() -> int:
	if not is_inside_tree():
		return 1
	var hero: Node = get_tree().get_first_node_in_group(&"player")
	if hero == null:
		return 1
	var state: Variant = hero.get("state")
	if state is String:
		match String(state):
			"hit2", "dash_strike":
				return 2
			"hit3":
				return 3
	return 1


## Enemy recoil silhouette for the active tier: (squash, lean radians, shear).
func _recoil_layer(side: float) -> Vector3:
	var t := 1.0 - clampf(hit_recoil / maxf(_recoil_span, 0.001), 0.0, 1.0)
	var spec: Vector3 = RECOIL_TIERS[clampi(_recoil_tier, 1, 3) - 1]
	var lean := deg_to_rad(spec.x)
	# Tip away from the blow; a vertical hit still tips away from the facing.
	var tip := _impact_direction.x if absf(_impact_direction.x) > 0.25 else -side * 0.6
	var axis := 0.15 * absf(_impact_direction.x) - 0.12 * absf(_impact_direction.y)
	var fade := 1.0 - t
	match _recoil_tier:
		1:
			# Sharp snappy stagger: peaks on contact, quad ease-out, crisp squash and
			# a torso shear away from the blow so Hit 1 visibly rocks the foe.
			var snap := fade * fade
			return Vector3((axis + 0.05) * spec.y * snap, tip * lean * snap, tip * 0.10 * snap)
		2:
			# Reverse sweep: counter-axis twist with a lateral shear.
			var twist := minf(t * 5.0, 1.0) * fade * fade * 1.6
			return Vector3(axis * 0.6 * spec.y * twist, tip * lean * twist, tip * 0.16 * twist)
	# Heavy: thrown into a deep stretched arch, squashes on the stagger, then
	# overshoots forward a touch before the long settle.
	var arch := (1.0 - exp(-t * 18.0)) * (1.0 - smoothstep(0.3, 1.0, t))
	var land := sin(PI * smoothstep(0.3, 0.9, t))
	var thrown := 1.0 - smoothstep(0.15, 0.45, t)
	var sq := axis * arch - 0.10 * spec.y * arch * thrown + 0.12 * spec.y * land
	var rot := tip * lean * (arch - 0.18 * sin(PI * smoothstep(0.55, 1.0, t)))
	return Vector3(clampf(sq, -0.3, 0.3), rot, tip * 0.05 * arch)


func _set_flash(amount: float) -> void:
	flash = amount
	if identity != "kaelen":
		var boost := flash > FLASH_Z_THRESHOLD
		if boost != _z_boosted:
			_z_boosted = boost
			z_as_relative = not boost
			z_index = HIT_FLASH_Z if boost else 0
	if sprite != null:
		sprite.set_instance_shader_parameter(&"flash_amount", flash)
	else:
		queue_redraw()


## Burn the figure away from the inside out (enemy banishment).
func banish(duration: float = 0.32) -> void:
	if sprite == null:
		return
	_set_dissolve(0.001)
	var burn := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	burn.tween_method(_set_dissolve, 0.001, 1.0, maxf(duration, 0.016)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _set_dissolve(amount: float) -> void:
	_dissolve = amount
	if sprite != null:
		sprite.set_instance_shader_parameter(&"dissolve_amount", amount)


# ------------------------------------------------------- compatibility API

func get_sprite_rect() -> Rect2:
	return sprite.get_rect() if sprite != null else Rect2()


func get_current_texture() -> Texture2D:
	return sprite.texture if sprite != null else null


func get_current_region() -> Rect2:
	if sprite == null:
		return Rect2()
	if sprite.region_enabled:
		return sprite.region_rect
	var art := sprite.texture
	return Rect2(Vector2.ZERO, art.get_size()) if art != null else Rect2()


func get_facing_flip() -> bool:
	return sprite.flip_h if sprite != null else facing.x < 0.0


func _effective_z() -> int:
	var total := 0
	var node: Node = self
	while node is CanvasItem:
		var item := node as CanvasItem
		total += item.z_index
		if not item.z_as_relative:
			break
		node = item.get_parent()
	return total


func get_animation_telemetry() -> Dictionary:
	var clip: Dictionary = _clips.get(_clip_name, {}) as Dictionary
	var frames: Array = clip.get("frames", []) as Array
	var tip_offset := Vector2.ZERO
	if _cloth_pts.size() == CLOTH_NODES:
		tip_offset = _cloth_pts[CLOTH_NODES - 1] - _cloth_pts[0]
	return {
		"clip_name": _clip_name,
		"frame_index": maxi(_frame, 0),
		"clip_frame_count": frames.size(),
		"total_clips": _clips.size(),
		"subphase": _subphase,
		"subphase_progress": _sub_progress,
		"uses_atlas_cell": sprite != null and sprite.texture is AtlasTexture,
		"region_cropped": sprite != null and sprite.region_enabled,
		"uses_sheet": bool(clip.get("sheet", false)),
		"has_secondary_cloth": _cloth_pts.size() == CLOTH_NODES,
		"cloth_tip_offset": tip_offset,
		"shadow_grounded": _shadow != null and _shadow.grounded,
		"effective_z_index": _effective_z(),
		"is_flashing": flash > FLASH_Z_THRESHOLD,
		"dissolve_amount": _dissolve,
	}


func _plate(points: PackedVector2Array, tint: Color, width: float = 2.2) -> void:
	draw_colored_polygon(points, tint.lerp(Color.WHITE, flash))
	var loop: PackedVector2Array = points.duplicate()
	loop.append(points[0])
	draw_polyline(loop, INK, width, true)


func _shape(coords: Array, tint: Color, width: float = 2.2) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in range(0, coords.size(), 2):
		points.append(Vector2(float(coords[i]), float(coords[i + 1])))
	_plate(points, tint, width)


func _draw() -> void:
	if sprite != null:
		_draw_particles()
		return
	var sign_x: float = -1.0 if facing.x < 0.0 else 1.0
	var bounce: float = sin(gait) * (1.0 + pace * 2.5)
	var lean: float = sign_x * (0.10 if anticipation else -0.04 * pace - strike * 0.11)
	draw_set_transform(Vector2(0, bounce), lean, Vector2(sign_x * (1.0 + strike * 0.06), 0.86 if anticipation else 1.0 - strike * 0.04) * stature)
	match identity:
		"cinder_skull":
			_skull()
		"stygian_brute":
			_brute()
		"wraith_weaver", "shade_stalker":
			_wraith(identity == "shade_stalker")
		_:
			_warrior()


func _skull() -> void:
	_shape([-17, -29, -34, -47, -26, -46, -30, -66, -16, -55, -10, -78, 0, -59, 18, -72, 14, -53, 27, -55, 19, -34], Color("#eb4932"))
	_shape([-22, -42, -16, -56, -4, -62, 12, -59, 24, -50, 20, -38, 24, -33, 17, -29, 14, -21, 4, -22, -2, -18, -9, -28, -18, -30], Color("#f9bb70"))
	_shape([-17, -48, -8, -46, -3, -39, -9, -34, -16, -38], INK)
	_shape([5, -42, 19, -48, 19, -40, 11, -35, 7, -36], INK)
	draw_circle(Vector2(13, -41), 3, Color("#ff553d"))
	_shape([-2, -30, 2, -37, 6, -29], INK, 1)
	for i: int in 3:
		draw_line(Vector2(i*5-4, -28), Vector2(i*5-3, -22), INK, 1.5)


func _brute() -> void:
	_shape([-28, -41, -3, -40, -11, -11, -17, -3, -33, -3, -23, -15], IRON)
	_shape([3, -43, 26, -37, 18, -18, 29, -5, 13, -4, 2, -17], Color("#8e6059"))
	_shape([-32, -65, -29, -85, -5, -92, 19, -82, 35, -66, 23, -43, 4, -31, -24, -39], Color("#d07348"), 3)
	_shape([-28, -77, -15, -85, -4, -73, -12, -56, -26, -52, -39, -59], Color("#f29b5e"))
	_shape([8, -78, 27, -82, 42, -69, 32, -55, 19, -62], Color("#f4ac66"))
	_shape([-17, -41, -11, -53, 23, -55, 24, -44, 7, -38], GOLD)
	_shape([-8, -90, -4, -103, 13, -109, 24, -99, 19, -84, 6, -80], SKIN)
	_shape([-10, -94, -7, -107, 12, -116, 24, -111, 14, -103, 1, -101], Color("#872f46"))
	_shape([31, -65, 39, -71, 62, -104, 66, -101, 45, -62, 39, -55], GOLD)
	_shape([48, -93, 46, -111, 60, -123, 64, -135, 70, -124, 83, -120, 80, -108, 85, -106, 69, -96, 62, -91], IRON, 3)
	draw_line(Vector2(53, -110), Vector2(72, -120), SILVER, 3, true)


func _wraith(stalker: bool) -> void:
	var silk: Color = Color("#583c85") if stalker else Color("#347777")
	var light: Color = VIOLET if stalker else JADE
	if stalker:
		_shape([-8, -48, 4, -42, -1, -25, -22, -9, -41, -8, -32, -14, -15, -28], Color("#46324e"))
		_shape([2, -46, 16, -44, 23, -32, 17, -16, 28, -7, 14, -6, 5, -13, 10, -29, -3, -35], Color("#6a4b83"))
	_shape([-12, -76, 4, -90, 17, -78, 25, -49, 12, -34, 23, -12, 7, -19, -4, -5, -8, -19, -33, -7, -21, -32, -37, -28, -24, -55], silk, 3)
	_shape([-13, -54, -4, -63, -9, -28, -26, -13, -18, -34], silk.lightened(0.23))
	_shape([-9, -74, -4, -84, 10, -79, 16, -66, 1, -59, -11, -65], INK)
	draw_line(Vector2(2, -71), Vector2(12, -73), light, 3, true)
	_shape([-4, -52, 3, -61, 18, -48, 36, -57, 40, -51, 18, -37], silk.lightened(0.22))
	if stalker:
		_shape([25, -52, 37, -61, 65, -80, 53, -62, 32, -47], SILVER)
		_shape([-11, -49, -22, -52, -55, -35, -42, -36, -13, -42], VIOLET)
	else:
		draw_arc(Vector2(1, -78), 23, -2.8, -0.25, 24, light, 2, true)
		draw_arc(Vector2(36, -68), 9, 0, TAU, 22, light, 2, true)
		_shape([31, -68, 36, -82, 42, -69, 37, -61], IVORY)
		for j: int in 3:
			draw_arc(Vector2(0, -45+j*8), 10+j, 0.1, 2.9, 16, GOLD, 1.6, true)


func _warrior() -> void:
	var boss: bool = identity == "nyxara"
	var hero: bool = identity == "kaelen"
	var shield: bool = identity == "aegis_hoplite"
	var bomber: bool = identity == "ashen_bombardier"
	var cloth: Color = RED if hero else (Color("#7647ad") if boss else Color("#2d7280") if shield else Color("#dd7936"))
	if bomber:
		_shape([-14, -77, -29, -89, -43, -83, -49, -63, -41, -43, -24, -39, -17, -49], Color("#745049"), 3)
		draw_arc(Vector2(-31, -63), 14, -2.9, 1.9, 18, GOLD, 3, true)
		draw_polyline(PackedVector2Array([Vector2(-36, -85), Vector2(-34, -96), Vector2(-43, -102), Vector2(-41, -108)]), Color("#fa9d54"), 3, true)
	if boss:
		for j: int in 2:
			var flip: float = 1.0 if j == 0 else -0.72
			var wing: PackedVector2Array = PackedVector2Array([Vector2(-7, -65), Vector2(-28, -87), Vector2(-77, -112), Vector2(-63, -88), Vector2(-68, -69), Vector2(-49, -74), Vector2(-43, -49), Vector2(-31, -61), Vector2(-23, -40)])
			for i: int in wing.size():
				wing[i].x *= flip
			_plate(wing, Color("#513364"), 3)
			draw_line(wing[0], wing[2], VIOLET, 2, true)
			draw_line(wing[1], wing[5], Color("#8c549d"), 2, true)
	var step: float = sin(gait) * pace * 8.0
	_shape([-14, -44, 0, -40, -7, -24, -15-step, -10, -15-step, -4, -29-step, -3, -21-step, -13, -18, -26], IRON)
	_shape([0, -44, 12, -43, 14, -24, 8+step, -12, 15+step, -4, 3+step, -2, -3+step, -10, 3, -25], SKIN)
	_shape([1+step, -18, 12+step, -21, 9+step, -10, 18+step, -5, 17+step, -2, 2+step, -2, -4+step, -9], IRON)
	_shape([-12, -83, 3, -80, -4, -54, -26, -38, -40, -34, -31, -48, -45, -45, -28, -63], cloth.darkened(0.13))
	_shape([-12, -80, -5, -77, -17, -58, -35, -45, -24, -66], cloth.lightened(0.15))
	_shape([-14, -77, 1, -85, 14, -76, 16, -61, 7, -47, -8, -42, -18, -55], IVORY if hero else IRON)
	_shape([-13, -73, 5, -80, 12, -70, -8, -46, -16, -50], cloth)
	_shape([-16, -49, 8, -54, 16, -48, 12, -42, 4, -44, 1, -33, -7, -41, -17, -37, -15, -43], cloth.darkened(0.15))
	draw_line(Vector2(-14, -49), Vector2(9, -53), GOLD, 3, true)
	_shape([-18, -79, -11, -81, -7, -71, -14, -58, -23, -52, -28, -56, -21, -65], SKIN)
	_shape([-7, -86, -10, -96, -4, -106, 7, -108, 14, -99, 13, -93, 17, -90, 12, -88, 9, -81, 1, -80], SKIN)
	_shape([-13, -88, -17, -99, -10, -98, -9, -108, 0, -105, 3, -115, 8, -107, 18, -109, 14, -100, 4, -97, -2, -88, -6, -93], Color("#231a2f"))
	for i: int in 4:
		_shape([-12+i*5, -96-i, -17+i*5, -104-i, -10+i*5, -102-i, -7+i*5, -97-i], GOLD if not hero else RED, 1)
	draw_line(Vector2(6, -94), Vector2(12, -95), INK, 1.7)
	_shape([7, -77, 17, -76, 24, -62, 35, -63, 37, -56, 19, -53, 10, -60], SKIN)
	if shield:
		_shape([-14, -100, -13, -114, -8, -126, 6, -131, 23, -126, 32, -116, 15, -117, 4, -113, -3, -101], Color("#ae404c"))
		_shape([-13, -98, -10, -110, 0, -117, 12, -114, 21, -104, 15, -99, 11, -89, 7, -90, 8, -99, 0, -97, -3, -87, -10, -91], GOLD)
		draw_line(Vector2(-28, -26), Vector2(-16, -123), GOLD, 3, true)
		_shape([-19, -120, -15, -140, -11, -123, -16, -116], SILVER)
		_shape([18, -81, 33, -88, 47, -78, 50, -61, 44, -43, 30, -32, 17, -42, 13, -60], Color("#b17341"), 3)
		_shape([20, -76, 32, -82, 43, -75, 46, -61, 40, -46, 31, -39, 22, -46, 18, -60], Color("#4f6455"))
		_shape([23, -57, 30, -73, 38, -56, 31, -61], GOLD)
	elif bomber:
		draw_circle(Vector2(36, -59), 13, INK)
		draw_circle(Vector2(36, -59), 10, IRON)
		draw_line(Vector2(38, -69), Vector2(42, -78), GOLD, 3)
		draw_circle(Vector2(43, -79), 4, Color("#ff5e3a"))
	elif boss:
		_shape([-10, -101, -19, -121, -7, -114, 0, -106, 12, -121, 17, -126, 15, -107, 8, -99], VIOLET)
		_shape([28, -59, 37, -68, 46, -84, 49, -82, 41, -61, 32, -54], GOLD)
		var whip: PackedVector2Array = PackedVector2Array()
		for i: int in 38:
			var t: float = i/37.0
			var curl: float = t * TAU * 1.12 + 0.12*sin(gait)
			whip.append(Vector2(47, -82)+Vector2(39.0*sin(curl)+31*t, (1.0-cos(curl))*31.0-8*t))
		draw_polyline(whip, Color("#351331"), 5.0, true)
		draw_polyline(whip, Color("#fc5dbe"), 2.1, true)
	else:
		var extension: float = strike * 22.0
		_shape([28, -61, 34, -66, 43+extension, -76, 74+extension, -102, 58+extension, -76, 39, -59, 33, -53], GOLD if hero else VIOLET)
		draw_line(Vector2(38, -62), Vector2(71+extension, -99), IVORY, 2.4, true)
		draw_line(Vector2(27, -69), Vector2(42, -52), GOLD, 4, true)
