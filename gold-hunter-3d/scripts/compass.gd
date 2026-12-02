class_name Compass
extends Control
## Üst pusula şeridi (K, KD, D, GD, G, GB, B, KB).

const LABELS := ["K", "KD", "D", "GD", "G", "GB", "B", "KB"]
var player: Player


func _ready() -> void:
	custom_minimum_size = Vector2(360, 34)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func heading_deg() -> float:
	# yaw=0 → -Z (kuzey). Saat yönünde artan pusula açısı.
	return fposmod(rad_to_deg(-player.yaw), 360.0)


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	var h := heading_deg()
	var px_per_deg := size.x / 120.0
	var font := get_theme_default_font()
	for i in 24:
		var a := i * 15.0
		var d := wrapf(a - h, -180.0, 180.0)
		if absf(d) > 60.0:
			continue
		var x := size.x * 0.5 + d * px_per_deg
		if i % 3 == 0:
			var lbl: String = LABELS[i / 3]
			var col := Color(1, 0.4, 0.3) if lbl == "K" else Color.WHITE
			draw_string(font, Vector2(x - 8, 24), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
		else:
			draw_line(Vector2(x, 4), Vector2(x, 12), Color(1, 1, 1, 0.6), 2)
	draw_line(Vector2(size.x * 0.5, 0), Vector2(size.x * 0.5, size.y), Color(1, 0.8, 0.3), 2)
	draw_string(font, Vector2(size.x - 44, 24), "%d°" % int(h), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.85, 0.4))
