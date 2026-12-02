extends Node3D
## Gold Hunter 3D — ana oyun döngüsü: ortam, dedektör sesi/titreşimi, tarama, kazı, hazine.

var world: World
var player: Player
var ui: GameUI
var env: Environment
var sun: DirectionalLight3D
var underground: Underground

var tone_player: AudioStreamPlayer
var tone_pb: AudioStreamGeneratorPlayback
var sfx: AudioStreamPlayer
var sfx2: AudioStreamPlayer
var ambient: AudioStreamPlayer
var snd := {}
var _phase := 0.0
var _pulse := 0.0
var _gate := 0.0

var cur_signal := 0.0
var cur_target = null
var detector_on := true
var vib_cd := 0.0
var dig_cd := 0.0
var in_cave := false
var interact_kind := ""
var interact_obj = null


func _ready() -> void:
	_setup_environment()
	world = World.new()
	world.name = "World"
	add_child(world)
	world.generate()
	GameState.world = world
	underground = Underground.new()
	underground.name = "Underground"
	add_child(underground)
	underground.build(world)
	player = Player.new()
	player.name = "Player"
	add_child(player)
	GameState.player = player
	if GameState.has_player_pos and absf(GameState.player_pos.x) < 61 and absf(GameState.player_pos.z) < 61:
		var p := GameState.player_pos
		player.global_position = Vector3(p.x, maxf(p.y, world.height_at(p.x, p.z)) + 0.3, p.z)
		player.yaw = GameState.player_yaw
	else:
		player.global_position = Vector3(World.SPAWN.x, world.height_at(World.SPAWN.x, World.SPAWN.y) + 0.3, World.SPAWN.y)
		player.yaw = -0.6
	ui = GameUI.new()
	ui.main = self
	add_child(ui)
	_setup_audio()
	if "--autotest" in OS.get_cmdline_user_args():
		_autotest.call_deferred()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots.call_deferred(a.substr(8))


func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.52, 0.82)
	sm.sky_horizon_color = Color(0.72, 0.78, 0.82)
	sm.ground_horizon_color = Color(0.5, 0.52, 0.45)
	sm.ground_bottom_color = Color(0.2, 0.22, 0.16)
	sm.sun_angle_max = 20
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.7, 0.72)
	env.fog_density = 0.012
	env.fog_aerial_perspective = 0.4
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)


func _setup_audio() -> void:
	tone_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050
	gen.buffer_length = 0.1
	tone_player.stream = gen
	tone_player.volume_db = -4
	add_child(tone_player)
	tone_player.play()
	tone_pb = tone_player.get_stream_playback()
	sfx = AudioStreamPlayer.new()
	add_child(sfx)
	sfx2 = AudioStreamPlayer.new()
	add_child(sfx2)
	ambient = AudioStreamPlayer.new()
	ambient.volume_db = -10
	add_child(ambient)
	snd = {"dig": Sfx.dig(), "chime": Sfx.chime(), "find": Sfx.find_small(), "creak": Sfx.creak(),
		"click": Sfx.click(), "wind": Sfx.wind(), "cave": Sfx.cave()}
	ambient.stream = snd["wind"]
	ambient.play()


func _play(key: String, second := false) -> void:
	var p := sfx2 if second else sfx
	p.stream = snd[key]
	p.play()

func play_click() -> void:
	if snd.has("click"):
		_play("click", true)

func play_chime() -> void:
	_play("chime", true)


# --- Dedektör ---
func coil_pos() -> Vector3:
	var c := player.coil_ground_xz()
	return Vector3(c.x, world.height_at(c.x, c.y) + 0.05, c.y)


func toggle_detector() -> void:
	detector_on = not detector_on
	ui.det_btn.text = "Dedektör: AÇIK" if detector_on else "Dedektör: KAPALI"


func _process(delta: float) -> void:
	if player == null:
		return
	dig_cd = maxf(0.0, dig_cd - delta)
	vib_cd -= delta
	var s := 0.0
	cur_target = null
	if detector_on and not in_cave:
		var r := world.signal_at(coil_pos(), GameState.detector_range())
		s = r["s"]
		cur_target = r["t"]
	cur_signal = lerpf(cur_signal, s, clampf(delta * 14.0, 0.0, 1.0))
	player.set_signal_visual(cur_signal)
	_feed_tone()
	if cur_signal > 0.45 and vib_cd <= 0.0:
		Input.vibrate_handheld(int(15 + cur_signal * 45))
		vib_cd = lerpf(0.7, 0.12, cur_signal)
	var hole := world.hole_depth_at(coil_pos().x, coil_pos().z) if not in_cave else 0.0
	ui.update_detector(cur_signal, cur_target, detector_on, hole, in_cave)
	_update_interact()
	if not in_cave and player.global_position.y < -20.0:
		player.global_position = Vector3(World.SPAWN.x, world.height_at(World.SPAWN.x, World.SPAWN.y) + 1.0, World.SPAWN.y)
		player.velocity = Vector3.ZERO


func _feed_tone() -> void:
	if tone_pb == null:
		return
	var n := tone_pb.get_frames_available()
	var vdi := 40.0
	if cur_target != null:
		vdi = World.TYPES[cur_target["type"]]["vdi"]
	var freq := 160.0 + vdi * 9.0
	var rate := 22050.0
	var pulse_hz := 2.0 + cur_signal * 11.0
	var amp := 0.0 if cur_signal < 0.07 else 0.08 + cur_signal * 0.3
	for i in n:
		_pulse = fmod(_pulse + pulse_hz / rate, 1.0)
		var g := 1.0 if (_pulse < 0.45 or cur_signal > 0.88) else 0.0
		_gate += (g - _gate) * 0.004
		_phase = fmod(_phase + freq / rate, 1.0)
		var v := (sin(_phase * TAU) + 0.25 * sin(_phase * TAU * 3.0)) * amp * _gate
		tone_pb.push_frame(Vector2(v, v))


# --- Kazı ---
func do_dig() -> void:
	if in_cave:
		ui.toast("Burada kazı yapılamaz.")
		return
	if dig_cd > 0.0:
		return
	dig_cd = 0.4
	var p := coil_pos()
	var res := world.dig(p, GameState.dig_step(), GameState.max_dig_depth())
	if res == "max":
		ui.toast("Kürek bu derinliğe inemiyor (%.1f m). Mağazadan geliştir!" % GameState.max_dig_depth())
		return
	if res == "edge":
		ui.toast("Burası kazı için uygun değil.")
		return
	_play("dig")
	player.shake = 0.6
	_burst(p + Vector3(0, 0.2, 0), Color(0.35, 0.24, 0.14), 40, 3.0)
	var t = world.check_found(p)
	if t != null:
		_on_found(t)


func _on_found(t: Dictionary) -> void:
	t["found"] = true
	GameState.found_ids.append(int(t["id"]))
	var pos := Vector3(t["x"], world.height_at(t["x"], t["z"]) + 0.1, t["z"])
	match t["type"]:
		"oda":
			GameState.chamber_open = true
			world.build_entrance()
			_play("creak")
			play_chime()
			ui.toast("Taş bir kapak buldun! Altında gizli bir oda var...", 5.0)
		"sandik":
			var chest := Underground.make_chest(world, world, pos - Vector3(0, 0.1, 0), 2000 + int(t["id"]), false)
			_open_chest(chest, 3 + randi() % 3, false)
			ui.toast("GÖMÜLÜ HAZİNE SANDIĞI!", 4.0)
		_:
			var td: Dictionary = World.TYPES[t["type"]]
			GameState.add_item(td["name"], td["value"])
			_pop_item(pos, t["type"])
			if td["value"] >= 50:
				_play("find", true)
				_sparkle(pos, 30)
				ui.toast("Buldun: %s  (%d Akçe)" % [td["name"], td["value"]])
			else:
				ui.toast("Sadece %s... (%d Akçe)" % [td["name"], td["value"]])
	GameState.save_game()


const TREASURE := [["Antik Altın Sikke", 250], ["Mücevherli Kolye", 900], ["Altın Kadeh", 1200],
	["Gümüş Bilezik", 320], ["Yakut Taşlı Yüzük", 650], ["Altın Külçe", 700]]

func _open_chest(c: Dictionary, n_items: int, underground_chest: bool) -> void:
	if c["opened"]:
		return
	c["opened"] = true
	if underground_chest:
		GameState.opened_chests.append(int(c["id"]))
	var tw := create_tween()
	tw.tween_property(c["lid"], "rotation:x", -1.9, 1.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_play("creak")
	play_chime()
	var root: Node3D = c["node"]
	_sparkle(root.global_position + Vector3(0, 0.6, 0), 80)
	var names := []
	var total := 0
	for i in n_items:
		var it: Array = TREASURE[randi() % TREASURE.size()]
		GameState.add_item(it[0], it[1])
		names.append(it[0])
		total += it[1]
	ui.toast("Sandıktan çıkanlar: %s\nToplam değer: %d Akçe" % [", ".join(names), total], 6.0)
	GameState.save_game()


# --- Görsel efektler ---
func _burst(p: Vector3, c: Color, amount: int, speed: float) -> void:
	var f := CPUParticles3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.06, 0.06, 0.06)
	var mt := StandardMaterial3D.new()
	mt.albedo_color = c
	m.material = mt
	f.mesh = m
	f.amount = amount
	f.one_shot = true
	f.explosiveness = 0.95
	f.lifetime = 0.9
	f.direction = Vector3.UP
	f.spread = 50
	f.initial_velocity_min = speed * 0.5
	f.initial_velocity_max = speed
	f.gravity = Vector3(0, -9.8, 0)
	f.scale_amount_min = 0.5
	f.scale_amount_max = 1.6
	add_child(f)
	f.global_position = p
	f.emitting = true
	get_tree().create_timer(2.0).timeout.connect(f.queue_free)


func _sparkle(p: Vector3, amount: int) -> void:
	var f := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = 0.03
	m.height = 0.06
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(1.0, 0.85, 0.3)
	mt.emission_enabled = true
	mt.emission = Color(1.0, 0.75, 0.2)
	mt.emission_energy_multiplier = 3.0
	m.material = mt
	f.mesh = m
	f.amount = amount
	f.one_shot = true
	f.explosiveness = 0.7
	f.lifetime = 1.6
	f.direction = Vector3.UP
	f.spread = 35
	f.initial_velocity_min = 1.5
	f.initial_velocity_max = 3.5
	f.gravity = Vector3(0, -2.5, 0)
	add_child(f)
	f.global_position = p
	f.emitting = true
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.8, 0.3)
	l.light_energy = 2.5
	l.omni_range = 4
	add_child(l)
	l.global_position = p + Vector3(0, 0.5, 0)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 1.8)
	tw.tween_callback(l.queue_free)
	get_tree().create_timer(2.5).timeout.connect(f.queue_free)


func _pop_item(p: Vector3, type: String) -> void:
	var mi := MeshInstance3D.new()
	var col := Color(0.8, 0.5, 0.25)
	match type:
		"civi", "teneke": col = Color(0.4, 0.25, 0.15)
		"gumus": col = Color(0.85, 0.85, 0.9)
		"yuzuk", "kulce": col = Color(1.0, 0.8, 0.3)
	if type == "kulce":
		var b := BoxMesh.new()
		b.size = Vector3(0.25, 0.08, 0.12)
		mi.mesh = b
	elif type == "yuzuk":
		var t := TorusMesh.new()
		t.inner_radius = 0.05
		t.outer_radius = 0.07
		mi.mesh = t
	else:
		var c := CylinderMesh.new()
		c.top_radius = 0.06 if type != "teneke" else 0.1
		c.bottom_radius = c.top_radius
		c.height = 0.015 if type != "teneke" else 0.18
		mi.mesh = c
	mi.material_override = World.mat(col, 0.3, 0.9)
	add_child(mi)
	mi.global_position = p
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_position:y", p.y + 1.6, 1.2).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "rotation:y", TAU * 2, 1.6)
	tw.chain().tween_property(mi, "scale", Vector3.ZERO, 0.4)
	tw.chain().tween_callback(mi.queue_free)


# --- Tarama ---
func _frame() -> Array:
	var fwd := Vector3(0, 0, -1).rotated(Vector3.UP, player.yaw)
	var right := Vector3(1, 0, 0).rotated(Vector3.UP, player.yaw)
	return [fwd, right]


func do_scan() -> void:
	if in_cave:
		ui.toast("Yeraltında tarama yapılamaz.")
		return
	var n := GameState.scan_res()
	var ext := 12.0
	var fr := _frame()
	var c := player.global_position
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var best := 0.0
	var best_uv := Vector2.ZERO
	var rng := RandomNumberGenerator.new()
	var noise_amp := GameState.scan_noise()
	for j in n:
		for i in n:
			var u := (float(i) / (n - 1) - 0.5) * ext
			var v := (0.5 - float(j) / (n - 1)) * ext
			var p: Vector3 = c + fr[1] * u + fr[0] * v
			p.y = world.height_at(p.x, p.z) + 0.05
			var s: float = world.signal_at(p, GameState.detector_range())["s"]
			s = clampf(s + rng.randf_range(-noise_amp, noise_amp), 0.0, 1.0)
			if s > best:
				best = s
				best_uv = Vector2(u, v)
			img.set_pixel(i, j, VoxelView.heat(s))
	img.resize(400, 400, Image.INTERPOLATE_CUBIC)
	# Oyuncu işareti
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			if absi(dx) + absi(dy) <= 6:
				img.set_pixel(200 + dx, 200 + dy, Color.WHITE if absi(dx) + absi(dy) < 5 else Color.BLACK)
	var info := "Alan: %dx%d m\nÇözünürlük: %dx%d\nYukarı = baktığın yön\nBeyaz işaret = sen\n\n" % [int(ext), int(ext), n, n]
	if best > 0.3:
		info += "En güçlü anomali:\n%.1f m ileri, %.1f m %s\nGüç: %d%%" % [best_uv.y, absf(best_uv.x), "sağda" if best_uv.x >= 0 else "solda", int(best * 100)]
	else:
		info += "Belirgin bir anomali yok."
	ui.show_scan(img, info)


func do_voxel() -> void:
	if in_cave:
		ui.toast("Yeraltında analiz yapılamaz.")
		return
	var nx := 16
	var nz := 8
	var spacing := 0.6
	var layer := 0.4
	var fr := _frame()
	var c := player.global_position
	var vals := []
	var hits := 0
	var deepest := 0.0
	for x in nx:
		var col := []
		for y in nx:
			var lay := []
			var u := (x - (nx - 1) * 0.5) * spacing
			var v := (y - (nx - 1) * 0.5) * spacing
			var p: Vector3 = c + fr[1] * u + fr[0] * v
			var ground := world.height_at(p.x, p.z)
			for z in nz:
				var q := Vector3(p.x, ground - (z + 0.5) * layer, p.z)
				var val := world.voxel_value(q, GameState.detector_range())
				lay.append(val)
				if val > 0.5:
					hits += 1
					deepest = maxf(deepest, (z + 0.5) * layer)
			col.append(lay)
		vals.append(col)
	var shown := ui.voxel_view.show_data(vals, nx, nx, nz, spacing, layer)
	var info := "Hacim: %.1f x %.1f x %.1f m\nVoksel: %d\n\nSürükleyerek döndür.\n\n" % [nx * spacing, nx * spacing, nz * layer, shown]
	if hits > 0:
		info += "Yoğun metal kütlesi algılandı!\nEn derin yoğun bölge: ~%.1f m" % deepest
	else:
		info += "Bu bölgede yoğun kütle yok."
	ui.show_voxel(info)


# --- Etkileşim ve yeraltı ---
func _update_interact() -> void:
	interact_kind = ""
	interact_obj = null
	var pp := player.global_position
	if in_cave:
		for c in underground.chests:
			if not c["opened"] and pp.distance_to(c["node"].global_position) < 2.3:
				interact_kind = "chest"
				interact_obj = c
				break
		if interact_kind == "" and pp.distance_to(underground.exit_pos) < 2.5:
			interact_kind = "exit"
	elif GameState.chamber_open and world.entrance_node != null:
		var e := world.entrance_pos()
		if Vector2(pp.x - e.x, pp.z - e.z).length() < 3.2:
			interact_kind = "enter"
	match interact_kind:
		"chest": ui.set_interact("Sandığı Aç")
		"exit": ui.set_interact("Yüzeye Çık")
		"enter": ui.set_interact("Odaya İn")
		_: ui.set_interact("")


func do_interact() -> void:
	match interact_kind:
		"chest": _open_chest(interact_obj, 4 + randi() % 3, true)
		"exit": _set_cave(false)
		"enter": _set_cave(true)


func _set_cave(v: bool) -> void:
	in_cave = v
	player.set_underground(v)
	player.velocity = Vector3.ZERO
	if v:
		GameState.save_game()
		player.global_position = underground.spawn_pos
		player.yaw = PI
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.0, 0.0, 0.0)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.35, 0.3, 0.25)
		env.ambient_light_energy = 0.12
		env.fog_light_color = Color(0.05, 0.04, 0.03)
		env.fog_density = 0.04
		sun.visible = false
		ambient.stream = snd["cave"]
		ui.toast("Karanlık bir tünel... Meşaleler hâlâ yanıyor!", 4.0)
	else:
		var e := world.entrance_pos()
		player.global_position = Vector3(e.x - 2.5, world.height_at(e.x - 2.5, e.z) + 0.5, e.z)
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.75
		env.fog_light_color = Color(0.62, 0.7, 0.72)
		env.fog_density = 0.012
		sun.visible = true
		ambient.stream = snd["wind"]
		GameState.save_game()
	ambient.play()


# --- Otomatik test (başsız çalıştırma: -- --autotest) ---
func _autotest() -> void:
	print("[TEST] başladı. Hedef sayısı: ", world.targets.size())
	GameState.upgrades = {"detector": 1, "shovel": 2, "scanner": 1}
	var ok := true
	# 1) Sinyal: bir hedefin üstünde güçlü, uzağında zayıf
	var t: Dictionary = world.targets[14]
	var above := world.signal_at(Vector3(t["x"], world.height_at(t["x"], t["z"]) + 0.05, t["z"]), GameState.detector_range())
	var far := world.signal_at(Vector3(t["x"] + 5.5, 0, t["z"] + 5.5), GameState.detector_range())
	print("[TEST] hedef=", t["name"], " derinlik=%.2f" % t["depth"], " üstte s=%.2f" % above["s"], " uzakta s=%.2f" % far["s"])
	ok = ok and above["s"] > 0.5 and far["s"] < above["s"]
	# 2) Oyuncuyu hedefin önüne koy ve kaz
	player.global_position = Vector3(t["x"], world.height_at(t["x"], t["z"]) + 0.5, t["z"] + 1.0)
	player.yaw = 0.0
	player._sway = 0.0
	await get_tree().physics_frame
	var cp := coil_pos()
	print("[TEST] bobin-hedef mesafe: %.2f" % Vector2(cp.x - t["x"], cp.z - t["z"]).length())
	var inv0 := GameState.inventory.size()
	for i in 15:
		dig_cd = 0
		do_dig()
		if t["found"]:
			break
	print("[TEST] kazı sonrası bulundu=", t["found"], " envanter ", inv0, "->", GameState.inventory.size(), " çukur=%.2f" % world.hole_depth_at(t["x"], t["z"]))
	ok = ok and t["found"]
	# 3) Tarama ve voksel
	do_scan()
	do_voxel()
	print("[TEST] tarama/voksel panelleri: ", ui.scan_panel.visible or ui.voxel_panel.visible)
	# 4) Oda: kapak kazısı
	var ch: Dictionary = world.chamber_target
	player.global_position = Vector3(ch["x"], world.height_at(ch["x"], ch["z"]) + 0.5, ch["z"] + 1.0)
	player.yaw = 0.0
	for i in 20:
		dig_cd = 0
		do_dig()
		if ch["found"]:
			break
	print("[TEST] oda bulundu=", ch["found"], " giriş=", world.entrance_node != null)
	ok = ok and ch["found"]
	player.global_position = world.entrance_pos() + Vector3(1, 0.5, 0)
	_update_interact()
	print("[TEST] etkileşim: ", interact_kind)
	do_interact()
	await get_tree().create_timer(0.3).timeout
	print("[TEST] yeraltında=", in_cave, " konum=", player.global_position)
	# 5) Sandık aç
	var chest: Dictionary = underground.chests[1]
	player.global_position = chest["node"].global_position + Vector3(0, 0.3, -1.5)
	_update_interact()
	print("[TEST] etkileşim: ", interact_kind)
	var before := GameState.inventory.size()
	do_interact()
	print("[TEST] sandık açıldı=", chest["opened"], " envanter ", before, "->", GameState.inventory.size())
	ok = ok and chest["opened"] and GameState.inventory.size() > before
	# 6) Yüzeye dön, sat, kaydet / yükle
	player.global_position = underground.exit_pos
	_update_interact()
	do_interact()
	var money := GameState.sell_all()
	print("[TEST] satış: ", money, " Akçe, para=", GameState.money, " yüzeyde=", not in_cave)
	GameState.save_game()
	var saved_money := GameState.money
	GameState.money = -1
	GameState.load_game()
	print("[TEST] kayıt/yükleme para: ", GameState.money, " == ", saved_money)
	ok = ok and GameState.money == saved_money and not in_cave
	var h2 := GameState.decode_heights(World.VN * World.VN)
	print("[TEST] kazı haritası kaydı: ", h2.size() == World.VN * World.VN)
	print("[TEST] SONUÇ: ", "BAŞARILI" if ok else "BAŞARISIZ")
	GameState.reset_game()
	get_tree().quit(0 if ok else 1)


# --- Ekran görüntüsü modu (geliştirme): -- --shots=klasör ---
func _snap(dir: String, name: String) -> void:
	for i in 20:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(dir.path_join(name + ".png"))
	print("[SHOT] ", name)


func _shots(dir: String) -> void:
	ui.help_panel.visible = false
	var t: Dictionary = world.targets[14]
	player.global_position = Vector3(t["x"], world.height_at(t["x"], t["z"]) + 0.3, t["z"] + 1.0)
	player.yaw = 0.0
	player.pitch = -0.45
	await _snap(dir, "1_orman")
	var t2: Dictionary = world.targets[20]
	player.global_position = Vector3(t2["x"] - 2.0, world.height_at(t2["x"] - 2.0, t2["z"] + 2.0) + 0.3, t2["z"] + 2.0)
	do_scan()
	await _snap(dir, "3_tarama")
	do_voxel()
	await _snap(dir, "4_voksel")
	ui.voxel_panel.visible = false
	player.global_position = Vector3(t["x"], world.height_at(t["x"], t["z"]) + 0.3, t["z"] + 1.0)
	for i in 3:
		dig_cd = 0
		do_dig()
	await _snap(dir, "2_kazi")
	var rc := World.RUIN_CENTER
	player.global_position = Vector3(rc.x - 9, world.height_at(rc.x - 9, rc.y + 3) + 0.3, rc.y + 3)
	player.yaw = -PI / 2 + 0.3
	player.pitch = -0.1
	await _snap(dir, "5_yapi")
	GameState.upgrades["shovel"] = 2
	var ch: Dictionary = world.chamber_target
	player.global_position = Vector3(ch["x"], world.height_at(ch["x"], ch["z"]) + 0.5, ch["z"] + 1.0)
	for i in 12:
		dig_cd = 0
		do_dig()
	_set_cave(true)
	player.global_position = underground.global_position + Vector3(0, 0.2, 10)
	player.yaw = 0.0
	player.yaw = PI
	player.pitch = -0.15
	await _snap(dir, "6_yeralti")
	_open_chest(underground.chests[1], 3, true)
	await _snap(dir, "7_sandik")
	ui.open_shop()
	await _snap(dir, "8_magaza")
	GameState.reset_game()
	get_tree().quit()
