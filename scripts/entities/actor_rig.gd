class_name StyxActorRig
extends Node2D

## All silhouettes are drawn in a right-facing pose, anchored at the feet.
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


func _ready() -> void:
	_hovers = identity == "cinder_skull" or identity == "wraith_weaver"
	stature = 1.75 if identity == "nyxara" else (1.3 if identity == "stygian_brute" else 1.0)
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
			height = 285.0
			_rest_rim = 0.85
			_rim_color = Color("#f8c6ff")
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
	var radius := 44.0 if identity == "nyxara" else (30.0 if identity == "kaelen" else 24.0 * stature)
	_shadow = StyxContactShadow.new(radius)
	add_child(_shadow)
	var prefix: String = "hero" if identity == "kaelen" else ("boss" if identity == "nyxara" else "enemy")
	rest_art = AssetRegistry.get_texture("sprites/%s_%s.png" % [prefix, identity])
	if rest_art != null:
		if _ink == null:
			_ink = ShaderMaterial.new()
			_ink.shader = ACTOR_INK
		sprite = Sprite2D.new()
		sprite.material = _ink
		sprite.set_instance_shader_parameter("rim_strength", _rest_rim)
		sprite.set_instance_shader_parameter("rim_color", _rim_color)
		sprite.set_instance_shader_parameter("enemy_flash", identity != "kaelen")
		match identity:
			"kaelen": sprite.modulate = Color(1.24, 1.20, 1.16)
			"stygian_brute": sprite.modulate = Color(1.22, 1.18, 1.14)
			"nyxara":
				sprite.modulate = Color(1.24, 1.18, 1.32)
				sprite.set_instance_shader_parameter("rim_floor", 0.84)
		_set_art(rest_art)
		add_child(sprite)
		_ground_shadow(1.0)
	if identity != "kaelen":
		head_socket = Node2D.new()
		add_child(head_socket)
		head_socket.position = Vector2(0, -height)
		_update_head_socket(1.0)


func set_biome(biome: String) -> void:
	_hub_lighting = identity == "kaelen" and biome == "hub"
	if sprite == null:
		return
	if identity in ["stygian_brute", "shade_stalker"] and biome == "asphodel":
		_rim_color = Color("#ffbe64")
		_rest_rim = 0.91
		if identity == "shade_stalker":
			sprite.modulate = Color(1.16, 1.13, 1.10)
		sprite.set_instance_shader_parameter("rim_color", _rim_color)
	_update_rim()


func _update_rim() -> void:
	var strength := 0.95 if anticipation else _rest_rim
	sprite.set_instance_shader_parameter("rim_strength", 0.14 if _hub_lighting else strength)


func _set_art(art: Texture2D) -> void:
	if art == null or art == sprite.texture:
		return
	sprite.texture = art
	# All four Master Kaelen canvases use the same registration and scale.
	var headroom := 10.0
	var pose_height := height
	var boots: Vector4 = FOOTPRINTS.get(identity, Vector4(104, 246, 147, 246))
	if art == rest_art and identity == "nyxara":
		headroom = 21.0
	elif art == windup_art:
		boots = Vector4(55, 245, 211, 231)
		if identity == "nyxara":
			headroom = 21.0
			pose_height *= 0.96
			boots = Vector4(162, 304, 325, 372)
	elif art == dash_art or art == recover_art:
		boots = Vector4(60, 245, 130, 225)
	elif art == strike_art:
		boots = ATTACK_FEET[identity]
		match identity:
			"aegis_hoplite":
				headroom = 70.0
				pose_height *= 0.82
			"shade_stalker":
				headroom = 55.0
				pose_height *= 0.83
	_rest_scale = pose_height / (art.get_height() - headroom - 10.0)
	if HEAD_X.has(identity):
		var columns: Vector2 = HEAD_X[identity]
		var on_strike := art == strike_art
		var head_y := headroom
		if on_strike and identity in ["wraith_weaver", "stygian_brute"]:
			head_y = 68.0 # The orb or raised axe extends above the crown.
		_painted_head = Vector2(columns.y if on_strike else columns.x, head_y) - Vector2(art.get_width() * 0.5, art.get_height() - 10.0)
	# Keep six texels beyond the ink for the rim kernel, and skip shading the
	# wide transparent gutters around narrow figures in crowded encounters.
	sprite.region_enabled = true
	var gutter := _side_margin if art == rest_art else 4
	sprite.region_rect = Rect2(gutter, headroom - 6, art.get_width() - 2 * gutter, art.get_height() - headroom + 2)
	sprite.scale = Vector2.ONE * _rest_scale
	sprite.offset.y = 6.0 - sprite.region_rect.size.y * 0.5
	var foot_origin := Vector2(art.get_width() * 0.5, art.get_height() - 10.0)
	_rear_foot = Vector2(boots.x, boots.y) - foot_origin
	_lead_foot = Vector2(boots.z, boots.w) - foot_origin
	sprite.set_instance_shader_parameter("rim_px", clampf(3.0 / _rest_scale, 0.5, 6.0))


func pose(motion: Vector2, look: Vector2, reach: float, winding: bool, delta: float, stance: String = "") -> void:
	if absf(look.x) > 0.07:
		facing = look
	pace = minf(motion.length() / 360.0, 1.0)
	gait += delta * (3.3 + pace * 11.0)
	var changed_pose := winding != anticipation
	strike = reach
	anticipation = winding
	if flash > 0.0 and identity == "kaelen":
		flash = maxf(0.0, flash - delta * 13.0)
		if sprite != null:
			sprite.set_instance_shader_parameter("flash_amount", flash)
	if sprite != null and changed_pose:
		_update_rim()
	var side: float = -1.0 if facing.x < 0.0 else 1.0
	if sprite != null:
		var art := rest_art
		if stance == "dash" and dash_art != null:
			art = dash_art
		elif stance == "windup" and windup_art != null:
			art = windup_art
		elif stance == "recover" and recover_art != null:
			art = recover_art
		elif stance == "strike" and strike_art != null:
			art = strike_art
		_set_art(art)
		var dashing := stance == "dash" or (identity == "nyxara" and stance == "strike" and motion.length_squared() > 90000.0)
		_dash_lift = move_toward(_dash_lift, 1.0 if dashing else 0.0, delta * 14.0)
		var anticipation_squash := winding and identity != "kaelen"
		var compression := 0.075 if anticipation_squash else 0.045 * strike
		sprite.flip_h = side < 0
		sprite.scale = Vector2(1.09 if anticipation_squash else 1.0, 1.0 - compression + 0.022 * pace * sin(gait)) * _rest_scale
		sprite.rotation = -side * 0.10 if winding else clampf(motion.x * 0.00009 + side * strike * 0.07, -0.15, 0.15)
		sprite.position = Vector2(side * (-9.0 if winding else 10.0 * strike), sin(gait) * (1.0 + pace * 2.0))
		if identity == "kaelen" and art == strike_art:
			# The lean is painted. Extend, then settle around the same planted toe.
			sprite.rotation = side * lerpf(-0.045, 0.045, strike)
			var squash := 0.055 * strike
			if impact_frames > 0:
				squash = 0.14 if impact_frames == 2 else -0.045
				impact_frames -= 1
			sprite.scale = Vector2(1.0 + squash, 1.0 - squash) * _rest_scale
			var planted := Vector2(side * lerpf(21.0, 35.0, strike), -4)
			sprite.position = planted - (_lead_foot * Vector2(side, 1) * sprite.scale).rotated(sprite.rotation)
		if hit_recoil > 0.0:
			var kick := hit_recoil / RECOIL_TIME
			var squash := (0.15 * absf(_impact_direction.x) - 0.12 * absf(_impact_direction.y)) * kick
			sprite.scale *= Vector2(1.0 + squash, 1.0 / (1.0 + squash))
			sprite.rotation += _impact_direction.x * 0.14 * kick
			hit_recoil = maxf(0.0, hit_recoil - delta)
		_ground_shadow(side)
		_update_head_socket(side)
	else:
		queue_redraw()


func _ground_shadow(side: float) -> void:
	var facing_scale := Vector2(side, 1)
	var rear := sprite.transform * (_rear_foot * facing_scale)
	var lead := sprite.transform * (_lead_foot * facing_scale)
	# Project raised feet onto the floor rather than tilting a shadow up a lifted shin.
	var sole_y := maxf(rear.y, lead.y)
	var toe_planted := identity == "kaelen" and sprite.texture == strike_art
	if not _hovers and not toe_planted and sprite.texture != dash_art:
		sprite.position.y -= sole_y
	# In a one-legged stance concentrate the contact near the weight-bearing boot.
	var support := smoothstep(13.0, 40.0, absf(rear.y - lead.y)) * 0.52
	if rear.y > lead.y:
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
	rear.y = clampf(rear.y - sole_y, -10.0, 0.0)
	lead.y = clampf(lead.y - sole_y, -10.0, 0.0)
	_shadow.position = (rear + lead) * 0.5 + Vector2.DOWN * 2.0
	var axis := lead - rear
	_shadow.rotation = axis.angle()
	var width := maxf(axis.length() + 18.0 * stature, 44.0 * stature) * 1.25
	_shadow.scale = StyxContactShadow.FOOTPRINT_SCALE * width * (1.0 - 0.15 * _dash_lift) / 64.0
	_shadow.modulate.a = 1.0 - 0.24 * _dash_lift


func _update_head_socket(side: float) -> void:
	if head_socket != null and sprite != null and identity != "nyxara":
		head_socket.position = sprite.transform * (_painted_head * Vector2(side, 1.0))


func hit_flash(direction: Vector2 = Vector2.ZERO) -> void:
	if identity != "kaelen":
		hit_recoil = RECOIL_TIME
		_impact_direction = -facing if direction.is_zero_approx() else direction.normalized()
		if _flash_tween != null:
			_flash_tween.kill()
		_set_flash(ENEMY_FLASH_PEAK)
		# Room hit-stop disables physics processing. Keep the 75ms flash clock
		# running across those held poses, while respecting an actual menu pause.
		_flash_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
		_flash_tween.tween_method(_set_flash, ENEMY_FLASH_PEAK, 0.0, ENEMY_FLASH_TIME)
	else:
		_set_flash(0.65)


func _set_flash(amount: float) -> void:
	flash = amount
	if sprite != null:
		sprite.set_instance_shader_parameter("flash_amount", flash)
	else:
		queue_redraw()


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
