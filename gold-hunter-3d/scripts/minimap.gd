class_name MiniMap
extends Control
## Kuzey-yukarı mini harita: arazi, akarsu, yapılar, mağara, kazı çukurları ve oyuncu yönü.

const RANGE := 32.0
var world: World
var player: Player
var tex: ImageTexture
var holes: Array = []   # Vector2
var main
var fog_tex: ImageTexture
var _fog_img: Image
var _fog_t := 0.0


func setup(w: World, p: Player) -> void:
	world = w
	player = p
	tex = ImageTexture.create_from_image(w.map_image)
	custom_minimum_size = Vector2(180, 180)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(d: float) -> void:
	_fog_t -= d
	if _fog_t <= 0.0:
		_fog_t = 0.5
		_update_fog()
	queue_redraw()


## Keşfedilmemiş bölgeler karanlık (keşif sisi)
func _update_fog() -> void:
	var n: int = GameState.FOG_N
	if _fog_img == null:
		_fog_img = Image.create(n, n, false, Image.FORMAT_RGBA8)
	var ex: PackedByteArray = GameState.explored
	for z in n:
		for x in n:
			var e := ex.size() == n * n and ex[z * n + x] == 1
			_fog_img.set_pixel(x, z, Color(0, 0, 0, 0.0 if e else 0.82))
	if fog_tex == null:
		fog_tex = ImageTexture.create_from_image(_fog_img)
	else:
		fog_tex.update(_fog_img)


func _w2m(p: Vector2, c: Vector2) -> Vector2:
	return size * 0.5 + (p - c) / RANGE * size.x * 0.5


func _draw() -> void:
	if world == null or player.underground:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
		draw_string(get_theme_default_font(), Vector2(20, size.y * 0.5), "Yeraltı", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		return
	var c := Vector2(player.global_position.x, player.global_position.z)
	if main != null and main.vehicles != null and main.vehicles.flying and main.vehicles.drone != null:
		c = Vector2(main.vehicles.drone.global_position.x, main.vehicles.drone.global_position.z)
	var src := Rect2(c + Vector2(World.HALF, World.HALF) - Vector2(RANGE, RANGE), Vector2(RANGE, RANGE) * 2.0)
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size), src)
	if fog_tex != null:
		var fs := Rect2((src.position) / 2.0, src.size / 2.0)
		draw_texture_rect_region(fog_tex, Rect2(Vector2.ZERO, size), fs)
	var sc := size.x * 0.5 / RANGE
	# İpucu haritaları (hedef dairenin içinde, merkez kaydırılmış)
	for t in world.targets:
		if t["found"]:
			continue
		var id := int(t["id"])
		if GameState.hint_targets.has(id):
			var off := Vector2(sin(id * 1.7), cos(id * 2.3)) * 4.0
			draw_arc(_w2m(Vector2(t["x"], t["z"]) + off, c), 7.0 * sc, 0, TAU, 24, Color(1.0, 0.85, 0.2, 0.9), 2.0)
		if id == 997 and GameState.legend_map:
			var m := _w2m(Vector2(t["x"], t["z"]) + Vector2(2.0, -1.5), c)
			draw_line(m - Vector2(7, 7), m + Vector2(7, 7), Color(1.0, 0.75, 0.1), 3.0)
			draw_line(m - Vector2(7, -7), m + Vector2(7, -7), Color(1.0, 0.75, 0.1), 3.0)
			draw_arc(m, 5.0 * sc, 0, TAU, 24, Color(1.0, 0.75, 0.1, 0.7), 1.5)
		if main != null and main.tutor != null and main.tutor.hint_target == id:
			var off3 := Vector2(sin(id * 0.7), cos(id * 1.3)) * 5.0
			draw_arc(_w2m(Vector2(t["x"], t["z"]) + off3, c), 9.0 * sc, 0, TAU, 24, Color(1.0, 0.55, 0.1, 0.95), 2.5)
		if GameState.side_quest.get("id", -1) == id:
			var off2 := Vector2(cos(id * 0.9), sin(id * 1.1)) * 3.0
			draw_arc(_w2m(Vector2(t["x"], t["z"]) + off2, c), 6.0 * sc, 0, TAU, 24, Color(0.4, 0.75, 1.0, 0.95), 2.0)
	for q in GameState.drone_pois:
		var mq := _w2m(Vector2(q[0], q[1]), c)
		if Rect2(Vector2.ZERO, size).has_point(mq):
			var pc := Color(1.0, 0.45, 0.1) if q[2] == "thermal" else Color(0.7, 1.0, 0.2)
			draw_rect(Rect2(mq - Vector2(4, 4), Vector2(8, 8)), pc, false, 2.0)
	if main != null and main.npcs != null:
		for n in main.npcs.list:
			var p: Vector3 = n["node"].global_position
			var m := _w2m(Vector2(p.x, p.z), c)
			if Rect2(Vector2.ZERO, size).has_point(m):
				draw_circle(m, 4.0, Color(1.0, 0.3, 0.3) if n["kind"] == "rival" else Color(0.4, 1.0, 0.4))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.9, 0.75, 0.3, 0.9), false, 2.0)
	for h in holes:
		var m := _w2m(h, c)
		if Rect2(Vector2.ZERO, size).has_point(m):
			draw_circle(m, 3.0, Color(0.35, 0.2, 0.1))
	var marks := [[World.RUIN_CENTER, Color(0.9, 0.85, 0.7)], [World.CAVE + Vector2(-4, 0), Color(0.6, 0.8, 1.0)], [World.HUT, Color(0.8, 0.6, 0.4)],
		[World.VILLAGE, Color(0.75, 0.65, 0.5)], [World.TEMPLE, Color(0.95, 0.95, 0.85)]]
	if GameState.hq_level > 0:
		marks.append([Vehicles.HQ_POS, Color(1.0, 0.55, 0.1)])
	if GameState.camp.size() == 3:
		marks.append([Vector2(GameState.camp[0], GameState.camp[2]), Color(0.3, 0.8, 0.4)])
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
