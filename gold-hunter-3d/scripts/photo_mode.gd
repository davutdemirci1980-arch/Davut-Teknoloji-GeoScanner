class_name PhotoMode
extends Control
## Fotoğraf modu: oyun arayüzü gizlenir, serbest yörünge kamerası (sürükle: döndür, butonlar: yakınlaş/yükseklik),
## renk filtreleri (Environment ayarları), vinyet (2D gölgelendirici), fotoğraf PNG olarak kaydedilir.
## Not: GL Compatibility oluşturucusunda alan derinliği (DOF) desteklenmediği için sunulmaz.

const FILTERS := ["Normal", "Sepya", "Siyah-Beyaz", "Sıcak", "Soğuk", "Canlı"]

var main
var cam: Camera3D
var panel: VBoxContainer
var vignette: ColorRect
var yaw := 0.6
var pitch := -0.25
var dist := 5.0
var height := 1.2
var filter := 0
var vig := 0.35
var dragging := false
var hidden_nodes: Array = []
var last_path := ""
var _env_backup := {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float strength = 0.35;
void fragment() {
	float d = distance(UV, vec2(0.5));
	COLOR = vec4(0.0, 0.0, 0.0, smoothstep(0.35, 0.85, d) * strength * 1.6);
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	vignette.material = m
	add_child(vignette)
	panel = VBoxContainer.new()
	panel.position = Vector2(12, 12)
	add_child(panel)


func _b(p: Control, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 48)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	p.add_child(b)
	return b


func _fill() -> void:
	for c in panel.get_children():
		c.queue_free()
	var r1 := HBoxContainer.new()
	panel.add_child(r1)
	_b(r1, "Fotoğraf Çek", func(): take())
	_b(r1, "Arayüzü gizle", func(): panel.visible = false)
	_b(r1, "Çık", func(): exit())
	var r2 := HBoxContainer.new()
	panel.add_child(r2)
	_b(r2, "Filtre: " + FILTERS[filter], func():
		filter = (filter + 1) % FILTERS.size()
		_apply_filter()
		_fill())
	_b(r2, "Vinyet %d%%" % int(vig * 100), func():
		vig = fmod(vig + 0.35, 1.05)
		(vignette.material as ShaderMaterial).set_shader_parameter("strength", vig)
		_fill())
	_b(r2, "Karakter: %s" % ("açık" if main.player.hero.visible else "kapalı"), func():
		main.player.hero.visible = not main.player.hero.visible
		_fill())
	var r3 := HBoxContainer.new()
	panel.add_child(r3)
	_b(r3, "Yakın +", func(): dist = maxf(1.5, dist * 0.85))
	_b(r3, "Uzak −", func(): dist = minf(25.0, dist * 1.18))
	_b(r3, "Yukarı", func(): height = minf(12.0, height + 0.5))
	_b(r3, "Aşağı", func(): height = maxf(0.2, height - 0.5))
	var l := Label.new()
	l.text = "Ekranı sürükleyerek kamerayı döndür. Gizli arayüzü geri getirmek için ekrana çift dokun."
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	panel.add_child(l)
	if last_path != "":
		var l2 := Label.new()
		l2.text = "Kaydedildi: " + last_path
		l2.add_theme_font_size_override("font_size", 13)
		panel.add_child(l2)


func enter() -> void:
	if main.vehicles.flying or main.scanning != null:
		main.ui.toast("Uçuş/tarama sırasında fotoğraf modu açılamaz.")
		return
	main.ui.close_all()
	hidden_nodes.clear()
	for c in main.ui.root.get_children():
		if c != self and c.visible:
			c.visible = false
			hidden_nodes.append(c)
	var env: Environment = main.env
	_env_backup = {"adj": env.adjustment_enabled, "sat": env.adjustment_saturation, "con": env.adjustment_contrast,
		"bri": env.adjustment_brightness, "cc": env.adjustment_color_correction}
	cam = Camera3D.new()
	cam.fov = 60
	main.add_child(cam)
	cam.current = true
	yaw = main.player.yaw + PI
	main.player.frozen = true
	main.player.hero.visible = true
	main.player.detector.visible = false
	visible = true
	panel.visible = true
	_apply_filter()
	(vignette.material as ShaderMaterial).set_shader_parameter("strength", vig)
	_fill()
	_update_cam()


func exit() -> void:
	visible = false
	for c in hidden_nodes:
		if is_instance_valid(c):
			c.visible = true
	hidden_nodes.clear()
	var env: Environment = main.env
	if not _env_backup.is_empty():
		env.adjustment_enabled = _env_backup["adj"]
		env.adjustment_saturation = _env_backup["sat"]
		env.adjustment_contrast = _env_backup["con"]
		env.adjustment_brightness = _env_backup["bri"]
		env.adjustment_color_correction = _env_backup["cc"]
	if cam != null:
		cam.queue_free()
		cam = null
	main.player.frozen = false
	main.player.cam.current = true
	main.player.hero.visible = main.player.third_person
	main.player.detector.visible = not main.player.third_person and not main.player.underground


func _apply_filter() -> void:
	var env: Environment = main.env
	env.adjustment_enabled = filter != 0
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.0
	env.adjustment_brightness = 1.0
	env.adjustment_color_correction = null
	var g := Gradient.new()
	match filter:
		1:
			env.adjustment_saturation = 0.0
			g.set_color(0, Color(0.12, 0.07, 0.03))
			g.set_color(1, Color(1.0, 0.9, 0.7))
		2:
			env.adjustment_saturation = 0.0
			env.adjustment_contrast = 1.15
		3:
			g.set_color(0, Color(0.08, 0.03, 0.0))
			g.set_color(1, Color(1.0, 0.92, 0.8))
		4:
			g.set_color(0, Color(0.0, 0.03, 0.1))
			g.set_color(1, Color(0.85, 0.95, 1.0))
		5:
			env.adjustment_saturation = 1.45
			env.adjustment_contrast = 1.1
	if filter in [1, 3, 4]:
		var t := GradientTexture1D.new()
		t.gradient = g
		env.adjustment_color_correction = t


func _update_cam() -> void:
	if cam == null:
		return
	var c: Vector3 = main.player.global_position + Vector3(0, height, 0)
	cam.global_position = c + Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.look_at(c, Vector3.UP)


func _process(_d: float) -> void:
	if visible:
		_update_cam()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		dragging = e.pressed
		if e.pressed and (e is InputEventMouseButton and e.double_click or e is InputEventScreenTouch and e.double_tap):
			panel.visible = true
		if e is InputEventMouseButton and e.pressed:
			if e.button_index == MOUSE_BUTTON_WHEEL_UP:
				dist = maxf(1.5, dist * 0.9)
			elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				dist = minf(25.0, dist * 1.1)
		accept_event()
	elif e is InputEventScreenDrag or (e is InputEventMouseMotion and dragging):
		yaw -= e.relative.x * 0.008
		pitch = clampf(pitch + e.relative.y * 0.006, -1.4, 0.3)
		accept_event()


## Fotoğraf: arayüz paneli bir kare gizlenir, görüntü PNG olarak kaydedilir
func take() -> String:
	var pv := panel.visible
	panel.visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	panel.visible = pv
	if img == null:
		main.ui.toast("Görüntü alınamadı.")
		return ""
	DirAccess.make_dir_recursive_absolute("user://fotograflar")
	var path := "user://fotograflar/foto_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	var err := img.save_png(path)
	if err != OK:
		main.ui.toast("Fotoğraf kaydedilemedi.")
		return ""
	GameState.stats["photos"] = int(GameState.stats.get("photos", 0)) + 1
	last_path = ProjectSettings.globalize_path(path)
	main.play_chime()
	_fill()
	return path
