class_name Joystick
extends Control
## Yüzen sanal joystick çizimi (girdi ui.gd içinde işlenir).

const R := 85.0
var scale_r := 1.0
var active := false
var center := Vector2(150, 560)
var knob := Vector2.ZERO
var rest := Vector2(150, 560)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func set_rest(p: Vector2) -> void:
	rest = p
	if not active:
		center = p
	queue_redraw()


func value() -> Vector2:
	return knob / (R * scale_r) if active else Vector2.ZERO


func begin(p: Vector2) -> void:
	active = true
	center = p
	knob = Vector2.ZERO
	queue_redraw()


func move(p: Vector2) -> void:
	knob = (p - center).limit_length(R * scale_r)
	queue_redraw()


func finish() -> void:
	active = false
	knob = Vector2.ZERO
	center = rest
	queue_redraw()


func _draw() -> void:
	draw_circle(center, R * scale_r, Color(0, 0, 0, 0.28))
	draw_arc(center, R * scale_r, 0, TAU, 48, Color(1, 1, 1, 0.45), 3.0, true)
	draw_circle(center + knob, 36 * scale_r, Color(1, 1, 1, 0.55 if active else 0.35))
