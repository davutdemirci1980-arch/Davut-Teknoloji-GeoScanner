class_name SeaHud
extends Control
## Deniz bölgesi arayüzü: oksijen/derinlik/çanta, dalış düğmeleri, tekne + sonar ekranı,
## ROV kumandası, deniz tabanı 3D haritası ve su altı ekran efekti.

var main
var sea: Sea
var info: Label
var o2bar: ProgressBar
var rows: VBoxContainer
var sonar_rect: TextureRect
var overlay: ColorRect
var map_view: SeabedMap
var _mode := ""
var _t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float depth = 0.0;
uniform float t = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV + vec2(sin(SCREEN_UV.y * 40.0 + t * 2.0), cos(SCREEN_UV.x * 30.0 + t * 1.7)) * 0.0025;
	vec3 c = texture(screen_tex, uv).rgb;
	float k = exp(-depth / 12.0);
	c *= mix(vec3(0.35, 0.75, 0.85), vec3(0.8, 0.95, 1.0), k);
	float caustic = pow(abs(sin(uv.x * 55.0 + t) * sin(uv.y * 47.0 - t * 1.3)), 6.0) * 0.12 * k;
	float vig = smoothstep(0.9, 0.3, distance(SCREEN_UV, vec2(0.5)));
	COLOR = vec4(c * mix(0.55, 1.0, vig) + caustic, 1.0);
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	overlay.material = m
	overlay.visible = false
	add_child(overlay)
	var top := VBoxContainer.new()
	top.position = Vector2(12, 340)
	add_child(top)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 17)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 5)
	top.add_child(info)
	o2bar = ProgressBar.new()
	o2bar.custom_minimum_size = Vector2(300, 16)
	o2bar.show_percentage = false
	top.add_child(o2bar)
	rows = VBoxContainer.new()
	top.add_child(rows)
	sonar_rect = TextureRect.new()
	sonar_rect.position = Vector2(486, 88)
	sonar_rect.size = Vector2(300, 160)
	sonar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sonar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sonar_rect.visible = false
	add_child(sonar_rect)
	map_view = SeabedMap.new()
	map_view.visible = false
	add_child(map_view)


func _b(p: Control, t: String, cb: Callable, hold := false) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 52)
	b.focus_mode = Control.FOCUS_NONE
	if hold:
		b.button_down.connect(cb.bind(true))
		b.button_up.connect(cb.bind(false))
	else:
		b.pressed.connect(cb)
	p.add_child(b)
	return b


func _swim(dir: float, down: bool) -> void:
	main.player.swim_v = dir if down else 0.0


func _rebuild(mode: String) -> void:
	_mode = mode
	for c in rows.get_children():
		c.queue_free()
	var h := HBoxContainer.new()
	rows.add_child(h)
	match mode:
		"swim":
			_b(h, "▲ Yüksel", func(d): _swim(1.0, d), true)
			_b(h, "▼ Dal", func(d): _swim(-1.0, d), true)
			_b(h, "El Sonarı", func(): _ping())
		"boat":
			_b(h, "Sonar: %s" % ("AÇIK" if sea.sonar_on else "kapalı"), func():
				sea.sonar_on = not sea.sonar_on
				_rebuild("boat"))
			_b(h, "Deniz Haritası", func(): open_map())
			if GameState.has_eq("rov"):
				_b(h, "ROV İndir", func(): main.ui.toast(sea.launch_rov()))
		"rov":
			_b(h, "▲", func(d): _swim(1.0, d), true)
			_b(h, "▼", func(d): _swim(-1.0, d), true)
			_b(h, "ROV Geri Çağır", func(): sea.recall_rov())


func _ping() -> void:
	var r := sea.hand_sonar(main.player.global_position)
	if r.is_empty():
		main.ui.toast("El sonarı: 18 m içinde yankı yok.")
		return
	var parts := PackedStringArray()
	for e in r:
		parts.append("%.0f m, saat %d yönü" % [e[0], 12 if e[1] == 0 else e[1]])
	main.ui.toast("Sonar yankısı: " + " · ".join(parts), 5.0)


func open_map() -> void:
	map_view.open(sea)


func _process(delta: float) -> void:
	if sea == null or not visible:
		return
	_t += delta
	var mode := "rov" if sea.rov_on else ("boat" if sea.driving else "swim")
	if mode != _mode:
		_rebuild(mode)
	var pl: Player = main.player
	var d := sea.diver_depth() if not sea.driving else 0.0
	o2bar.max_value = sea.max_oxygen()
	o2bar.value = sea.oxygen
	o2bar.visible = not sea.driving
	match mode:
		"swim":
			info.text = "DENİZ · Derinlik %.1f m · Oksijen %d sn · Çanta %d/4 · Balon %d" % [d, int(sea.oxygen), sea.bag.size(), GameState.liftbags]
		"boat":
			info.text = "TEKNE · Hız %.1f · Taban %.1f m · Haritalanan %%%d · Sonar teması %d" % [absf(sea.boat_speed), sea.depth_at(sea.boat_lp), int(sea.revealed_ratio() * 100), sea.sonar_contacts().size()]
		"rov":
			var rp := sea.rov.global_position if sea.rov != null else Vector3.ZERO
			info.text = "ROV · Derinlik %.1f m · Batarya %%%d · Kablo %d/%d m" % [-rp.y, int(sea.rov_battery), int(Sea.local(rp).distance_to(sea.boat_lp)), int(Sea.ROV_TETHER)]
	sonar_rect.visible = mode == "boat" and sea.sonar_on
	if sonar_rect.visible and fmod(_t, 0.25) < delta:
		sonar_rect.texture = ImageTexture.create_from_image(sea.sonar_img)
	var cd: float = main.atmo.underwater
	overlay.visible = cd >= 0.0
	if overlay.visible:
		(overlay.material as ShaderMaterial).set_shader_parameter("depth", cd)
		(overlay.material as ShaderMaterial).set_shader_parameter("t", _t)
