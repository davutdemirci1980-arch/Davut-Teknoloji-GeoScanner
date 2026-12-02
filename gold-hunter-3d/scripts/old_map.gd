class_name OldMap
extends Control
## Eski parşömen harita: karargâh, pusula, kesik yol ve X işareti. Konum gerçek hedeften
## hesaplanır; çizim el yapımı görünsün diye tohumlu küçük titreşimler eklenir.

var adv: Dictionary = {}


func _ready() -> void:
	custom_minimum_size = Vector2(420, 300)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.86, 0.76, 0.55))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(adv.get("map_seed", 1))
	for i in 40:
		draw_circle(Vector2(rng.randf() * size.x, rng.randf() * size.y), rng.randf_range(4, 22), Color(0.6, 0.45, 0.25, 0.08))
	draw_rect(r.grow(-6), Color(0.45, 0.3, 0.15), false, 3.0)
	if adv.is_empty():
		return
	var f := get_theme_default_font()
	var ink := Color(0.3, 0.18, 0.08)
	var hq := Vector2(size.x * 0.5, size.y * 0.55)
	var ang: float = TAU * int(adv["dir"]) / 8.0
	var dir := Vector2(sin(ang), -cos(ang))
	var len := minf(size.x, size.y) * 0.38
	var x := hq + dir * len
	var prev := hq
	for i in range(1, 13):
		var p := hq + dir * len * i / 12.0 + dir.orthogonal() * rng.randf_range(-6, 6)
		if i % 2 == 1:
			draw_line(prev, p, ink, 2.0)
		prev = p
	draw_rect(Rect2(hq - Vector2(9, 9), Vector2(18, 18)), ink, false, 2.5)
	draw_string(f, hq + Vector2(12, 16), "Karargâh", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
	draw_line(x - Vector2(10, 10), x + Vector2(10, 10), Color(0.6, 0.05, 0.05), 4.0)
	draw_line(x - Vector2(10, -10), x + Vector2(10, -10), Color(0.6, 0.05, 0.05), 4.0)
	draw_string(f, x + Vector2(12, -8), "%d adım" % int(adv["steps"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
	var c := Vector2(size.x - 44, 44)
	draw_line(c + Vector2(0, 26), c - Vector2(0, 26), ink, 2.0)
	draw_line(c + Vector2(26, 0), c - Vector2(26, 0), ink, 1.0)
	draw_string(f, c - Vector2(5, 30), "K", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
