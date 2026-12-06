extends Control

## Bold inked floating combat numbers, drawn in a single canvas item from a fixed pool.
## Kinds: normal, crit, backstab, wall_slam, doom, deflect, heal, (player_hit).

const POOL_SIZE: int = 72
const LIFETIME: float = 0.95

const KIND_STYLE: Dictionary = {
	"normal": {"color": Color(1.0, 0.97, 0.9, 1.0), "size": 40, "tag": ""},
	"crit": {"color": Color(1.0, 0.82, 0.2, 1.0), "size": 56, "tag": "CRIT!"},
	"backstab": {"color": Color(0.78, 0.48, 1.0, 1.0), "size": 50, "tag": "BACKSTAB!"},
	"wall_slam": {"color": Color(1.0, 0.55, 0.18, 1.0), "size": 52, "tag": "WALL SLAM!"},
	"doom": {"color": Color(0.95, 0.22, 0.35, 1.0), "size": 54, "tag": "DOOM!"},
	"deflect": {"color": Color(0.45, 0.9, 1.0, 1.0), "size": 40, "tag": "DEFLECTED!"},
	"heal": {"color": Color(0.45, 1.0, 0.45, 1.0), "size": 42, "tag": "HEAL"},
	"player_hit": {"color": Color(1.0, 0.3, 0.25, 1.0), "size": 40, "tag": ""}
}

const KIND_ALIASES: Dictionary = {
	"critical": "crit", "deflected": "deflect", "wallslam": "wall_slam", "slam": "wall_slam",
	"doomed": "doom", "healing": "heal", "hit": "normal", "damage": "normal", "player": "player_hit"
}

var _pos: PackedVector2Array = PackedVector2Array()
var _vel: PackedVector2Array = PackedVector2Array()
var _age: PackedFloat32Array = PackedFloat32Array()
var _size: PackedInt32Array = PackedInt32Array()
var _text: PackedStringArray = PackedStringArray()
var _tag: PackedStringArray = PackedStringArray()
var _color: PackedColorArray = PackedColorArray()
var _cursor: int = 0
var _alive: int = 0
var _font: Font = null
var _tag_font: Font = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UnderworldTheme.body_font()
	_tag_font = UnderworldTheme.display_font()
	_pos.resize(POOL_SIZE)
	_vel.resize(POOL_SIZE)
	_age.resize(POOL_SIZE)
	_size.resize(POOL_SIZE)
	_text.resize(POOL_SIZE)
	_tag.resize(POOL_SIZE)
	_color.resize(POOL_SIZE)
	for i: int in range(POOL_SIZE):
		_age[i] = LIFETIME + 1.0
	_rng.randomize()
	EventBus.damage_number_requested.connect(_on_damage_number)


func _on_damage_number(world_pos: Vector2, amount: int, kind: String, tint: Color) -> void:
	spawn_world(world_pos, amount, kind, tint)


func spawn_world(world_pos: Vector2, amount: int, kind: String, tint: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	var screen: Vector2 = get_viewport().get_canvas_transform() * world_pos
	screen = get_global_transform_with_canvas().affine_inverse() * screen
	spawn_screen(screen, amount, kind, tint)


func spawn_screen(screen_pos: Vector2, amount: int, kind: String, tint: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	var k: String = kind.to_lower().replace("-", "_").replace(" ", "_")
	if KIND_ALIASES.has(k):
		k = String(KIND_ALIASES[k])
	if not KIND_STYLE.has(k):
		k = "normal"
	var style: Dictionary = KIND_STYLE[k] as Dictionary
	var i: int = _cursor
	_cursor = (_cursor + 1) % POOL_SIZE
	var col: Color = style["color"] as Color
	if tint.a > 0.01 and k == "normal":
		col = tint
	var text: String = ""
	if k == "heal":
		text = "+%d" % amount
	elif amount > 0:
		text = str(amount)
	_pos[i] = screen_pos + Vector2(_rng.randf_range(-22.0, 22.0), _rng.randf_range(-30.0, -10.0))
	_vel[i] = Vector2(_rng.randf_range(-40.0, 40.0), -170.0 - (40.0 if k != "normal" else 0.0))
	_age[i] = 0.0
	_size[i] = int(style["size"])
	_text[i] = text
	_tag[i] = String(style["tag"]) if k != "heal" or amount <= 0 else ""
	_color[i] = col
	_alive = POOL_SIZE


func clear_all() -> void:
	for i: int in range(POOL_SIZE):
		_age[i] = LIFETIME + 1.0
	_alive = 0
	queue_redraw()


func _process(delta: float) -> void:
	if _alive <= 0:
		return
	var any: int = 0
	for i: int in range(POOL_SIZE):
		if _age[i] <= LIFETIME:
			_age[i] += delta
			_vel[i] = Vector2(_vel[i].x * (1.0 - delta * 3.0), _vel[i].y + 380.0 * delta)
			_pos[i] += _vel[i] * delta
			any += 1
	_alive = any
	queue_redraw()


func _draw() -> void:
	for i: int in range(POOL_SIZE):
		var age: float = _age[i]
		if age > LIFETIME:
			continue
		# Punchy pop: overshoot scale then settle, fade the last 35%.
		var pop: float = 1.0
		if age < 0.1:
			pop = lerpf(1.75, 1.0, age / 0.1)
		var fade: float = clampf((LIFETIME - age) / (LIFETIME * 0.35), 0.0, 1.0)
		var col: Color = _color[i]
		col.a = fade
		var ink: Color = Color(UnderworldTheme.INK.r, UnderworldTheme.INK.g, UnderworldTheme.INK.b, fade)
		var p: Vector2 = _pos[i]
		draw_set_transform(p, 0.0, Vector2(pop, pop))
		var fs: int = _size[i]
		var text: String = _text[i]
		if not text.is_empty():
			var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
			var base: Vector2 = Vector2(-w * 0.5, 0.0)
			draw_string_outline(_font, base + Vector2(0.0, 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 12, Color(0.0, 0.0, 0.0, 0.45 * fade))
			draw_string_outline(_font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 9, ink)
			draw_string(_font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, col)
		var tag: String = _tag[i]
		if not tag.is_empty():
			var tfs: int = 24
			var tw: float = _tag_font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, tfs).x
			var ty: float = -float(fs) * 0.85 if not text.is_empty() else 0.0
			var tpos: Vector2 = Vector2(-tw * 0.5, ty)
			draw_string_outline(_tag_font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, tfs, 7, ink)
			draw_string(_tag_font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, tfs, col.lightened(0.25))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
