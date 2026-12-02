class_name MiniMap
extends Control
## Kuzey-yukarı mini harita: arazi, akarsu, yapılar, mağara, kazı çukurları ve oyuncu yönü.

const RANGE := 32.0
var world: World
var player: Player
var tex: ImageTexture
var holes: Array = []   # Vector2


func setup(w: World, p: Player) -> void:
	world = w
	player = p
	tex = ImageTexture.create_from_image(w.map_image)
	custom_minimum_size = Vector2(180, 180)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_d: float) -> void:
	queue_redraw()


func _w2m(p: Vector2, c: Vector2) -> Vector2:
	return size * 0.5 + (p - c) / RANGE * size.x * 0.5


func _draw() -> void:
	if world == null or player.underground:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
		draw_string(get_theme_default_font(), Vector2(20, size.y * 0.5), "Yeraltı", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		return
	var c := Vector2(player.global_position.x, player.global_position.z)
	var src := Rect2(c + Vector2(World.HALF, World.HALF) - Vector2(RANGE, RANGE), Vector2(RANGE, RANGE) * 2.0)
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size), src)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.9, 0.75, 0.3, 0.9), false, 2.0)
	for h in holes:
		var m := _w2m(h, c)
		if Rect2(Vector2.ZERO, size).has_point(m):
			draw_circle(m, 3.0, Color(0.35, 0.2, 0.1))
	var marks := [[World.RUIN_CENTER, Color(0.9, 0.85, 0.7)], [World.CAVE + Vector2(-4, 0), Color(0.6, 0.8, 1.0)], [World.HUT, Color(0.8, 0.6, 0.4)]]
	if world.entrance_node != null:
		var e := world.entrance_pos()
		marks.append([Vector2(e.x, e.z), Color(1.0, 0.6, 0.1)])
	for mk in marks:
		var m := _w2m(mk[0], c)
		if Rect2(Vector2.ZERO, size).has_point(m):
			draw_rect(Rect2(m - Vector2(4, 4), Vector2(8, 8)), mk[1])
	var ctr := size * 0.5
	var f := Vector2(-sin(player.yaw), -cos(player.yaw))
	var r := Vector2(f.y, -f.x)
	draw_colored_polygon(PackedVector2Array([ctr + f * 10, ctr - f * 6 + r * 6, ctr - f * 6 - r * 6]), Color(0.2, 0.9, 1.0))
	draw_string(get_theme_default_font(), Vector2(size.x * 0.5 - 5, 16), "K", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
