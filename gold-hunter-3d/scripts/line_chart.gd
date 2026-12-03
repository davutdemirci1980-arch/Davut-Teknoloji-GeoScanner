class_name LineChart
extends Control
## Basit çizgi grafik: birden çok seri, eksen ölçeği, son değer etiketi (gelir/gider/değer, fiyat endeksi)

var series: Array = []      # [{name, color, values: Array[float]}]
var title := ""


func set_series(t: String, s: Array) -> void:
	title = t
	series = s
	queue_redraw()


func point_count() -> int:
	var n := 0
	for s in series:
		n = maxi(n, s["values"].size())
	return n


func _draw() -> void:
	var r := Rect2(Vector2(48, 22), size - Vector2(60, 40))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.08, 0.9))
	draw_rect(r, Color(1, 1, 1, 0.15), false, 1.0)
	var font := get_theme_default_font()
	draw_string(font, Vector2(8, 16), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.85, 0.4))
	var mn := INF
	var mx := -INF
	for s in series:
		for v in s["values"]:
			mn = minf(mn, float(v))
			mx = maxf(mx, float(v))
	if mn == INF:
		draw_string(font, r.position + Vector2(10, r.size.y * 0.5), "Henüz veri yok — gün geçtikçe dolar", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.7, 0.7, 0.7))
		return
	if mx - mn < 0.0001:
		mx += 1.0
		mn -= 1.0
	draw_string(font, Vector2(2, r.position.y + 10), _fmt(mx), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.7, 0.7))
	draw_string(font, Vector2(2, r.end.y), _fmt(mn), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.7, 0.7))
	var lx := r.end.x - 4
	var ly := r.position.y + 12
	for s in series:
		var vals: Array = s["values"]
		var pts := PackedVector2Array()
		for i in vals.size():
			var x := r.position.x + r.size.x * (float(i) / maxf(vals.size() - 1, 1))
			var y := r.end.y - r.size.y * ((float(vals[i]) - mn) / (mx - mn))
			pts.append(Vector2(x, y))
		if pts.size() >= 2:
			draw_polyline(pts, s["color"], 2.0, true)
		elif pts.size() == 1:
			draw_circle(pts[0], 3, s["color"])
		draw_string(font, Vector2(r.position.x + 6, ly), "%s: %s" % [s["name"], _fmt(vals[-1]) if not vals.is_empty() else "-"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, s["color"])
		ly += 14


func _fmt(v) -> String:
	var f := float(v)
	if absf(f) >= 10000:
		return "%.1fB" % (f / 1000.0)
	if absf(f) < 10 and f != int(f):
		return "%.2f" % f
	return str(int(f))
