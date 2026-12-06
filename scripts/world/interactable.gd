class_name ChamberInteractable
extends Area2D

signal activated(item: ChamberInteractable, player: PlayerController)

var kind: String = "door"
var reward: String = "boon"
var god_id: String = "athena"
var unlocked: bool = false:
	set(value):
		unlocked = value
		queue_redraw()
var mirrored: bool = false
var sanctum: bool = false
var sigil: Node2D
var door_art: Texture2D
var shrine_art: Texture2D
var orb_art: Texture2D
var crest: Texture2D


func _ready() -> void:
	add_to_group("interactables")
	collision_layer = 64
	collision_mask = 0
	monitoring = false
	var disc: CircleShape2D = CircleShape2D.new()
	disc.radius = 42
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.shape = disc
	add_child(shape)
	if kind == "door":
		door_art = AssetRegistry.get_texture("sprites/prop_sanctum_parapet.png" if sanctum else "sprites/prop_exit_door.png")
	elif kind == "mirror":
		shrine_art = AssetRegistry.get_texture("sprites/prop_hub_mirror_shrine.png")
	elif kind == "boon":
		orb_art = AssetRegistry.get_texture("sprites/prop_boon_orb.png")
	if reward == "boon" or kind == "boon":
		crest = AssetRegistry.get_texture("icons/crest_%s.png" % god_id)

	if kind in ["boon", "door"]:
		sigil = Node2D.new()
		sigil.draw.connect(_draw_sigil)
		add_child(sigil)
		var base_y := -104.0 if kind == "door" else -49.0
		sigil.position.y = base_y
		var sway := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		sway.tween_property(sigil, "position:y", base_y - 4.0, 0.9)
		sway.tween_property(sigil, "position:y", base_y, 0.9)


func prompt() -> String:
	match kind:
		"mirror":
			return "Gaze into the Mirror"
		"shop":
			return "Trade with Charon"
		"boon":
			return "Accept %s's blessing" % god_id.capitalize()
		_:
			if reward == "victory":
				return "Leave Tartarus"
			return "Begin escape" if reward == "escape" else "Enter  ·  %s" % reward.capitalize()


func activate(player: PlayerController) -> void:
	if unlocked:
		activated.emit(self, player)


func _p(points: PackedVector2Array, tint: Color) -> void:
	draw_colored_polygon(points, tint)
	var loop: PackedVector2Array = points.duplicate()
	loop.append(loop[0])
	draw_polyline(loop, Color("#120f1c"), 2.4, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		queue_redraw()


func _draw() -> void:
	match kind:
		"door":
			if sanctum:
				_elysian_gate()
			elif door_art != null:
				draw_set_transform(Vector2.ZERO, 0, Vector2(-1 if mirrored else 1, 1))
				draw_texture_rect(door_art, Rect2(-94, -206, 188, 216), false, Color.WHITE if unlocked else Color("#a9a4ac"))
			else:
				_gate()
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			sigil.queue_redraw()
		"mirror":
			if shrine_art != null:
				draw_texture_rect(shrine_art, Rect2(-108, -244, 216, 259), false)
				return
			_gate(0.7)
			draw_set_transform(Vector2(0, -65), 0, Vector2(0.63, 1))
			draw_circle(Vector2.ZERO, 40, Color("#99775c"), true, -1, true)
			draw_circle(Vector2.ZERO, 36, Color("#312541"), true, -1, true)
			draw_arc(Vector2.ZERO, 31, 2, 4.6, 25, Color("#c597cf"), 3, true)
		"shop":
			_p(ChamberBuilder.diamond(Vector2.ZERO, 0.68), Color("#6b4c42"))
			for j: int in 4:
				draw_set_transform(Vector2(-21+j*13, -12-j%2*4), 0, Vector2(1, 0.5))
				draw_circle(Vector2.ZERO, 10, Color("#e5b563"), true, -1, true)
				draw_arc(Vector2.ZERO, 8, 0, TAU, 18, Color("#805133"), 2, true)
		"boon":
			var room := get_parent().get_parent() as ChamberBuilder
			if get_tree().paused or (room != null and is_instance_valid(room.dialogue_overlay) and room.dialogue_overlay.is_visible_in_tree()):
				return
			var tint: Color = _god_color()
			draw_texture_rect(FxMaterials.soft_dot_texture(), Rect2(-48, -19, 96, 38), false, Color(tint, 0.49))
			draw_set_transform(Vector2.ZERO, 0, Vector2(1, 0.43))
			draw_arc(Vector2.ZERO, 38, 0, TAU, 38, tint, 2, true)
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			sigil.queue_redraw()


func _elysian_gate() -> void:
	var sill := Vector2(0, 7)
	var rise := Vector2(0, -141)
	var gold := Color("#e6c373")
	var vault := PackedVector2Array([sill + Vector2(-51,0), rise + Vector2(-51,0)])
	for j: int in range(1, 21):
		var ray := Vector2.from_angle(PI + PI*j/20.0)
		vault.append(rise + ray*Vector2(51, 53))
	vault.append(sill + Vector2(51, 0))
	draw_colored_polygon(vault, Color("#446e6b"))
	draw_polyline(vault, Color("#d8d5bc"), 10, true)
	draw_polyline(vault, gold, 2.4, true)
	for side: int in [-1, 1]:
		draw_set_transform(Vector2(side*54, 7), 0, Vector2(side, 1))
		draw_texture_rect(door_art, Rect2(-39,-158,96,164), false)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	var pediment := PackedVector2Array([Vector2(-74,-156),Vector2(0,-201),Vector2(74,-156)])
	var ivory := Color("#f0e2be")
	var sage := Color("#879c8f")
	draw_polygon(pediment, PackedColorArray([sage, Color("#d7cba7"), ivory]))
	var recess := PackedVector2Array([Vector2(-53,-161), Vector2(0,-193), Vector2(53,-161)])
	draw_polygon(recess, PackedColorArray([Color("#9aa58f"), Color("#a5aa90"), Color("#d5c59d")]))
	draw_polyline(recess, sage.darkened(0.23), 2.4, true)
	draw_polyline(pediment, ivory, 6.0, true)
	draw_polyline(pediment, gold, 1.8, true)
	draw_rect(Rect2(-77, -157, 154, 10), Color("#788a7b"))
	for x: int in range(-70, 71, 10):
		draw_rect(Rect2(x, -155, 6, 5), ivory)
	draw_rect(Rect2(-79, -160, 158, 4), ivory)
	draw_line(Vector2(-76, -147), Vector2(76, -147), gold, 2.4, true)
	# A carved palmette fills the tympanum above the reward sigil.
	var root := Vector2(0, -162)
	for j: int in range(-3, 4):
		var axis := Vector2.UP.rotated(j * 0.36)
		var side := axis.orthogonal() * 2.7
		var tip := root + axis * (25 - absi(j) * 2)
		var middle := root.lerp(tip, 0.59)
		draw_colored_polygon(PackedVector2Array([root, middle - side, tip, middle + side]), gold.darkened(0.26))
		draw_colored_polygon(PackedVector2Array([root, tip, middle + side]), ivory)


func _gate(factor: float = 1.0) -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2((-1 if mirrored else 1)*factor, factor))
	var arch: PackedVector2Array = PackedVector2Array([Vector2(-60, 10), Vector2(-60, -110), Vector2(-52, -143), Vector2(-24, -168), Vector2(0, -181), Vector2(26, -161), Vector2(53, -131), Vector2(59, -98), Vector2(59, 10)])
	_p(arch, Color("#6a645c"))
	for i: int in arch.size():
		arch[i] = arch[i]*Vector2(0.77, 0.89)
	_p(arch, Color("#1c1c2a"))
	for side: int in [-1, 1]:
		var x: float = side*57.0
		draw_line(Vector2(x, 5), Vector2(x, -126), Color("#302d34"), 16, true)
		draw_line(Vector2(x-3, 1), Vector2(x-3, -122), Color("#a69a7a"), 3, true)
		for j: int in 3:
			draw_line(Vector2(x-10, -9-j*53), Vector2(x+10, -9-j*53), Color("#c3a778"), 4, true)
	for j: int in 7:
		var x: float = -36.0+j*12
		draw_line(Vector2(x, -10), Vector2(x, -126+absf(x)*0.45), Color("#44434b"), 3, true)
	draw_line(Vector2(-43, -14), Vector2(43, -14), Color("#b09976"), 4, true)


func _god_color() -> Color:
	return {"zeus":Color("#ffce64"),"athena":Color("#c2ceff"),"ares":Color("#ff777e"),"artemis":Color("#90e89d"),"poseidon":Color("#7be3d3")}.get(god_id, Color("#b5e8c1"))


func _draw_sigil() -> void:
	if kind == "boon" and orb_art != null:
		sigil.draw_texture_rect(FxMaterials.soft_dot_texture(), Rect2(-62, -62, 124, 124), false, Color(_god_color(), 0.73))
		sigil.draw_texture_rect(orb_art, Rect2(-38, -38, 76, 76), false)
		return
	var p := Vector2.ZERO
	var symbol := reward if kind == "door" else "boon"
	var lit := unlocked or kind == "boon"
	var tint: Color = _god_color() if symbol == "boon" else Color("#edc27a") if symbol in ["obols","escape"] else Color("#c397ef")
	if not lit:
		tint = tint.darkened(0.48)
	sigil.draw_circle(p, 30, Color(tint, 0.12 if lit else 0.05), true, -1, true)
	var plate: PackedVector2Array = PackedVector2Array([p+Vector2(0, -25), p+Vector2(20, 0), p+Vector2(0, 25), p+Vector2(-20, 0)])
	sigil.draw_colored_polygon(plate, Color("#25232c"))
	plate.append(plate[0])
	sigil.draw_polyline(plate, tint, 2.4, true)
	if symbol=="boon" and crest != null:
		sigil.draw_texture_rect(crest, Rect2(p-Vector2(19, 19), Vector2(38, 38)), false)
	elif symbol=="obols":
		sigil.draw_arc(p, 10, 0, TAU, 26, tint, 3, true)
		sigil.draw_line(p+Vector2(-2, 6), p+Vector2(3, -7), tint, 2, true)
	elif symbol in ["escape","victory"]:
		sigil.draw_polyline(PackedVector2Array([p+Vector2(-9, 6), p+Vector2(0, -9), p+Vector2(9, 6)]), tint, 3, true)
	elif symbol=="darkness":
		sigil.draw_colored_polygon(PackedVector2Array([p+Vector2(-7, 1), p+Vector2(1, -13), p+Vector2(8, -1), p+Vector2(1, 11)]), tint)
		sigil.draw_line(p+Vector2(1, -12), p+Vector2(2, 7), Color("#f4caff"), 1.8, true)
	else:
		for i: int in 6:
			var dir: Vector2 = Vector2.from_angle(TAU*i/6.0)
			sigil.draw_line(p+dir*4, p+dir*12, tint, 2.2, true)
