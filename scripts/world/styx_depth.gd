class_name StyxDepth
extends Node2D

## Three planes below the lip move at different rates as the camera passes.
var molten: bool
var flow_material: ShaderMaterial
var depth_offset: Vector2
var clock: float
var surface: Polygon2D


func _ready() -> void:
	clock = position.x*0.012+position.y*0.032
	if flow_material != null:
		surface = Polygon2D.new()
		surface.polygon = ChamberBuilder.diamond(Vector2.ZERO, 0.74)
		surface.uv = PackedVector2Array([Vector2(0.5, 0), Vector2(1, 0.5), Vector2(0.5, 1), Vector2(0, 0.5)])
		surface.material = flow_material
		surface.modulate.a = 0.50
		surface.show_behind_parent = true
		add_child(surface)


func _process(dt: float) -> void:
	clock += dt
	var camera: Camera2D = get_viewport().get_camera_2d()
	if camera != null:
		depth_offset = ((camera.global_position-global_position)*0.024).limit_length(10)
	if surface != null:
		surface.position = depth_offset * 0.65
	queue_redraw()


func _draw() -> void:
	var glow: Color = Color("#ff785a") if molten else Color("#5ee8a8")
	draw_set_transform(depth_offset+Vector2(0, 5), 0, Vector2(1, 0.36))
	for i: int in 4:
		draw_circle(Vector2.ZERO, 32-i*6, Color(glow, 0.042+i*0.013), true, -1, true)
	draw_set_transform(depth_offset*0.55, 0, Vector2.ONE)
	for j: int in 5:
		var t: float = fposmod(clock*(0.2+j*0.018)+j*0.23, 1.0)
		var p: Vector2 = Vector2(sin(j*2.39+clock*0.4)*33, 11-t*30)
		draw_line(p, p+Vector2(1, -2-j%3), Color(glow, sin(PI*t)*0.72), 1.6, true)
