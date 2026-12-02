class_name DeviceScreen
extends Control
## Cihaza özel animasyonlu ekran. Tüm değerler oyun dünyasındaki sanal hedeflerden hesaplanır:
## VLF → VDI ibresi + sinyal geçmişi, PI → darbe sönüm eğrisi, GPR → dikey radar kesiti (B-scan).

var main
var mode := "auto"          # auto (takılı dedektör) / gpr
var history := PackedFloat32Array()
var gpr_img: Image
var gpr_tex: ImageTexture
var gpr_info := ""
var grad3 := Vector3.ZERO
var t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	history.resize(120)
	history.fill(0.0)


func _process(delta: float) -> void:
	if main == null or not is_visible_in_tree():
		return
	t += delta
	history.remove_at(0)
	history.append(main.cur_signal)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.02, 0.06, 0.04, 0.95))
	draw_rect(r, Color(0.3, 0.9, 0.5, 0.6), false, 2.0)
	var f := get_theme_default_font()
	if main == null:
		return
	if mode == "gpr":
		_draw_gpr(f)
		return
	if GameState.battery <= 0.0:
		draw_string(f, Vector2(12, size.y * 0.55), "BATARYA BİTTİ", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 0.3, 0.2))
		return
	if GameState.is_pi():
		_draw_pi(f)
	else:
		_draw_vlf(f)


func _grid() -> void:
	for i in range(1, 6):
		var x := size.x * i / 6.0
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.2, 0.5, 0.3, 0.25))
	for i in range(1, 4):
		var y := size.y * i / 4.0
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.2, 0.5, 0.3, 0.25))


func _draw_vlf(f: Font) -> void:
	_grid()
	# sinyal geçmişi (osiloskop)
	var pts := PackedVector2Array()
	var w := size.x * 0.62
	for i in history.size():
		pts.append(Vector2(w * i / float(history.size() - 1), size.y - 6 - history[i] * (size.y - 14)))
	draw_polyline(pts, Color(0.3, 1.0, 0.5), 2.0)
	# VDI ibresi
	var c := Vector2(size.x * 0.82, size.y * 0.88)
	var rad := minf(size.x * 0.16, size.y * 0.75)
	draw_arc(c, rad, PI, TAU, 32, Color(0.4, 0.9, 0.6), 2.0)
	for zone in [[-10, 25, Color(0.6, 0.3, 0.2)], [25, 56, Color(0.7, 0.7, 0.7)], [56, 76, Color(1.0, 0.8, 0.2)], [76, 95, Color(0.75, 0.8, 1.0)]]:
		var a0: float = PI + PI * (zone[0] + 10) / 105.0
		var a1: float = PI + PI * (zone[1] + 10) / 105.0
		draw_arc(c, rad - 5, a0, a1, 8, zone[2], 6.0)
	var vdi: float = main.cur_vdi if main.cur_signal > 0.08 else -10.0
	var a := PI + PI * clampf(vdi + 10.0, 0.0, 105.0) / 105.0
	draw_line(c, c + Vector2(cos(a), sin(a)) * (rad - 2), Color(1, 0.3, 0.2), 3.0)
	draw_string(f, Vector2(c.x - 30, c.y - rad - 4), "VDI %s" % (str(int(vdi)) if vdi > -10 else "--"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.8, 1, 0.8))
	var d: Dictionary = GameState.det()
	draw_string(f, Vector2(6, 15), "%s · VLF · Hass %.1f%s" % [d["name"], GameState.sensitivity, " · DEMİR ELEME" if GameState.iron_filter else ""],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 1, 0.8))


func _draw_pi(f: Font) -> void:
	_grid()
	# Darbe sönüm eğrisi: metal varsa geç zamanlı kuyruk yükselir (sinyal gücüyle orantılı)
	var s: float = main.cur_signal
	var pts := PackedVector2Array()
	var phase := fmod(t * 3.0, 1.0)
	for i in 80:
		var x := i / 79.0
		var decay := exp(-x * 9.0) + s * 0.6 * exp(-x * 2.2)
		var y := size.y - 8 - decay * (size.y - 20) * 0.9
		pts.append(Vector2(8 + x * (size.x * 0.7), y))
	draw_polyline(pts, Color(0.4, 0.8, 1.0), 2.0)
	draw_line(Vector2(8 + phase * size.x * 0.7, 4), Vector2(8 + phase * size.x * 0.7, size.y - 4), Color(0.4, 0.8, 1.0, 0.3), 1.0)
	var bx := size.x * 0.78
	draw_rect(Rect2(bx, 20, 24, size.y - 30), Color(0.1, 0.2, 0.25))
	draw_rect(Rect2(bx, 20 + (size.y - 30) * (1.0 - s), 24, (size.y - 30) * s), Color(0.4, 0.8, 1.0))
	draw_string(f, Vector2(6, 15), "PulseMax PI · ayrım yok · mineral bağışık", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 0.9, 1))
	draw_string(f, Vector2(bx - 6, size.y - 2), "%d%%" % int(s * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)


## Radar kesiti: oyuncunun baktığı yönde 12 m × 4 m dikey düzlemde volume_value örnekleri
func scan_gpr() -> void:
	var w: World = main.world
	var pl: Player = main.player
	var fwd := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
	var start := pl.global_position + fwd * 0.5
	var cols := 60
	var rows := 32
	gpr_img = Image.create(cols, rows, false, Image.FORMAT_RGB8)
	var strongest := 0.0
	var at := Vector2.ZERO
	for cx in cols:
		var p := start + fwd * (12.0 * cx / float(cols - 1))
		var gy := w.height_at(p.x, p.z)
		for ry in rows:
			var depth := 4.0 * (ry + 0.5) / rows
			var v := w.volume_value(Vector3(p.x, gy - depth, p.z))
			# radar görünümü: katman yansımaları + anomali
			var layer_line := 0.12 if absf(depth - 0.7) < 0.07 or absf(depth - 1.6) < 0.07 else 0.0
			var g := clampf(0.15 + layer_line + absf(v) * 0.85, 0.0, 1.0)
			var col := Color(g, g, g * 0.9)
			if v > 0.25:
				col = Color(1.0, 0.85 - v * 0.5, 0.2)
			elif v < -0.25:
				col = Color(0.2, 0.5, 1.0) * (0.5 - v * 0.5)
			gpr_img.set_pixel(cx, ry, col)
			if absf(v) > absf(strongest):
				strongest = v
				at = Vector2(12.0 * cx / float(cols - 1) + 0.5, depth)
	gpr_tex = ImageTexture.create_from_image(gpr_img)
	if absf(strongest) < 0.25:
		gpr_info = "Belirgin yansıma yok."
	else:
		gpr_info = "%s: %.1f m ileride, %.1f m derinlikte (genlik %.2f)" % [
			"Metal yansıması" if strongest > 0 else "Boşluk yansıması", at.x, at.y, strongest]
	# Üç eksenli gradyometre (merkezi farklar, 0.8 m derinlikte)
	var c: Vector3 = main.coil_pos() - Vector3(0, 0.8, 0)
	var e := 0.25
	grad3 = Vector3(
		(w.volume_value(c + Vector3(e, 0, 0)) - w.volume_value(c - Vector3(e, 0, 0))) / (2 * e),
		(w.volume_value(c + Vector3(0, e, 0)) - w.volume_value(c - Vector3(0, e, 0))) / (2 * e),
		(w.volume_value(c + Vector3(0, 0, e)) - w.volume_value(c - Vector3(0, 0, e))) / (2 * e))
	mode = "gpr"


func _draw_gpr(f: Font) -> void:
	if gpr_tex == null:
		return
	var area := Rect2(Vector2(40, 18), size - Vector2(48, 26))
	draw_texture_rect(gpr_tex, area, false)
	for i in 5:
		var y := area.position.y + area.size.y * i / 4.0
		draw_string(f, Vector2(2, y + 5), "%dm" % i, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.8, 1, 0.8))
	draw_string(f, Vector2(44, 14), "GPR kesiti · ileri 12 m · derinlik 4 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 1, 0.8))
