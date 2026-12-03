class_name Atmosphere
extends Node
## Dinamik gece-gündüz döngüsü, hava durumu (açık / rüzgârlı / sisli / yağmurlu),
## çevre sesleri, grafik kalite ön ayarları, FPS sınırı ve dinamik çözünürlük.

const DAY_SECONDS := 960.0      # tam gün = 16 dakika
const WEATHERS := {
	"acik": {"name": "Açık", "fog": 0.008, "wind": 0.8, "rain": 0.0},
	"ruzgar": {"name": "Rüzgârlı", "fog": 0.010, "wind": 2.2, "rain": 0.0},
	"sis": {"name": "Sisli", "fog": 0.05, "wind": 0.4, "rain": 0.0},
	"yagmur": {"name": "Yağmurlu", "fog": 0.022, "wind": 1.6, "rain": 1.0},
	"firtina": {"name": "Fırtına", "fog": 0.03, "wind": 2.6, "rain": 1.0, "storm": true},
	"kar": {"name": "Karlı", "fog": 0.02, "wind": 0.9, "rain": 0.0, "snow": 1.0},
	"tipi": {"name": "Tipi", "fog": 0.065, "wind": 2.9, "rain": 0.0, "snow": 1.0},
	"kum": {"name": "Kum Fırtınası", "fog": 0.075, "wind": 3.0, "rain": 0.0, "sand": 1.0},
}
const QUALITY_NAMES := ["Düşük", "Orta", "Yüksek", "Ultra"]

var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var world: World
var player: Player
var rain: CPUParticles3D
var wind_snd: AudioStreamPlayer
var rain_snd: AudioStreamPlayer
var river_snd: AudioStreamPlayer
var night_snd: AudioStreamPlayer
var in_cave := false
var weather_timer := 0.0
var cur_fog := 0.01
var weather_picker := Callable()   # yaşayan dünya mevsime göre seçer
var fog_tint := Color(0, 0, 0, 0)    # kum/tipi sis rengi (a = karışım)
var underwater := -1.0      # kamera su altındaysa derinlik (m), değilse -1
var turbidity := 0.0
var cur_wind := 1.0
var cur_rain := 0.0
var base_scale := 1.0
var res_scale := 1.0
var _fps_acc := 0.0
var _fps_n := 0
var auto_time := true
var lightning: DirectionalLight3D
var thunder_snd: AudioStreamPlayer
var strikes := 0
var _strike_cd := 6.0


func setup(e: Environment, s: DirectionalLight3D, sm: ProceduralSkyMaterial, w: World, p: Player) -> void:
	env = e
	sun = s
	sky_mat = sm
	world = w
	player = p
	rain = CPUParticles3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.015, 0.45)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.75, 0.8, 0.9, 0.45)
	rm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	qm.material = rm
	rain.mesh = qm
	rain.amount = 1200
	rain.lifetime = 1.0
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(14, 0.5, 14)
	rain.direction = Vector3(0.1, -1, 0)
	rain.spread = 3
	rain.initial_velocity_min = 14
	rain.initial_velocity_max = 17
	rain.gravity = Vector3(0, -9.8, 0)
	rain.local_coords = false
	rain.emitting = false
	p.add_child(rain)
	rain.position = Vector3(0, 10, -3)
	wind_snd = _loop(Sfx.wind(), -12)
	rain_snd = _loop(Sfx.rain(), -80)
	lightning = DirectionalLight3D.new()
	lightning.light_color = Color(0.8, 0.85, 1.0)
	lightning.light_energy = 0.0
	lightning.rotation = Vector3(-1.1, 0.7, 0)
	lightning.visible = false
	add_child(lightning)
	thunder_snd = AudioStreamPlayer.new()
	thunder_snd.stream = Sfx.thunder()
	add_child(thunder_snd)
	river_snd = _loop(Sfx.river(), -80)
	night_snd = _loop(Sfx.crickets(), -80)
	_apply_time(true)
	_apply_weather_targets()
	cur_fog = WEATHERS[GameState.weather]["fog"]
	cur_wind = WEATHERS[GameState.weather]["wind"]
	cur_rain = WEATHERS[GameState.weather]["rain"]
	weather_timer = randf_range(150, 300)
	apply_settings()


func _loop(s: AudioStream, db: float) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = s
	a.volume_db = db
	add_child(a)
	a.play()
	return a


func is_night() -> bool:
	var t := GameState.time_of_day
	return t < 5.5 or t > 19.5

func time_text() -> String:
	var t := GameState.time_of_day
	return "%02d:%02d" % [int(t), int(fmod(t, 1.0) * 60.0)]

func weather_name() -> String:
	return WEATHERS[GameState.weather]["name"]


## Yıldırım: ışık çakması + gecikmeli gök gürültüsü
func strike() -> void:
	strikes += 1
	lightning.visible = true
	var tw := create_tween()
	tw.tween_property(lightning, "light_energy", 4.0, 0.05)
	tw.tween_property(lightning, "light_energy", 0.4, 0.08)
	tw.tween_property(lightning, "light_energy", 3.0, 0.05)
	tw.tween_property(lightning, "light_energy", 0.0, 0.35)
	tw.tween_callback(func(): lightning.visible = false)
	get_tree().create_timer(randf_range(0.3, 1.6)).timeout.connect(func():
		if not in_cave:
			thunder_snd.play())


func set_weather(w: String) -> void:
	GameState.weather = w
	_apply_weather_targets()

func _apply_weather_targets() -> void:
	rain.emitting = WEATHERS[GameState.weather]["rain"] > 0.0 and not in_cave


func _process(delta: float) -> void:
	if auto_time:
		GameState.time_of_day = fmod(GameState.time_of_day + delta * 24.0 / DAY_SECONDS, 24.0)
	weather_timer -= delta
	if weather_timer <= 0.0:
		weather_timer = randf_range(180, 360)
		if weather_picker.is_valid():
			set_weather(weather_picker.call())
		else:
			var keys := ["acik", "ruzgar", "sis", "yagmur", "firtina"]
			set_weather(keys[randi() % keys.size()])
	var wd: Dictionary = WEATHERS[GameState.weather]
	var k := clampf(delta * 0.3, 0.0, 1.0)
	cur_fog = lerpf(cur_fog, wd["fog"], k)
	cur_wind = lerpf(cur_wind, wd["wind"], k)
	cur_rain = lerpf(cur_rain, wd["rain"], k)
	_apply_time(false)
	if not in_cave and wd.get("storm", false) and cur_rain > 0.6:
		_strike_cd -= delta
		if _strike_cd <= 0.0:
			_strike_cd = randf_range(5.0, 14.0)
			strike()
	world.set_wind(cur_wind)
	player.set_night(is_night())
	# Sesler
	var vol: float = GameState.settings["volume"]
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(vol, 0.001)))
	if in_cave:
		wind_snd.volume_db = -80
		rain_snd.volume_db = -80
		river_snd.volume_db = -80
		night_snd.volume_db = -80
	else:
		wind_snd.volume_db = linear_to_db(clampf(0.12 + cur_wind * 0.18, 0.01, 1.0))
		rain_snd.volume_db = linear_to_db(maxf(cur_rain * 0.6, 0.0001))
		var pp := player.global_position
		var rd := World.river_dist(pp.x, pp.z)
		river_snd.volume_db = linear_to_db(clampf(1.0 - rd / 18.0, 0.0001, 1.0) * 0.5)
		night_snd.volume_db = linear_to_db(0.25 if is_night() and cur_rain < 0.3 else 0.0001)
	_dynamic_resolution(delta)


func _apply_time(_force: bool) -> void:
	if in_cave:
		return
	var t := GameState.time_of_day
	var ang := (t - 6.0) / 12.0 * PI       # 6:00 doğuş, 18:00 batış
	var elev := sin(ang)
	sun.rotation = Vector3(-maxf(elev, 0.05) * 1.25 - 0.05, -0.6 + (t - 12.0) * 0.12, 0)
	var day := smoothstep(-0.12, 0.25, elev)
	var golden := clampf(1.0 - absf(elev) * 3.0, 0.0, 1.0) * day
	var dim := 1.0 - cur_rain * 0.45 - clampf(cur_fog * 6.0, 0.0, 0.3)
	sun.light_energy = day * 1.3 * dim
	sun.light_color = Color(1.0, 0.95, 0.85).lerp(Color(1.0, 0.6, 0.35), golden)
	sun.visible = day > 0.02
	var night_top := Color(0.02, 0.03, 0.08)
	var day_top := Color(0.30, 0.50, 0.80).lerp(Color(0.45, 0.48, 0.52), cur_rain)
	sky_mat.sky_top_color = night_top.lerp(day_top, day)
	var hz := Color(0.72, 0.78, 0.82).lerp(Color(0.95, 0.6, 0.4), golden)
	sky_mat.sky_horizon_color = Color(0.05, 0.06, 0.12).lerp(hz, day)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color.darkened(0.3)
	sky_mat.sky_energy_multiplier = 0.25 + day * 0.85
	env.ambient_light_energy = 0.12 + day * 0.65
	env.fog_density = cur_fog
	env.fog_light_color = Color(0.06, 0.07, 0.12).lerp(Color(0.62, 0.68, 0.72).lerp(Color(0.85, 0.6, 0.45), golden * 0.5), day)
	if fog_tint.a > 0.0:
		env.fog_light_color = env.fog_light_color.lerp(Color(fog_tint.r, fog_tint.g, fog_tint.b) * (0.25 + 0.75 * day), fog_tint.a)
	if underwater >= 0.0:
		# su altı: ışık derinlikle üstel söner (kırmızı önce kaybolur), yoğun mavi-yeşil sis, bulanıklık artırır
		var k := exp(-underwater / 14.0)
		sun.light_energy *= exp(-underwater / 9.0)
		sun.light_color = Color(0.55, 0.85, 1.0)
		env.ambient_light_energy = (0.1 + day * 0.5) * (0.3 + 0.7 * k)
		env.fog_density = 0.045 + underwater * 0.003 + turbidity * 0.09
		env.fog_light_color = Color(0.02, 0.12, 0.16).lerp(Color(0.1, 0.42, 0.5), k * day)


func set_cave(v: bool) -> void:
	in_cave = v
	rain.emitting = not v and WEATHERS[GameState.weather]["rain"] > 0.0
	if v:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.BLACK
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.35, 0.3, 0.25)
		env.ambient_light_energy = 0.12
		env.fog_light_color = Color(0.05, 0.04, 0.03)
		env.fog_density = 0.04
		sun.visible = false
	else:
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_apply_time(true)


# --- Grafik ayarları ---
func apply_settings() -> void:
	var q: int = GameState.settings["quality"]
	var vp := get_viewport()
	Engine.max_fps = int(GameState.settings["fps"])
	player.sens = float(GameState.settings["sens"])
	sun.shadow_enabled = q >= 1
	sun.directional_shadow_max_distance = [0.0, 35.0, 55.0, 80.0][q]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 4096][q], true)
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	base_scale = [0.65, 0.8, 1.0, 1.0][q]
	res_scale = base_scale
	vp.scaling_3d_scale = res_scale
	env.glow_enabled = q >= 2
	world.set_view_distance([55.0, 75.0, 95.0, 120.0][q])
	player.cam.far = [120.0, 160.0, 220.0, 300.0][q]
	rain.amount = [400, 800, 1400, 2200][q]
	player.flashlight.shadow_enabled = q >= 2


## Otomatik grafik optimizasyonu: çözünürlük en alttayken FPS hâlâ çok düşükse kaliteyi bir kademe indirir
var _slow_windows := 0
func auto_quality(fps: float, target: float) -> bool:
	if not GameState.settings.get("autoq", true):
		return false
	if res_scale <= 0.51 and fps < target * 0.6:
		_slow_windows += 1
	else:
		_slow_windows = 0
	var q: int = GameState.settings["quality"]
	if _slow_windows >= 3 and q > 0:
		_slow_windows = 0
		GameState.settings["quality"] = q - 1
		GameState.save_settings()
		apply_settings()
		GameState.message.emit("Performans için grafik kalitesi düşürüldü: %s" % QUALITY_NAMES[q - 1])
		return true
	return false


func _dynamic_resolution(delta: float) -> void:
	if not GameState.settings["dynres"]:
		return
	_fps_acc += delta
	_fps_n += 1
	if _fps_acc < 2.0:
		return
	var fps := _fps_n / _fps_acc
	_fps_acc = 0.0
	_fps_n = 0
	var target := float(GameState.settings["fps"])
	auto_quality(fps, target)
	if fps < target * 0.85:
		res_scale = maxf(0.5, res_scale - 0.05)
	elif fps > target * 0.97:
		res_scale = minf(base_scale, res_scale + 0.05)
	get_viewport().scaling_3d_scale = res_scale
