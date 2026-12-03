extends Node3D
## Gold Hunter 3D — ana oyun: dedektör (ayrım, sahte sinyal, ses/titreşim), katmanlı kazı,
## gradyometre taraması, yeraltı/bulmaca, ekonomi/kariyer entegrasyonu, nesne havuzu.

var world: World
var player: Player
var ui: GameUI
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var underground: Underground
var atmo: Atmosphere

var tone_pb: AudioStreamGeneratorPlayback
var sfx: AudioStreamPlayer
var sfx2: AudioStreamPlayer
var cave_amb: AudioStreamPlayer
var snd := {}
var _phase := 0.0
var _pulse := 0.0
var _gate := 0.0
var _time := 0.0

var cur_signal := 0.0
var cur_target = null
var cur_vdi := 0.0
var detector_on := true
var vib_cd := 0.0
var in_cave := false
var interact_kind := ""
var interact_obj = null
var scanning: Gradiometer = null
var last_scan: Gradiometer = null
var _walk_acc := 0.0
var dirt_pool: Array = []
var spark_pool: Array = []
var _pool_i := 0
var _tester: AutoTest
var npcs: Npcs
var vehicles: Vehicles
var quest: QuestEngine
var audio: AudioDirector
var tutor: Tutorial
var sea: Sea
var sea_hud: SeaHud
var in_sea := false
var living: LivingWorld
var controls: Controls
var moment: TreasureMoment
var civs: Civilizations
var machines: Machines
var _quest_t := 0.0
var _mud_warned := false
var reverb: AudioEffectReverb
var _fog_t := 0.0
var _region_t := 0
var _in_flood := false
var rng := RandomNumberGenerator.new()

const TREASURE := [["Antik Altın Sikke", 250], ["Mücevherli Kolye", 900], ["Altın Kadeh", 1200],
	["Gümüş Bilezik", 320], ["Yakut Taşlı Yüzük", 650], ["Altın Külçe", 700], ["Zümrüt Broş", 800]]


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
	atmo = Atmosphere.new()
	add_child(atmo)
	atmo.setup(env, sun, sky_mat, world, player)
	ui = GameUI.new()
	ui.main = self
	add_child(ui)
	machines = Machines.new()
	machines.name = "Machines"
	add_child(machines)
	moment = TreasureMoment.new()
	moment.name = "TreasureMoment"
	add_child(moment)
	controls = Controls.new()
	controls.name = "Controls"
	add_child(controls)
	controls.setup(self)
	machines.setup(self)
	civs = Civilizations.new()
	civs.name = "Civilizations"
	add_child(civs)
	civs.setup(self)
	ui.minimap.setup(world, player)
	ui.minimap.main = self
	ui.compass.player = player
	for t in world.targets:
		if t["found"]:
			ui.minimap.holes.append(Vector2(t["x"], t["z"]))
	_setup_audio()
	_setup_pools()
	rng.randomize()
	npcs = Npcs.new()
	npcs.name = "Npcs"
	add_child(npcs)
	npcs.setup(self)
	quest = QuestEngine.new(self)
	audio = AudioDirector.new()
	audio.main = self
	add_child(audio)
	sea = Sea.new()
	sea.name = "Sea"
	sea.main = self
	add_child(sea)
	sea.build()
	sea.visible = false
	world.sea = sea
	living = LivingWorld.new()
	living.name = "LivingWorld"
	add_child(living)
	living.setup(self)
	sea_hud = SeaHud.new()
	sea_hud.main = self
	sea_hud.sea = sea
	sea_hud.visible = false
	ui.root.add_child(sea_hud)
	ui.touch_blockers.append(sea_hud.map_view)
	tutor = Tutorial.new()
	tutor.main = self
	add_child.call_deferred(tutor)
	vehicles = Vehicles.new()
	vehicles.name = "Vehicles"
	add_child(vehicles)
	vehicles.setup(self)
	reverb = AudioEffectReverb.new()
	reverb.room_size = 0.85
	reverb.damping = 0.35
	reverb.wet = 0.45
	reverb.dry = 0.8
	GameState.reveal(player.global_position.x, player.global_position.z, 12.0)
	player.refresh_light()
	for a in OS.get_cmdline_user_args():
		if a == "--autotest":
			_tester = AutoTest.new()
			_tester.run.call_deferred(self)
		elif a.begins_with("--shots5="):
			_tester = AutoTest.new()
			_tester.shots5.call_deferred(self, a.substr(9))
		elif a.begins_with("--shots4="):
			_tester = AutoTest.new()
			_tester.shots4.call_deferred(self, a.substr(9))
		elif a.begins_with("--shots3="):
			_tester = AutoTest.new()
			_tester.shots3.call_deferred(self, a.substr(9))
		elif a.begins_with("--shots="):
			_tester = AutoTest.new()
			_tester.shots.call_deferred(self, a.substr(8))


func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 20
	sky_mat.ground_bottom_color = Color(0.2, 0.22, 0.16)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_aerial_perspective = 0.4
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)


func _setup_audio() -> void:
	var tone := AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050
	gen.buffer_length = 0.1
	tone.stream = gen
	tone.volume_db = -4
	add_child(tone)
	tone.play()
	tone_pb = tone.get_stream_playback()
	sfx = AudioStreamPlayer.new()
	add_child(sfx)
	sfx2 = AudioStreamPlayer.new()
	add_child(sfx2)
	snd = {"dig": Sfx.dig(), "pick": Sfx.pick_hit(), "chime": Sfx.chime(), "find": Sfx.find_small(),
		"creak": Sfx.creak(), "click": Sfx.click(), "tick": Sfx.scan_tick()}
	cave_amb = AudioStreamPlayer.new()
	cave_amb.stream = Sfx.cave()
	cave_amb.volume_db = -10
	add_child(cave_amb)


## Nesne havuzu: kazı tozu ve parıltı parçacıkları her seferinde yeniden oluşturulmaz.
func _setup_pools() -> void:
	for i in 6:
		dirt_pool.append(_make_particles(Color(0.35, 0.24, 0.14), false))
	for i in 4:
		spark_pool.append(_make_particles(Color(1.0, 0.85, 0.3), true))


func _make_particles(c: Color, sparkle: bool) -> CPUParticles3D:
	var f := CPUParticles3D.new()
	var mt := StandardMaterial3D.new()
	mt.albedo_color = c
	if sparkle:
		var m := SphereMesh.new()
		m.radius = 0.03
		m.height = 0.06
		mt.emission_enabled = true
		mt.emission = Color(1.0, 0.75, 0.2)
		mt.emission_energy_multiplier = 3.0
		m.material = mt
		f.mesh = m
		f.amount = 60
		f.lifetime = 1.6
		f.initial_velocity_min = 1.5
		f.initial_velocity_max = 3.5
		f.gravity = Vector3(0, -2.5, 0)
		f.spread = 35
		f.explosiveness = 0.7
	else:
		var m := BoxMesh.new()
		m.size = Vector3(0.06, 0.06, 0.06)
		m.material = mt
		f.mesh = m
		f.amount = 40
		f.lifetime = 0.9
		f.initial_velocity_min = 1.5
		f.initial_velocity_max = 3.0
		f.gravity = Vector3(0, -9.8, 0)
		f.spread = 50
		f.explosiveness = 0.95
		f.scale_amount_min = 0.5
		f.scale_amount_max = 1.6
	f.direction = Vector3.UP
	f.one_shot = true
	f.emitting = false
	f.local_coords = false
	add_child(f)
	return f


func _emit(pool: Array, p: Vector3, col := Color(-1, 0, 0)) -> void:
	_pool_i += 1
	var f: CPUParticles3D = pool[_pool_i % pool.size()]
	f.global_position = p
	if col.r >= 0.0:
		(f.mesh as PrimitiveMesh).material.albedo_color = col
	f.restart()
	f.emitting = true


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
	ui.det_btn.text = "Dedektör" if detector_on else "Kapalı"
	ui.toast("Dedektör açıldı." if detector_on else "Dedektör kapatıldı.")


const TOOL_NAMES := {"shovel": "Kürek", "pickaxe": "Kazma", "breaker": "Hidrolik Kırıcı", "excavator": "Mini Ekskavatör"}

func toggle_tool() -> void:
	var order := ["shovel"]
	if GameState.has_pickaxe:
		order.append("pickaxe")
	for e in ["breaker", "excavator"]:
		if GameState.equipment.has(e):
			order.append(e)
	if order.size() == 1:
		ui.toast("Kazman yok. Mağazadan %d Akçe'ye alabilirsin." % GameState.PICKAXE_PRICE)
		return
	GameState.tool = order[(order.find(GameState.tool) + 1) % order.size()]
	GameState.stats_changed.emit()
	ui.toast("Alet: %s" % TOOL_NAMES[GameState.tool])


## Hedefin VDI ve metal tahmini; cihazın ayrım gücüne göre hata payı.
func classify(t: Dictionary, s: float) -> Dictionary:
	var d := GameState.det()
	var disc: float = d["disc"]
	var vdi := 0.0
	var guess := ""
	# Kalibrasyon bozuldukça VDI sabit bir kaymayla okunur
	var cal_off := (1.0 - GameState.calibration) * 30.0
	if GameState.is_pi():
		var dd: float = t["depth"] * (1.0 + sin(t["id"] * 1.3) * 0.12)
		return {"vdi": 0, "guess": "PI: metal var (ayrım yok)" if t["type"] != "mineral" else "PI: zayıf zemin sinyali", "depth": dd}
	if t["type"] == "mineral":
		vdi = 8.0 + sin(_time * 9.0 + t["id"]) * 22.0 * (1.2 - disc)
		guess = "Kararsız sinyal: mineral olabilir" if disc > 0.6 else _metal_guess(vdi)
	else:
		var td: Dictionary = World.TYPES[t["type"]]
		var jitter := (1.0 - disc) * 22.0 * (1.0 - s * 0.5)
		vdi = td["vdi"] + sin(_time * 3.0 + t["id"] * 1.7) * jitter + cal_off
		guess = _metal_guess(vdi)
		if disc >= 0.9 and s > 0.6:
			guess = "%s (yüksek güven)" % World.METAL_NAMES[td["metal"]]
	var depth: float = t["depth"] * (1.0 + sin(t["id"] * 2.3) * 0.35 * (1.0 - disc))
	return {"vdi": int(vdi), "guess": guess, "depth": depth}


func _metal_guess(vdi: float) -> String:
	if vdi < 25: return "Demir / çöp"
	if vdi < 42: return "Alüminyum / folyo"
	if vdi < 56: return "Büyük kütle / karışık"
	if vdi < 64: return "Bakır / bronz"
	if vdi < 76: return "Altın olabilir!"
	return "Gümüş olabilir"


func _process(delta: float) -> void:
	if player == null:
		return
	_time += delta
	vib_cd -= delta
	_quest_t += delta
	if in_sea:
		var smsg := sea.tick(delta)
		if smsg != "":
			ui.toast(smsg, 4.5)
		player.flashlight.visible = sea.diver_depth() > 7.0 and not sea.driving
	if _quest_t >= 0.5 and quest != null and not in_cave and not in_sea:
		for cm in Company.tick():
			ui.toast(cm, 5.0)
		var qm := quest.tick(_quest_t, player.global_position)
		_quest_t = 0.0
		if qm != "":
			ui.toast(qm, 5.0)
			play_chime()
	var s := 0.0
	cur_target = null
	if detector_on and not in_cave and not in_sea and scanning == null and not player.driving and GameState.battery > 0.0:
		var d := GameState.det()
		var r := world.signal_at(coil_pos(), GameState.detector_range(), d["mineral_rej"])
		s = r["s"]
		cur_target = r["t"]
		# Demir eleme filtresi (notch): demir hedeflerin sinyali bastırılır
		if GameState.iron_filter and cur_target != null and cur_target["type"] != "mineral" \
				and World.TYPES[cur_target["type"]]["metal"] == "demir" and cur_target["type"] != "oda":
			s *= 0.15
		# Yüksek hassasiyet + bozuk kalibrasyon: zemin gürültüsü
		var noise_amp := maxf(0.0, GameState.sensitivity - 1.0) * 0.08 + (1.0 - GameState.calibration) * 0.12
		s = clampf(s + absf(sin(_time * 7.3) * sin(_time * 2.1)) * noise_amp, 0.0, 1.0)
		GameState.durability["detector"] = maxf(0.0, GameState.durability["detector"] - delta * 0.01)
		GameState.drain_battery(delta, 0.09 if GameState.is_pi() else 0.05)
		GameState.drift_calibration(delta)
	cur_signal = lerpf(cur_signal, s, clampf(delta * 14.0, 0.0, 1.0))
	if cur_target != null:
		cur_vdi = classify(cur_target, cur_signal)["vdi"]
	player.set_signal_visual(cur_signal)
	_feed_tone()
	if cur_signal > 0.45 and vib_cd <= 0.0:
		Input.vibrate_handheld(int(15 + cur_signal * 45))
		vib_cd = lerpf(0.7, 0.12, cur_signal)
	var cp := coil_pos()
	var hole := world.hole_depth_at(cp.x, cp.z) if not in_cave else 0.0
	ui.update_detector(cur_signal, cur_target, detector_on, hole, in_cave)
	_update_interact()
	# Yürüme istatistiği
	if player.walked >= 1.0:
		var m := int(player.walked)
		player.walked -= m
		GameState.stats["walk"] += m
		GameState.progress("walk", m)
	# Gradyometre taraması
	if scanning != null and player.path.is_empty():
		_finish_scan()
	# Keşif sisi
	_fog_t += delta
	if _fog_t > 0.4 and not in_cave:
		_fog_t = 0.0
		GameState.reveal(player.global_position.x, player.global_position.z, 10.0 + GameState.skills["kasif"] * 1.5)
		_region_t += 1
		if _region_t >= 10:
			_region_t = 0
			GameState.check_regions()
	# Su basmış oda: yavaş hareket
	if in_cave:
		var fl := underground.in_flood(player.global_position)
		if fl != _in_flood:
			_in_flood = fl
			player.speed_mul = 0.5 if fl else 1.0
			if fl:
				ui.toast("Bel hizasında su... Yavaş ilerliyorsun.")
	if not in_cave and player.global_position.y < -20.0:
		player.global_position = Vector3(World.SPAWN.x, world.height_at(World.SPAWN.x, World.SPAWN.y) + 1.0, World.SPAWN.y)
		player.velocity = Vector3.ZERO


func _feed_tone() -> void:
	if tone_pb == null:
		return
	var n := tone_pb.get_frames_available()
	var vdi := clampf(cur_vdi, -10.0, 95.0)
	var freq := 180.0 + vdi * 9.0
	var rate := 22050.0
	var pulse_hz := 2.0 + cur_signal * 11.0
	var amp := 0.0 if cur_signal < 0.07 else 0.08 + cur_signal * 0.3
	var mineral_warble: bool = cur_target != null and cur_target["type"] == "mineral"
	for i in n:
		_pulse = fmod(_pulse + pulse_hz / rate, 1.0)
		var g := 1.0 if (_pulse < 0.45 or cur_signal > 0.88) else 0.0
		_gate += (g - _gate) * 0.004
		var f := freq * (1.0 + (sin(_pulse * TAU * 3.0) * 0.15 if mineral_warble else 0.0))
		_phase = fmod(_phase + f / rate, 1.0)
		var v := (sin(_phase * TAU) + 0.25 * sin(_phase * TAU * 3.0)) * amp * _gate
		tone_pb.push_frame(Vector2(v, v))


# --- Kazı ---
func do_dig() -> void:
	if in_sea:
		ui.toast("Denizde eserlere yaklaşıp etkileşim düğmesini kullan (kumu açar / çantaya alır).")
		return
	if in_cave:
		ui.toast("Burada kazı yapılamaz.")
		return
	if player.swinging or scanning != null:
		return
	if player.driving:
		ui.toast("ATV sürerken kazı yapılamaz. Önce in.")
		return
	var tool: String = GameState.tool
	if GameState.durability[tool] <= 0.0:
		ui.toast("%s kırık! Mağazadan onar." % TOOL_NAMES[tool])
		return
	var p := coil_pos()
	var depth := world.hole_depth_at(p.x, p.z)
	var layer := world.layer_index_at(p.x, p.z, depth)
	if layer == 2 and tool in ["shovel", "excavator"]:
		ui.toast("Ana kayaya ulaştın. %s işlemiyor; kazma ya da kırıcıya geç!" % TOOL_NAMES[tool])
		return
	var cost: float = {"shovel": 3.0, "pickaxe": 4.0, "breaker": 5.0, "excavator": 1.5}[tool] * GameState.dig_energy_mul()
	if not GameState.use_energy(cost):
		ui.toast("Enerjin bitti! Dinlen ya da enerji içeceği al.")
		return
	var hard: float = World.LAYERS[layer]["hard"]
	var tool_mul := 1.0
	match tool:
		"pickaxe": tool_mul = [0.8, 1.8, 3.0, 0.7, 2.0][layer]
		"breaker": tool_mul = [0.5, 2.2, 7.5, 0.4, 2.6][layer]
		"excavator": tool_mul = 2.2
	var step := GameState.dig_step() * tool_mul / hard
	if world.in_groundwater(p.x, p.z):
		step *= 0.55
		if not _mud_warned:
			_mud_warned = true
			ui.toast("Yeraltı suyuna ulaştın: çukur çamurla doluyor, kazı yavaşladı.", 4.0)
	var anim := "pickaxe" if tool in ["pickaxe", "breaker"] else "shovel"
	player.swing(anim, func(): _dig_hit(p, step, tool, layer))


func _dig_hit(p: Vector3, step: float, tool: String, layer: int) -> void:
	var res := world.dig(p, step, GameState.max_dig_depth(), 1.8 if tool == "excavator" else 1.0)
	match res:
		"max":
			ui.toast("Kürek bu derinliğe inemiyor (%.1f m). Mağazadan geliştir!" % GameState.max_dig_depth())
			return
		"edge":
			ui.toast("Burası kazı için uygun değil.")
			return
		"water":
			ui.toast("Akarsu yatağı kazılamaz.")
			return
	_play("pick" if tool == "pickaxe" or layer > 0 else "dig")
	GameState.wear(tool, 0.35)
	GameState.stats["dig"] += 1
	GameState.progress("dig")
	if int(GameState.stats["dig"]) % 50 == 0:
		GameState.check_achievements()
	GameState.add_xp(1)
	GameState.stats["dug_m3"] = float(GameState.stats.get("dug_m3", 0.0)) + world.last_removed
	player.shake = 0.6 if tool != "breaker" else 1.2
	_emit(dirt_pool, p + Vector3(0, 0.2, 0), World.LAYERS[layer]["color"])
	var d := world.hole_depth_at(p.x, p.z)
	if d >= 2.0:
		GameState.complete_special("deep")
	var t = world.check_found(p)
	if t != null:
		_on_found(t)
	elif tutor != null:
		tutor.on_dig(p)


func _on_found(t: Dictionary) -> void:
	t["found"] = true
	GameState.found_ids.append(int(t["id"]))
	npcs.on_player_found(t)
	if tutor != null:
		tutor.on_found()
	var am := quest.on_found(t)
	if am != "":
		ui.toast(am, 4.5)
	if GameState.side_quest.get("id", -1) == int(t["id"]):
		var sq: Dictionary = GameState.side_quest
		GameState.side_quest = {}
		GameState.add_money(int(sq["money"]))
		GameState.add_xp(int(sq["xp"]))
		ui.toast("Yan görev tamamlandı! +%d Akçe" % sq["money"], 4.0)
	ui.minimap.holes.append(Vector2(t["x"], t["z"]))
	var pos := Vector3(t["x"], world.height_at(t["x"], t["z"]) + 0.1, t["z"])
	GameState.progress("find_any")
	match t["type"]:
		"mineral":
			ui.toast("Sadece mineralli toprak... Sahte sinyalmiş.")
			GameState.add_xp(2)
		"oda":
			GameState.chamber_open = true
			world.build_entrance()
			_play("creak")
			play_chime()
			GameState.complete_special("chamber")
			GameState.add_xp(150)
			ui.toast("Toprak çöktü, taş bir kapak göründü! Altında gizli bir oda var...", 5.0)
		"eser":
			var it := Catalog.roll(rng, GameState.skills["kasif"] * 0.05)
			_award_catalog(it, pos)
			GameState.add_xp(20 + int(it["value"]) / 10)
			GameState.progress("find_valuable")
		"efsane":
			var it := Catalog.make(rng.randi() % Catalog.CULTURES.size(), 7, 3)
			_award_catalog(it, pos)
			GameState.add_xp(800)
			ui.toast("EFSANEVİ HAZİNE! Kayıp Vadi'nin en büyük sırrı...", 6.0)
		"sandik", "magara":
			var extra: Array = [["Pişmiş Toprak Kandil", 600]] if t["type"] == "magara" else []
			var ground := Vector3(pos.x, world.height_at(pos.x, pos.z), pos.z)
			# Hazine anı: sandık topraktan yükselir, sinematik kamera, fiziksel altınlar
			moment.play(self, ground, func(): _open_chest(moment.chest, 3 + randi() % 3, false, extra), int(t["id"]) % 6)
			if t["type"] == "magara":
				GameState.complete_special("cave")
			ui.toast("GÖMÜLÜ HAZİNE SANDIĞI!", 4.0)
			GameState.add_xp(120)
		_:
			var td: Dictionary = World.TYPES[t["type"]]
			GameState.add_item(td["name"], td["value"])
			GameState.add_xp(8 + int(td["value"]) / 4)
			_pop_item(pos, t["type"])
			if td["value"] >= 50:
				GameState.progress("find_valuable")
				if atmo.is_night():
					GameState.complete_special("night")
				_play("find", true)
				_emit(spark_pool, pos)
				ui.toast("Buldun: %s  (%d Akçe)" % [td["name"], td["value"]])
			else:
				ui.toast("Sadece %s... (%d Akçe)" % [td["name"], td["value"]])
	GameState.save_game()


## Katalog eşyası ödülü: envanter + nadirliğe göre sinematik keşif
func _award_catalog(it: Dictionary, pos: Vector3) -> void:
	GameState.add_item(it["name"], int(it["value"]), "eser", int(it["rarity"]))
	_play("find", true)
	_emit(spark_pool, pos)
	ui.toast("Buldun: %s  [%s]  (%d Akçe)" % [it["name"], Catalog.RARITY[it["rarity"]], it["value"]], 4.0)
	if int(it["rarity"]) >= 2:
		ui.cinematic(it)


func _open_chest(c: Dictionary, n_items: int, underground_chest: bool, extra: Array = []) -> void:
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
	_emit(spark_pool, root.global_position + Vector3(0, 0.6, 0))
	var names := []
	var total := 0
	var items: Array = extra.duplicate()
	var best := {}
	for i in n_items:
		if i % 2 == 0:
			items.append(TREASURE[randi() % TREASURE.size()])
		else:
			# Sandıklardan kurgusal uygarlık eserleri de çıkar (yeraltı sandıkları daha şanslı)
			var it := Catalog.roll(rng, 0.3 if underground_chest else 0.1, 1 if underground_chest else 0)
			items.append([it["name"], it["value"], it["rarity"]])
			if best.is_empty() or int(it["rarity"]) > int(best["rarity"]):
				best = it
	for it in items:
		GameState.add_item(it[0], it[1], "", int(it[2]) if it.size() > 2 else -1)
		names.append(it[0])
		total += it[1]
	if not best.is_empty() and int(best["rarity"]) >= 2:
		ui.cinematic(best)
	GameState.progress("find_valuable", items.size())
	ui.toast("Sandıktan çıkanlar: %s\nToplam değer: %d Akçe" % [", ".join(names), total], 6.0)
	GameState.save_game()


func _pop_item(p: Vector3, type: String) -> void:
	var mi := MeshInstance3D.new()
	var col := Color(0.8, 0.5, 0.25)
	match type:
		"civi", "teneke": col = Color(0.4, 0.25, 0.15)
		"gumus", "muska": col = Color(0.85, 0.85, 0.9)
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


# --- Gradyometre ---
func start_grad_scan(size: int, pattern: String, speed := 2.2) -> bool:
	if scanning != null or in_cave:
		return false
	if not GameState.has_gradiometer:
		ui.toast("Gradyometre gerekli.")
		return false
	if GameState.durability["gradiometer"] <= 0.0:
		ui.toast("Gradyometre arızalı! Mağazadan onar.")
		return false
	if not GameState.scan_sizes().has(size):
		ui.toast("Bu ızgara boyutu için modül geliştirmesi gerekli.")
		return false
	if not GameState.use_energy(8.0):
		ui.toast("Tarama için yeterli enerjin yok.")
		return false
	var g := Gradiometer.new()
	g.setup(player.global_position, player.yaw, size, pattern, GameState.scan_noise(), world)
	scanning = g
	ui.close_all()
	ui.progress_panel.visible = true
	ui.update_progress(g)
	player.show_gradiometer(true)
	player.frozen = true
	player.follow_path(g.path, speed, func(i):
		if scanning == null:
			return
		scanning.record(i, world)
		if g.path_meta[i] != null:
			_play("tick", true)
		ui.update_progress(scanning))
	return true


func cancel_grad_scan() -> void:
	if scanning == null:
		return
	player.path = []
	scanning = null
	player.frozen = false
	player.show_gradiometer(false)
	ui.progress_panel.visible = false
	ui.toast("Tarama iptal edildi.")


func _finish_scan() -> void:
	var g := scanning
	scanning = null
	ui.progress_panel.visible = false
	if g.samples < g.total_samples():
		player.frozen = false
		player.show_gradiometer(false)
		return
	g.finish(world)
	last_scan = g
	GameState.wear("gradiometer", 3.0)
	GameState.stats["scan"] += 1
	GameState.progress("scan")
	GameState.add_xp(25)
	GameState.check_achievements()
	play_chime()
	player.hero.celebrate()
	ui.toast("Kâşif Kemal taramayı tamamladı!", 2.0)
	await get_tree().create_timer(1.6).timeout
	player.frozen = false
	player.show_gradiometer(false)
	if scanning == null:
		ui.open_analysis()


# --- Etkileşim ve yeraltı ---
func _update_interact() -> void:
	interact_kind = ""
	interact_obj = null
	var pp := player.global_position
	if in_sea:
		var r: Array = sea.interact_kind(pp)
		interact_kind = r[0]
		interact_obj = r[2]
		ui.set_interact(r[1])
		return
	if in_cave:
		for c in underground.chests:
			if not c["opened"] and pp.distance_to(c["node"].global_position) < 2.3:
				if c["id"] == 1004 and not GameState.puzzle_solved:
					continue
				interact_kind = "chest"
				interact_obj = c
				break
		if interact_kind == "":
			for i in underground.pedestals.size():
				if pp.distance_to(underground.pedestals[i]["pos"]) < 1.8 and not GameState.puzzle_solved:
					interact_kind = "pedestal"
					interact_obj = i
					break
		if interact_kind == "" and pp.distance_to(underground.exit_pos) < 2.5:
			interact_kind = "exit"
		if interact_kind == "" and not GameState.rubble_cleared and pp.distance_to(underground.rubble_pos) < 2.4:
			interact_kind = "rubble"
	else:
		if GameState.chamber_open and world.entrance_node != null:
			var e := world.entrance_pos()
			if Vector2(pp.x - e.x, pp.z - e.z).length() < 3.2:
				interact_kind = "enter"
		if interact_kind == "" and not player.driving:
			var cr: Array = civs.interact_at(pp)
			if cr[0] != "":
				interact_kind = cr[0]
				interact_obj = cr[2]
				ui.set_interact(cr[1])
				return
		if interact_kind == "" and player.driving and machines.cur != "":
			interact_kind = "mach_off"
		if interact_kind == "" and player.driving:
			interact_kind = "atv_off"
		if interact_kind == "" and machines.near(pp) != "":
			interact_kind = "mach_on"
			interact_obj = machines.near(pp)
		if interact_kind == "" and vehicles.atv_near(pp):
			interact_kind = "atv_on"
		if interact_kind == "":
			var n = npcs.nearest(pp)
			if n != null:
				interact_kind = "npc"
				interact_obj = n
		if interact_kind == "" and vehicles.near_camp(pp):
			interact_kind = "camp"
		if interact_kind == "" and vehicles.near_hq(pp):
			interact_kind = "hq"
		if interact_kind == "" and not player.driving and pp.distance_to(world.harbor_pos()) < 3.0:
			interact_kind = "sea_go"
	match interact_kind:
		"chest": ui.set_interact("Sandığı Aç")
		"pedestal": ui.set_interact("Sembolü Çevir (%s)" % Underground.SYMBOLS[GameState.puzzle_state[interact_obj]])
		"exit": ui.set_interact("Yüzeye Çık")
		"enter": ui.set_interact("Odaya İn")
		"rubble": ui.set_interact("Enkazı Kaz (%d/%d)" % [GameState.rubble_hits, Underground.RUBBLE_HITS])
		"atv_on": ui.set_interact("ATV'ye Bin")
		"atv_off": ui.set_interact("ATV'den İn")
		"mach_on": ui.set_interact("Makineye Bin: %s" % Machines.DEFS[interact_obj]["name"])
		"mach_off": ui.set_interact("Makineden İn")
		"npc": ui.set_interact("Konuş: %s" % interact_obj["name"])
		"camp": ui.set_interact("Kamp (Uyu / Şarj)")
		"hq": ui.set_interact("Kâşif Merkezi")
		"sea_go": ui.set_interact("Deniz Bölgesine Git")
		_: ui.set_interact("")


func do_interact() -> void:
	if in_sea:
		if interact_kind == "sea_exit":
			set_sea(false)
		elif interact_kind != "":
			var m := sea.do_interact(interact_kind, interact_obj)
			if m != "":
				ui.toast(m, 4.0)
			GameState.save_game()
		return
	match interact_kind:
		"sea_go": set_sea(true)
		"chest":
			var extra: Array = [["Kayıp Hazine Tacı", 3000], ["Antik Mühür", 450]] if interact_obj["id"] == 1004 else []
			_open_chest(interact_obj, 4 + randi() % 3, true, extra)
			GameState.add_xp(100)
		"pedestal":
			_play("creak")
			if underground.rotate_symbol(interact_obj):
				play_chime()
				GameState.complete_special("puzzle")
				GameState.add_xp(200)
				ui.toast("Taş kapı gürültüyle kayıyor... Gizli bir oda açıldı!", 5.0)
				GameState.save_game()
		"exit": _set_cave(false)
		"enter": _set_cave(true)
		"rubble":
			if GameState.tool != "pickaxe":
				ui.toast("Enkaz için kazmaya geç (alet düğmesi).")
				return
			if not GameState.use_energy(5.0 * GameState.dig_energy_mul()):
				ui.toast("Enerjin bitti!")
				return
			player.swing("pickaxe", func():
				_play("pick")
				player.shake = 0.8
				_emit(dirt_pool, underground.rubble_pos, Color(0.4, 0.36, 0.3))
				GameState.wear("pickaxe", 0.5)
				if underground.hit_rubble():
					_play("creak")
					ui.toast("Enkaz çöktü! Geçit açıldı... İleride su sesi var.", 4.0)
					GameState.add_xp(80)
					GameState.save_game())
		"atv_on", "atv_off": vehicles.toggle_drive()
		"mach_on":
			var r := machines.enter(interact_obj)
			if r != "":
				ui.toast(r, 3.5)
		"mach_off": machines.exit()
		"civ_tab", "civ_mech": ui.open_civ(interact_kind, int(interact_obj))
		"civ_vault":
			ui.toast(civs.open_vault(int(interact_obj)), 4.5)
		"npc": ui.open_dialog(interact_obj)
		"camp": ui.open_camp()
		"hq": ui.open_hq()


func set_sea(v: bool) -> void:
	if v == in_sea:
		return
	if v:
		if player.driving:
			vehicles.toggle_drive()
		if vehicles.flying:
			vehicles.stop_drone()
		GameState.save_game()
	in_sea = v
	if v:
		sea.enter()
		player.detector.visible = false
		ui.minimap.visible = false
		sea_hud.visible = true
		ui.toast("Deniz bölgesi: iskeleden suya gir. Oksijenini izle!", 4.0)
	else:
		sea.leave()
		sea_hud.visible = false
		sea_hud.map_view.visible = false
		ui.minimap.visible = true
		player.flashlight.visible = false
		player.set_underground(false)
		var h := world.harbor_pos()
		player.global_position = h + Vector3(-1.2, 0.4, 0)
		player.velocity = Vector3.ZERO
		GameState.save_game()


func _set_cave(v: bool) -> void:
	in_cave = v
	if v and player.driving:
		vehicles.toggle_drive()
	if v and vehicles.flying:
		vehicles.stop_drone()
	# Yeraltı yankısı
	if v and AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, reverb)
	elif not v:
		for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
			if AudioServer.get_bus_effect(0, i) == reverb:
				AudioServer.remove_bus_effect(0, i)
		_in_flood = false
		player.speed_mul = 1.0
	player.set_underground(v)
	player.velocity = Vector3.ZERO
	atmo.set_cave(v)
	if v:
		GameState.save_game()
		player.global_position = underground.spawn_pos
		player.yaw = PI
		cave_amb.play()
		ui.toast("Karanlık bir tünel... Meşaleler hâlâ yanıyor!", 4.0)
	else:
		cave_amb.stop()
		var e := world.entrance_pos()
		player.global_position = Vector3(e.x - 2.5, world.height_at(e.x - 2.5, e.z) + 0.5, e.z)
		GameState.save_game()


func to_menu() -> void:
	if in_cave:
		_set_cave(false)
	if vehicles.flying:
		vehicles.stop_drone()
	if player.driving:
		vehicles.toggle_drive()
	GameState.save_game()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
