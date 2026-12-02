extends Node3D
## Sinematik ana menü: gün batımında orman ve harabe üzerinde süzülen kamera,
## müzik, Devam Et / Yeni Oyun / Ayarlar / Çıkış.

var cam: Camera3D
var world: World
var t := 0.0
var fade: ColorRect
var settings_box: PanelContainer
var music: AudioStreamPlayer
var loading: Label


func _ready() -> void:
	GameState.world = null
	GameState.player = null
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.18, 0.25, 0.45)
	sm.sky_horizon_color = Color(0.98, 0.58, 0.35)
	sm.ground_horizon_color = Color(0.5, 0.32, 0.22)
	sm.sun_angle_max = 25
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.55, 0.4)
	env.fog_density = 0.018
	env.glow_enabled = true
	env.glow_intensity = 0.8
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.18, -2.4, 0)
	sun.light_color = Color(1.0, 0.62, 0.38)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	world = World.new()
	add_child(world)
	world.generate()
	world.set_wind(1.2)
	cam = Camera3D.new()
	cam.fov = 60
	cam.far = 250
	add_child(cam)
	music = AudioStreamPlayer.new()
	music.stream = Sfx.music()
	music.volume_db = -6
	add_child(music)
	music.play()
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(GameState.settings["volume"]), 0.001)))
	_build_ui()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menushot="):
			for i in int(OS.get_environment("SHOTF") if OS.get_environment("SHOTF") != "" else "150"):
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(a.substr(11))
			get_tree().quit()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = GameUI.make_theme()
	layer.add_child(root)
	var grad := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.75))
	g.set_color(1, Color(0, 0, 0, 0.0))
	gt.gradient = g
	gt.fill_to = Vector2(1, 0)
	grad.texture = gt
	grad.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	grad.custom_minimum_size = Vector2(620, 0)
	grad.size = Vector2(620, 720)
	grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(grad)
	var v := VBoxContainer.new()
	v.position = Vector2(70, 90)
	v.add_theme_constant_override("separation", 14)
	root.add_child(v)
	var studio := Label.new()
	studio.name = "Studio"
	studio.text = "DAVİT BLACKSMİTH sunar"
	studio.add_theme_font_size_override("font_size", 26)
	studio.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
	studio.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	studio.add_theme_constant_override("outline_size", 6)
	v.add_child(studio)
	var title := Label.new()
	title.text = "GOLD HUNTER 3D"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	title.add_theme_color_override("font_outline_color", Color(0.25, 0.12, 0.0))
	title.add_theme_constant_override("outline_size", 14)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 5)
	v.add_child(title)
	var sub := Label.new()
	sub.text = "Kurgusal define avcılığı simülasyonu"
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
	v.add_child(sub)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 20)
	v.add_child(sp)
	if GameState.has_save():
		_btn(v, "Devam Et  (Sv %d · %d Akçe)" % [GameState.level(), GameState.money], func(): _start(false))
	_btn(v, "Yeni Oyun", func(): _start(true))
	_btn(v, "Ayarlar", func(): settings_box.visible = not settings_box.visible)
	if OS.get_name() != "Web":
		_btn(v, "Çıkış", func(): get_tree().quit())
	settings_box = PanelContainer.new()
	settings_box.position = Vector2(560, 120)
	settings_box.visible = false
	root.add_child(settings_box)
	var sv := VBoxContainer.new()
	settings_box.add_child(sv)
	var sl := SettingsPanel.new()
	sl.changed.connect(func():
		Engine.max_fps = int(GameState.settings["fps"])
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(GameState.settings["volume"]), 0.001))))
	sv.add_child(sl)
	var ver := Label.new()
	ver.text = "Sürüm 0.3.0 · Çevrimdışı · Otomatik kayıt"
	ver.add_theme_font_size_override("font_size", 14)
	ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	ver.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position = Vector2(20, -34)
	root.add_child(ver)
	loading = Label.new()
	loading.text = "Yükleniyor..."
	loading.add_theme_font_size_override("font_size", 30)
	loading.set_anchors_preset(Control.PRESET_CENTER)
	loading.visible = false
	root.add_child(loading)
	fade = ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)
	# Açılış: siyah ekranda DAVİT BLACKSMİTH yazısı, sonra menüye geçiş
	var intro := Label.new()
	intro.text = "DAVİT BLACKSMİTH"
	intro.add_theme_font_size_override("font_size", 64)
	intro.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	intro.add_theme_color_override("font_outline_color", Color(0.25, 0.12, 0.0))
	intro.add_theme_constant_override("outline_size", 12)
	intro.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	intro.modulate.a = 0.0
	intro.name = "Intro"
	root.add_child(intro)
	var tw := create_tween()
	tw.tween_property(intro, "modulate:a", 1.0, 0.8)
	tw.tween_interval(1.4)
	tw.tween_property(intro, "modulate:a", 0.0, 0.6)
	tw.tween_property(fade, "color:a", 0.0, 1.4)


func _btn(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(420, 66)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _start(new_game: bool) -> void:
	if new_game:
		GameState.reset_game()
	loading.visible = true
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.6)
	tw.parallel().tween_property(music, "volume_db", -40.0, 0.6)
	tw.tween_callback(func(): get_tree().change_scene_to_file("res://scenes/main.tscn"))


func _process(delta: float) -> void:
	t += delta
	var c := Vector3(World.RUIN_CENTER.x, 0, World.RUIN_CENTER.y)
	var a := 2.2 + t * 0.05
	var r := 9.5 + sin(t * 0.1) * 0.8
	var p := c + Vector3(cos(a) * r, 0, sin(a) * r)
	p.y = world.height_at(p.x, p.z) + 4.5 + sin(t * 0.15) * 1.0
	cam.global_position = p
	cam.look_at(c + Vector3(0, world.height_at(c.x, c.z) + 1.5, 0))
