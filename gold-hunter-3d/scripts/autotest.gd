class_name AutoTest
extends RefCounted
## Başsız (headless) özellik testleri: `godot --headless -- --autotest`
## Her sistem ayrı ayrı gerçek oyun kodu üzerinden çalıştırılır ve doğrulanır.

var m
var passed := 0
var failed := 0


func check(name: String, ok: bool, detail := "") -> void:
	if ok:
		passed += 1
		print("[TEST] GEÇTİ  ", name, "  ", detail)
	else:
		failed += 1
		print("[TEST] KALDI  ", name, "  ", detail)


func frames(n: int) -> void:
	for i in n:
		await m.get_tree().process_frame


func place(x: float, z: float, yaw := 0.0) -> void:
	m.player.global_position = Vector3(x, m.world.height_at(x, z) + 0.3, z)
	m.player.velocity = Vector3.ZERO
	m.player.yaw = yaw
	m.player._sway = 0.0


func first_of(type: String) -> Dictionary:
	for t in m.world.targets:
		if t["type"] == type and not t["found"]:
			return t
	return {}


func run(main) -> void:
	m = main
	var w: World = m.world
	m.npcs.set_physics_process(false)   # rakipler testlerde elle adımlanır (tekrarlanabilirlik)
	GameState.add_money(50000)
	m.ui.close_all()
	await frames(5)

	# 1) Açık dünya içeriği
	check("Dünya: akarsu/mağara/kulübe/harabe", w.get_node_or_null("River") != null and w.get_node_or_null("Cave") != null \
		and w.get_node_or_null("Hut") != null and w.get_node_or_null("Ruins") != null)
	check("Dünya: LOD ağaç bölgeleri", w.tree_lod.size() >= 8, "%d bölge" % w.tree_lod.size())
	check("Dünya: yeraltı boşlukları", w.voids.size() >= 6, "%d boşluk" % w.voids.size())
	var rz := World.river_z(0.0)
	check("Akarsu yatağı kazılamaz", w.dig(Vector3(0, 0, rz), 0.3, 2.0) == "water")
	check("Akarsu yatağı alçak", w.base_height_at(0, rz) < w.base_height_at(0, rz + 10.0) - 0.5,
		"%.2f < %.2f" % [w.base_height_at(0, rz), w.base_height_at(0, rz + 10.0)])

	# 2) Gece-gündüz ve hava
	m.atmo.auto_time = false
	GameState.time_of_day = 12.0
	m.atmo._process(0.016)
	var day_e: float = m.sun.light_energy
	GameState.time_of_day = 23.0
	m.atmo._process(0.016)
	check("Gece-gündüz: öğlen güneş > gece", day_e > 0.6 and not m.sun.visible, "öğlen=%.2f" % day_e)
	check("Gece: el feneri otomatik açılır", m.player.flashlight.visible)
	m.atmo.set_weather("yagmur")
	for i in 60:
		m.atmo._process(0.5)
	check("Hava: yağmur parçacıkları ve sis", m.atmo.rain.emitting and m.atmo.cur_rain > 0.8 and m.env.fog_density > 0.015,
		"yağmur=%.2f sis=%.3f" % [m.atmo.cur_rain, m.env.fog_density])
	m.atmo.set_weather("acik")
	for i in 60:
		m.atmo._process(0.5)
	GameState.time_of_day = 11.0
	m.atmo._process(0.016)
	check("Hava: açığa döner", not m.atmo.rain.emitting and m.player.flashlight.visible == false)

	# 3) Dedektör ayrımı (her metal türü)
	for typ in ["civi", "teneke", "sikke", "yuzuk", "gumus"]:
		var t := first_of(typ)
		var above: Dictionary = w.signal_at(w.target_pos(t) + Vector3(0, t["depth"] + 0.05, 0), 2.6, 0.85)
		GameState.detector = "dm3"
		var r1: Dictionary = m.classify(t, 0.95)
		GameState.detector = "gh1"
		var errs := []
		for k in 20:
			m._time = k * 0.37
			errs.append(absf(m.classify(t, 0.5)["vdi"] - World.TYPES[typ]["vdi"]))
		var gh1_err: float = errs.max()
		var metal: String = World.METAL_NAMES[World.TYPES[typ]["metal"]]
		check("Ayrım: %s" % t["name"], above["t"] == t and above["s"] > 0.5 and r1["guess"].begins_with(metal) \
			and absi(r1["vdi"] - World.TYPES[typ]["vdi"]) <= 3 and gh1_err > 2.0,
			"DeepMax: '%s' VDI %d | GH-1 en büyük hata %.0f" % [r1["guess"], r1["vdi"], gh1_err])
	GameState.detector = "gh1"
	# Mineral sahte sinyali
	var mn: Dictionary = w.minerals[0]
	var mp := w.target_pos(mn) + Vector3(0, mn["depth"] + 0.05, 0)
	var s_gh1: float = w.signal_at(mp, 1.3, 0.25)["s"]
	var s_dm3: float = w.signal_at(mp, 2.6, 0.85)["s"]
	check("Mineral sahte sinyal + filtre", s_gh1 > 0.3 and s_dm3 < s_gh1 * 0.5, "GH-1=%.2f DeepMax=%.2f" % [s_gh1, s_dm3])

	# 4) Katmanlı kazı + animasyon + enerji/dayanıklılık
	GameState.upgrades["shovel"] = 3
	var spot := Vector2(-20, -5)
	place(spot.x, spot.y + 1.0)
	await frames(2)
	var e0 := GameState.energy
	var d0: float = GameState.durability["shovel"]
	m.do_dig()
	check("Kazı animasyonu başladı (kürek)", m.player.swinging and m.player.shovel.visible)
	await m.get_tree().create_timer(0.8).timeout
	var cp: Vector3 = m.coil_pos()
	check("Kazı: arazi değişti, enerji ve dayanıklılık düştü", w.hole_depth_at(cp.x, cp.z) > 0.05 and GameState.energy < e0 \
		and GameState.durability["shovel"] < d0, "çukur=%.2f enerji %.0f→%.0f" % [w.hole_depth_at(cp.x, cp.z), e0, GameState.energy])
	GameState.energy = 100.0
	for i in 40:
		var dd := w.hole_depth_at(cp.x, cp.z)
		var layer := World.layer_index(dd)
		if layer == 2:
			break
		m._dig_hit(cp, GameState.dig_step() / World.LAYERS[layer]["hard"], "shovel", layer)
	var deep := w.hole_depth_at(cp.x, cp.z)
	m.do_dig()
	check("Katmanlar: ana kayada kürek reddedilir", deep >= 1.6 and not m.player.swinging and "kaya" in m.ui.msg_lbl.text, "derinlik %.2f" % deep)
	GameState.has_pickaxe = true
	GameState.tool = "pickaxe"
	m.do_dig()
	check("Kazma animasyonu", m.player.swinging and m.player.pickaxe.visible)
	await m.get_tree().create_timer(0.8).timeout
	check("Kazma ana kayayı kazar", w.hole_depth_at(cp.x, cp.z) > deep + 0.05, "%.2f → %.2f" % [deep, w.hole_depth_at(cp.x, cp.z)])
	check("Özel görev: derin kazı", GameState.special_done.has("deep"))
	GameState.tool = "shovel"
	place(-24, 4)
	await frames(2)
	GameState.energy = 1.0
	m.do_dig()
	check("Enerji bitince kazı engellenir", not m.player.swinging and "Enerji" in m.ui.msg_lbl.text)
	GameState.energy = 100.0

	# 5) Hedef bulma (gerçek kazı ile)
	var tc := first_of("sikke")
	place(tc["x"], tc["z"] + 1.0)
	await frames(2)
	var inv0 := GameState.inventory.size()
	var xp0 := GameState.xp
	for i in 30:
		var p: Vector3 = m.coil_pos()
		var l := World.layer_index(w.hole_depth_at(p.x, p.z))
		m._dig_hit(p, 0.3, "shovel", l)
		if tc["found"]:
			break
	check("Hedef kazıyla bulunur (XP + envanter)", tc["found"] and GameState.inventory.size() == inv0 + 1 and GameState.xp > xp0)

	# 6) Gradyometre: oda/tünel üstünde 9×9 zigzag
	GameState.has_gradiometer = true
	var hall_c := World.RUIN_CENTER + Vector2(0, 14)
	place(hall_c.x, hall_c.y + 2.0)
	var ok: bool = m.start_grad_scan(9, "zigzag", 14.0)
	check("Gradyometre ücretsiz (yeni oyunda var)", GameState.GRADIOMETER_PRICE == 0 and GameState.has_pickaxe)
	check("Tarama: Kâşif Kemal 3. şahıs kamerada görünür", ok and m.player.hero.visible and m.player.third_person and m.player.cam.position.z > 3.0)
	await frames(10)
	var y0 := 0.0
	var legs := 0.0
	for i in 20:
		await frames(1)
		y0 = maxf(y0, m.player.hero.body.position.y)
		legs = maxf(legs, absf(m.player.hero.leg_l.rotation.x))
	check("Karakter zıplayarak yürür (animasyon)", absf(legs) > 0.05 or y0 > 0.01, "bacak=%.2f gövde=%.2f" % [legs, y0])
	for i in 1200:
		await m.get_tree().physics_frame
		if m.scanning == null:
			break
	check("Tarama sonu sevinç zıplaması", m.player.hero.celebrating)
	await m.get_tree().create_timer(1.8).timeout
	check("Kamera birinci şahsa döner", not m.player.third_person and not m.player.hero.visible)
	var gs: Gradiometer = m.last_scan
	check("Zigzag tarama tamamlandı", gs != null and gs.complete and gs.samples == 81, "örnek=%d" % (gs.samples if gs else -1))
	var has_void := false
	for c in gs.clusters:
		if c["kind"] == "void":
			has_void = true
	check("Analiz: salon boşluğu tespit edildi", has_void, gs.report().split("\n")[3] if gs.report().split("\n").size() > 3 else "")
	check("Analiz paneli açıldı", m.ui.an_panel.visible)
	for mode in ["2d", "surface", "voxel"]:
		m.ui.an_view.set_mode(mode)
		await frames(2)
		check("Analiz modu %s içerik üretir" % mode, m.ui.an_view.content.get_child_count() > 1)
	m.ui.an_view.depth = 6
	m.ui.an_view.slice_on = true
	m.ui.an_view.rebuild()
	await frames(2)
	var mmi = m.ui.an_view.content.get_child(0)
	check("Kesit: yalnızca bir dikey düzlem", mmi is MultiMeshInstance3D and mmi.multimesh.instance_count == 9 * 6)
	var z0: float = m.ui.an_view.dist
	m.ui.an_view.zoom(0.5)
	check("Yakınlaştırma", m.ui.an_view.dist < z0)
	m.ui.an_view.slice_on = false
	m.ui.close_all()
	# 13×13 paralel, metal hedef üzerinde
	GameState.upgrades["scanner"] = 2
	var tk := first_of("kulce")
	place(tk["x"], tk["z"] + 0.8 + 6 * 0.5 + 0.8)
	ok = m.start_grad_scan(13, "parallel", 14.0)
	for i in 3000:
		await m.get_tree().physics_frame
		if m.scanning == null:
			break
	await m.get_tree().create_timer(1.8).timeout
	gs = m.last_scan
	var has_metal := false
	for c in gs.clusters:
		if c["kind"] == "metal":
			has_metal = true
	check("13×13 paralel tarama + metal tespiti", ok and gs.samples == 169 and gs.pattern == "parallel" and has_metal, gs.report().split("\n")[3])
	check("Modül Sv2: 9/11/13 seçenekleri açık", GameState.scan_sizes() == [9, 11, 13])
	m.ui.close_all()
	await lab_tests(gs)
	await quest_tests()
	dig_tests()
	await restore_tests()
	await company_tests()
	await photo_tests()
	await audio_tests()
	tutorial_tests()
	await sea_tests()
	await living_tests()
	await holo_tests()
	await fusion_tests()
	await diag_tests()
	await controls_tests()
	await moment_tests()
	await economy_tests()
	await ai_tests()
	await machine_tests()
	await civ_tests()

	# 7) Yeraltı odası, bulmaca, gizli oda
	var ch: Dictionary = w.chamber_target
	place(ch["x"], ch["z"] + 1.0)
	GameState.tool = "pickaxe"
	for i in 40:
		var p: Vector3 = m.coil_pos()
		var l := World.layer_index(w.hole_depth_at(p.x, p.z))
		m._dig_hit(p, 0.35, "pickaxe", l)
		if ch["found"]:
			break
	check("Oda kapağı bulundu, giriş oluştu", ch["found"] and w.entrance_node != null and GameState.special_done.has("chamber"))
	place(w.entrance_pos().x + 1.0, w.entrance_pos().z)
	m._update_interact()
	check("Etkileşim: Odaya İn", m.interact_kind == "enter")
	m.do_interact()
	await frames(3)
	check("Yeraltına inildi", m.in_cave and m.player.global_position.y < -55)
	var secret: Dictionary = m.underground.chests[3]
	m.player.global_position = secret["node"].global_position + Vector3(-1.2, 0.3, 0)
	m._update_interact()
	check("Gizli sandık bulmaca çözülmeden erişilemez", m.interact_kind != "chest")
	var presses := 0
	for i in 3:
		m.player.global_position = m.underground.pedestals[i]["pos"] + Vector3(0, 0.3, -1.0)
		m._update_interact()
		while GameState.puzzle_state[i] != Underground.SOLUTION[i] and presses < 20:
			m.do_interact()
			presses += 1
	check("Bulmaca çözüldü, özel görev", GameState.puzzle_solved and GameState.special_done.has("puzzle"), "%d hamle" % presses)
	await m.get_tree().create_timer(3.2).timeout
	check("Gizli kapı kaydı", m.underground.secret_door.position.y < -2.5)
	m.player.global_position = secret["node"].global_position + Vector3(-1.2, 0.3, 0)
	m._update_interact()
	m.do_interact()
	check("Gizli sandık: Kayıp Hazine Tacı koleksiyonda", secret["opened"] and GameState.collection.has("Kayıp Hazine Tacı"))
	m.player.global_position = m.underground.exit_pos
	m._update_interact()
	m.do_interact()
	check("Yüzeye dönüş", not m.in_cave)

	# 8) Ekonomi ve kariyer
	var lv := GameState.level()
	var price1000 := GameState.sell_price(1000)
	var money0 := GameState.money
	var n_items := GameState.inventory.size()
	var sold := GameState.sell_all()
	check("Satış merkezi + seviye bonusu", sold > 0 and GameState.money == money0 + sold and n_items > 0 and price1000 >= 1000 + mini(300, (lv - 1) * 30),
		"Sv%d, 1000→%d, satış %d" % [lv, price1000, sold])
	GameState.xp = 0
	check("Seviye 1'de GH-2 alınamaz", GameState.buy("gh2") == "Seviye 3 gerekli.")
	GameState.xp = GameState.xp_for(3)
	var r := GameState.buy("gh2")
	check("Seviye 3'te GH-2 satın alınır ve takılır", r == "OK" and GameState.detector == "gh2", r)
	GameState.durability["shovel"] = 40.0
	var rp := GameState.repair_price("shovel")
	check("Onarım", GameState.repair("shovel") and GameState.durability["shovel"] == 100.0, "%d Akçe" % rp)
	var q: Dictionary = GameState.daily[0]
	GameState.progress(q["type"], int(q["n"]))
	var m0 := GameState.money
	check("Günlük görev tamamla + ödül", GameState.claim_daily(0) and GameState.money == m0 + 150, q["text"])
	check("Özel görev ödülü", GameState.claim_special("puzzle") and not GameState.claim_special("puzzle"))

	# 9) Grafik ayarları
	for qi in 4:
		GameState.settings["quality"] = qi
		m.atmo.apply_settings()
		check("Kalite %s" % Atmosphere.QUALITY_NAMES[qi], m.sun.shadow_enabled == (qi >= 1) and is_equal_approx(m.atmo.base_scale, [0.65, 0.8, 1.0, 1.0][qi]))
	GameState.settings["fps"] = 30
	m.atmo.apply_settings()
	check("FPS sınırı 30", Engine.max_fps == 30)
	GameState.settings["fps"] = 60
	GameState.settings["quality"] = 1
	m.atmo.apply_settings()

	# 10) Kayıt / yükleme
	GameState.save_game()
	var snap := [GameState.money, GameState.xp, GameState.detector, GameState.puzzle_solved, GameState.collection.size(), GameState.has_gradiometer]
	GameState.money = -1
	GameState.xp = -1
	GameState.detector = "gh1"
	GameState.collection = []
	GameState.load_game()
	var after := [GameState.money, GameState.xp, GameState.detector, GameState.puzzle_solved, GameState.collection.size(), GameState.has_gradiometer]
	check("Kayıt/yükleme (Faz 2 alanları)", snap == after, str(after))
	check("Kazı haritası kaydı", GameState.decode_heights(World.VN * World.VN).size() == World.VN * World.VN)

	# 11) Nesne havuzu
	check("Parçacık havuzu (yeniden kullanım)", m.dirt_pool.size() == 6 and m.spark_pool.size() == 4)

	await phase3()

	# 12) Ana menü sahnesi
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	m.get_tree().root.add_child(menu)
	await frames(10)
	check("Ana menü yüklenir", menu.world != null and menu.cam != null)
	menu.queue_free()

	print("[TEST] SONUÇ: %d geçti, %d kaldı → %s" % [passed, failed, "BAŞARILI" if failed == 0 else "BAŞARISIZ"])
	GameState.reset_game()
	m.get_tree().quit(0 if failed == 0 else 1)


# ================= FAZ 3 TESTLERİ =================
func drone_tests() -> void:
	var v: Vehicles = m.vehicles
	var w: World = m.world
	var t0 := v.drone_time()
	GameState.money += 10000
	check("Drone paketi yükseltmesi: batarya ve hız artar", GameState.buy_upgrade("drone") and GameState.buy_upgrade("drone") and v.drone_time() > t0 and v.drone_speed() > 14.0)
	v.start_drone()
	await frames(2)
	check("Drone HUD açıldı (canlı kamera + batarya)", v.hud != null and "Batarya" in v.hud.info.text)
	# Termal: oda boşluğu üstü ile çevresi farklı
	var rc := World.RUIN_CENTER
	for vd in w.voids:
		var cc: Vector3 = vd["aabb"].get_center()
		if w.hole_depth_at(cc.x, cc.z) < 0.01 and w.volume_value(Vector3(cc.x, w.height_at(cc.x, cc.z) - 0.6, cc.z)) < -0.3:
			rc = Vector2(cc.x, cc.z)
			break
	check("Test noktası kazılmamış gömülü boşluk", w.hole_depth_at(rc.x, rc.y) < 0.01, str(rc))
	var room_t := DroneSensor.sample(w, "thermal", rc.x, rc.y, 13.0, [])
	var open_t := DroneSensor.sample(w, "thermal", rc.x + 25.0, rc.y + 25.0, 13.0, [])
	var night_room := DroneSensor.sample(w, "thermal", rc.x, rc.y, 2.0, [])
	var night_open := DroneSensor.sample(w, "thermal", rc.x + 25.0, rc.y + 25.0, 2.0, [])
	check("Termal: gömülü oda gündüz serin, gece ılık", room_t < open_t and night_room > night_open, "gündüz %.2f/%.2f gece %.2f/%.2f" % [room_t, open_t, night_room, night_open])
	check("Termal: canlılar sıcak görünür", DroneSensor.sample(w, "thermal", 0, 0, 13.0, [Vector2(0, 0)]) > 0.85)
	var ndvi_room := DroneSensor.sample(w, "multi", rc.x, rc.y, 13.0, [])
	var ndvi_open := DroneSensor.sample(w, "multi", rc.x + 25.0, rc.y + 25.0, 13.0, [])
	check("Multispektral: gömülü yapı üstünde bitki stresi", ndvi_room < ndvi_open - 0.1, "%.2f / %.2f" % [ndvi_room, ndvi_open])
	v.drone_mode = "thermal"
	v.drone.global_position = Vector3(rc.x, 40, rc.y)
	var r := DroneSensor.render(w, "thermal", rc, 13.0, [])
	check("Termal görüntü + ilgi noktası adayı", r["img"].get_width() == DroneSensor.RES and r["pois"].size() > 0, "%d aday" % r["pois"].size())
	v.hud.pois = r["pois"]
	var np := GameState.drone_pois.size()
	v.hud._mark()
	check("İlgi noktaları haritaya işlenir", GameState.drone_pois.size() > np)
	var ok_poi := false
	for q in GameState.drone_pois:
		if Vector2(q[0], q[1]).distance_to(rc) < 14.0:
			ok_poi = true
	check("İşaretlenen nokta gerçek gömülü yapının üstünde", ok_poi)
	v.hud._process(0.6)
	check("Algılayıcı görüntüsü ekranda", v.hud.sensor.visible and v.hud.sensor.texture != null)
	v.drone_mode = "camera"
	# Otomatik eve dönüş
	var home: Vector3 = m.player.global_position
	v.drone.global_position = Vector3(home.x + 40.0, 40.0, home.z)
	v.drone_left = 40.0 / v.drone_speed() + 3.0
	v._drone_step(0.1)
	check("Batarya azalınca otomatik eve dönüş başlar", v.returning)
	for i in 400:
		if not v.flying:
			break
		v._drone_step(0.05)
	check("Drone eve iner (batarya bitmeden)", not v.flying and v.hud == null)
	v.drone_mode = "camera"


func sea_tests() -> void:
	var sea: Sea = m.sea
	var hp: Vector3 = w_().harbor_pos()
	place(hp.x - 1.0, hp.z)
	m._update_interact()
	check("Göl kıyısında liman: Deniz Bölgesine Git", m.interact_kind == "sea_go")
	m.do_interact()
	await frames(2)
	check("Deniz bölgesine geçildi (HUD + iskele)", m.in_sea and sea.visible and m.sea_hud.visible and Sea.local(m.player.global_position).distance_to(Sea.DOCK) < 4.0)
	check("Deniz tabanı: sığ kıyı, derin hendek, batık şehir platosu", sea.depth_at(Sea.DOCK) < 1.5 and sea.depth_at(Sea.TRENCH) > 18.0 and absf(sea.depth_at(Sea.CITY) - 13.5) < 2.0,
		"%.1f / %.1f / %.1f m" % [sea.depth_at(Sea.DOCK), sea.depth_at(Sea.TRENCH), sea.depth_at(Sea.CITY)])
	# dalış takımı olmadan sınır ve oksijen
	var lp := Vector2(0, 5)
	m.player.global_position = Sea.to_world(lp, -1.5)
	m.player.velocity = Vector3.ZERO
	await m.get_tree().physics_frame
	m._process(0.016)
	check("Derin suda yüzme modu", m.player.swimming)
	m.player.global_position.y = -8.0
	sea.tick(0.016)
	check("Dalış takımı yokken 3 m sınırı", sea.diver_depth() <= Sea.SNORKEL_DEPTH + 0.01, "%.2f m" % sea.diver_depth())
	var o0 := sea.oxygen
	for i in 20:
		sea.tick(0.1)
	check("Su altında oksijen azalır", sea.oxygen < o0 - 1.5, "%.1f → %.1f" % [o0, sea.oxygen])
	GameState.money += 30000
	GameState.xp = GameState.xp_for(8)
	check("Dalış takımı, tekne, balon, ROV satın alınır", GameState.buy_equipment("dalis") == "OK" and GameState.buy_equipment("tekne") == "OK" \
		and GameState.buy_equipment("liftbag") == "OK" and GameState.buy_equipment("rov") == "OK" and GameState.liftbags == 1)
	check("Dalış takımıyla oksijen 180 sn, 30 m", sea.max_oxygen() == 180.0 and sea.max_dive_depth() == 30.0)
	sea.boat.visible = true
	# oksijen bitince bayılma, çanta kaybı
	var small = null
	for t in sea.targets:
		if not t["heavy"] and float(t["buried"]) == 0.0 and t["state"] == "bed":
			small = t
			break
	var r := sea.take_small(small)
	check("Küçük eser dalış çantasına", sea.bag.size() == 1 and small["state"] == "bag", r)
	m.player.global_position = Sea.to_world(lp, -5.0)
	sea.oxygen = 0.5
	sea.tick(1.0)
	check("Oksijen bitince bayılma: iskeleye, çanta dibe düşer", sea.bag.is_empty() and small["state"] == "bed" and Sea.local(m.player.global_position).distance_to(Sea.DOCK) < 4.0)
	# gömülü eser: kum açma
	var bur = null
	for t in sea.targets:
		if float(t["buried"]) > 0.0 and t["state"] == "bed":
			bur = t
			break
	var y0: float = bur["node"].global_position.y
	sea.take_small(bur)
	check("Gömülü eser: kum açılır, eser yükselir, su bulanır", bur["node"].global_position.y > y0 and sea.turbidity > 0.2)
	while float(bur["buried"]) > 0.0:
		sea.take_small(bur)
	# yüzeye çıkarma: çanta iskelede teslim
	var inv0 := GameState.inventory.size()
	sea.take_small(small)
	m.player.global_position = Sea.to_world(Sea.DOCK + Vector2(1.5, 0), 0.6)
	sea.tick(0.1)
	check("Çanta yüzeyde iskelede envantere geçer", GameState.inventory.size() == inv0 + 1 and small["state"] == "found" and GameState.sea["found"].has(int(small["id"])))
	# ağır eser: balon
	var heavy = null
	for t in sea.targets:
		if t["heavy"] and t["state"] == "bed":
			heavy = t
			break
	var rr := sea.attach_liftbag(heavy)
	check("Kaldırma balonu bağlanır", heavy["state"] == "rising" and GameState.liftbags == 0, rr)
	for i in 200:
		sea._process(0.1)
		if heavy["state"] == "floating":
			break
	check("Ağır eser yüzeye çıkar ve yüzer", heavy["state"] == "floating" and heavy["node"].global_position.y > -0.2)
	# tekne + sonar
	sea.boat_lp = Vector2(-30, -10)
	sea.boat_yaw = -PI / 2
	sea.board(true)
	check("Tekneye binildi (tekne kamerası)", sea.driving and sea._boat_cam.current)
	var r0 := sea.revealed_ratio()
	sea.sonar_on = true
	for i in 120:
		sea.drive_boat(0.1, Vector2(0, -1))
	check("Tekne ilerler ve multibeam sonar tabanı haritalar", sea.boat_lp.x > -25.0 and sea.revealed_ratio() > r0 + 0.02, "%.1f%% → %.1f%%" % [r0 * 100, sea.revealed_ratio() * 100])
	check("Sığa oturmaz: tekne derin suda kalır", sea.depth_at(sea.boat_lp) > 1.0)
	# heavy'yi tekneye al
	sea.boat_lp = Sea.local(heavy["node"].global_position) + Vector2(1.0, 0)
	var ik: Array = sea.interact_kind(m.player.global_position)
	check("Yüzen eser tekneye alınabilir", ik[0] == "load")
	var inv1 := GameState.inventory.size()
	sea.do_interact("load", ik[2])
	check("Ağır eser envantere", GameState.inventory.size() == inv1 + 1 and heavy["state"] == "found")
	# ROV
	sea.board(false)
	sea.board(true)
	var lr := sea.launch_rov()
	check("ROV indirildi (kamera + ışık)", sea.rov_on and sea.rov_cam.current, lr)
	var rp0 := sea.rov.global_position
	for i in 30:
		sea.rov_step(0.1, Vector2(0, -1), -1.0, 0.0)
	check("ROV hareket eder ve dibe iner, tabanın altına girmez", sea.rov.global_position.distance_to(rp0) > 3.0 and sea.rov.global_position.y >= sea.floor_y(Sea.local(sea.rov.global_position)) + 0.3)
	for i in 400:
		sea.rov_step(0.1, Vector2(0, -1), 0.0, 0.0)
	check("ROV kablo boyunu aşmaz", Sea.local(sea.rov.global_position).distance_to(sea.boat_lp) <= Sea.ROV_TETHER + 0.01)
	sea.recall_rov()
	check("ROV geri çağrıldı, tekne kamerası", not sea.rov_on and sea._boat_cam.current)
	sea.board(false)
	# 3D taban haritası
	m.sea_hud.open_map()
	await frames(2)
	check("Deniz tabanı 3D haritası yalnız taranan alandan kurulur", m.sea_hud.map_view.visible and m.sea_hud.map_view.pivot.get_child_count() >= 1)
	m.sea_hud.map_view.visible = false
	# su altı görünümü
	m.player.global_position = Sea.to_world(Vector2(0, 5), -6.0)
	m.player.cam.current = true
	sea.tick(0.016)
	m.atmo._apply_time(false)
	check("Su altı: sis ve ışık sönümü + ekran efekti", m.atmo.underwater > 3.0 and m.env.fog_density > 0.04)
	m.sea_hud._process(0.016)
	check("Su altı ekran efekti görünür", m.sea_hud.overlay.visible)
	# el sonarı
	var hs := sea.hand_sonar(Sea.to_world(Sea.WRECK + Vector2(3, 0)))
	check("El sonarı gerçek hedefleri mesafe ve yönle verir", hs.size() > 0 and hs[0][0] < 18.0)
	# kayıt: haritalanan alan ve bulunanlar korunur
	GameState.save_game()
	var rev: PackedByteArray = GameState.decode_bytes(GameState.sea["revealed"], sea.revealed.size())
	check("Sonar haritası ve bulunan eserler kayda yazılır", rev == sea.revealed and GameState.sea["found"].size() >= 2)
	m.set_sea(false)
	check("Ana bölgeye dönüş (limanda)", not m.in_sea and not sea.visible and m.player.global_position.distance_to(hp) < 3.0 and not m.player.free_zone)
	GameState.money = 5000


func living_tests() -> void:
	var lw: LivingWorld = m.living
	var w := w_()
	# mevsimler
	lw.set_day(0)
	check("Yaşayan dünya: ilkbahar başlangıcı", lw.season_name() == "İlkbahar" and w.season_snow == 0.0)
	lw.set_day(9)
	await frames(1)
	var snowy := 0
	for i in 40:
		var c: Color = w._vertex_color(10 + i, 20, Vector3.UP)
		if c.r > 0.7 and c.g > 0.7 and c.b > 0.7:
			snowy += 1
	check("Kış: düz araziyi kar örter, ağaçlar karlı ton alır", lw.season_name() == "Kış" and snowy > 20 and (w.foliage_mat.get_shader_parameter("season_col") as Color).a > 0.3, "%d/40 karlı" % snowy)
	var ok_w := true
	for i in 60:
		if lw.pick_weather() in ["yagmur", "kum"]:
			ok_w = false
	check("Kışın hava seçimi: kar/tipi var, yağmur ve kum yok", ok_w and Atmosphere.WEATHERS.has("tipi"))
	m.atmo.set_weather("tipi")
	await frames(3)
	check("Tipi: kar parçacıkları ve beyaz sis", lw.snow.emitting and m.atmo.fog_tint.a > 0.5 and not lw.sand.emitting)
	lw.set_day(3)
	m.atmo.set_weather("kum")
	await frames(3)
	check("Yaz kum fırtınası: kum parçacıkları ve kahverengi sis", lw.sand.emitting and not lw.snow.emitting and m.atmo.fog_tint.r > m.atmo.fog_tint.b)
	lw.set_day(6)
	check("Sonbahar: arazi kızıllaşır", w.season_autumn == 1.0 and w.season_snow == 0.0)
	# yağmur birikintileri
	m.atmo.set_weather("yagmur")
	m.atmo.cur_rain = 1.0
	lw.wetness = 0.0
	for i in 30:
		lw._process(2.0)
	check("Yağmur suyu çukurlarda birikir", lw.puddle_spots.size() > 5 and lw.puddle_count() > 0 and lw.puddles.visible, "%d nokta, ıslaklık %.2f" % [lw.puddle_spots.size(), lw.wetness])
	m.atmo.set_weather("acik")
	m.atmo.cur_rain = 0.0
	for i in 200:
		lw._process(2.0)
	check("Güneşte birikintiler kurur", lw.wetness < 0.05 and lw.puddle_count() == 0)
	# deprem: heyelan, yarık, mağara bağlantısı
	var before := w.heights.duplicate()
	var sum0 := 0.0
	for h in before:
		sum0 += h
	var nt := w.targets.size()
	var res: Dictionary = lw.quake(Vector2(-20, 20), 4.0)
	var changed := 0
	var sum1 := 0.0
	for i in w.heights.size():
		sum1 += w.heights[i]
		if absf(w.heights[i] - before[i]) > 0.01:
			changed += 1
	check("Deprem heyelanı araziyi değiştirir (hacim korunur)", res["slide"] > 0.5 and changed > 20 and absf(sum1 - sum0) < 0.05, "%.1f m³, %d hücre, Δ%.3f" % [res["slide"], changed, sum1 - sum0])
	check("Deprem yeni yarık bölgesi açar (yeni hedef)", not res["fissure"].is_empty() and w.targets.size() > nt and w.has_node("Fissure%d" % int(res["fissure"]["id"])))
	check("Deprem mağara bağlantısını değiştirir (dip duvar çöker, galeri açılır)", res["cave_opened"] and GameState.living["cave_open"] and w.cave_end_wall == null and lw.cave_ext != null)
	var vault_ok := false
	for t in w.targets:
		if int(t["id"]) == LivingWorld.CAVE_VAULT_ID:
			vault_ok = true
	check("Yeni galeride kristal sandık hedefi", vault_ok)
	check("Kamera sarsıntısı başlar", lw.shake > 0.0)
	# kalıcılık
	GameState.save_game()
	var txt := FileAccess.get_file_as_string(GameState.SAVE_PATH)
	var d: Dictionary = JSON.parse_string(txt)
	var hs: PackedFloat32Array = GameState.decode_heights(w.heights.size())
	check("Dünya değişiklikleri kayda yazılır (olaylar, yarıklar, mağara, arazi)", d["living"]["events"].size() >= 1 and d["living"]["fissures"].size() >= 1 and d["living"]["cave_open"] and hs == w.heights)
	lw.set_day(0)
	m.atmo.set_weather("acik")
	lw.shake = 0.0
	m.player.cam.h_offset = 0.0
	m.player.cam.v_offset = 0.0


func make_scan(tname: String, n: int) -> Gradiometer:
	var t := first_of(tname)
	var g := Gradiometer.new()
	g.setup(Vector3(t["x"], 0, t["z"] + 0.8 + (n - 1) * 0.25 + 0.8), 0.0, n, "parallel", 0.02, w_())
	for i in g.path.size():
		g.record(i, w_())
	g.finish(w_())
	return g


func holo_tests() -> void:
	var saved := GameState.saved_scans.duplicate()
	GameState.saved_scans.clear()
	m.ui.open_holo()
	await frames(2)
	var hr: HoloRoom = m.ui.holo
	var lab_btn := false
	for c in hr.side.get_children():
		if c is Button and c.text == "Laboratuvarı Aç":
			lab_btn = true
	check("Holo oda: kayıt yoksa sahte hologram yok, Lab'a yönlendirir", hr.visible and hr.scan_a == null and hr.voxel_count() == 0 and lab_btn)
	var ga := make_scan("kulce", 11)
	var gb := make_scan("kulce", 11)
	GameState.saved_scans.append(LabData.serialize(ga, "Külçe A"))
	GameState.saved_scans.append(LabData.serialize(gb, "Külçe B"))
	hr.idx_a = 0
	hr.open(m)
	await frames(2)
	check("Holo oda: kayıtlı taramadan hologram (arazi + yeraltı voksel)", hr.scan_a != null and hr.terrain_mesh != null and hr.voxel_count() > 0, "%d voksel" % hr.voxel_count())
	var terr_ok := hr.terrain_samples.size() > 4
	for smp in hr.terrain_samples:
		if absf(w_().height_at(smp[0], smp[1]) - smp[2]) > 0.001 or absf((smp[3] - HoloRoom.HOLO_Y) / hr.k + hr.center.y - smp[2]) > 0.01:
			terr_ok = false
	check("Hologram arazisi oyun dünyası yüksekliklerinden (ölçekli)", terr_ok)
	var expect := LabData.anomalies(hr.scan_a.volume, hr.scan_a.size, Gradiometer.LAYERS, HoloRoom.THR)
	var metal := false
	for a in hr.anoms:
		if a["kind"] == "metal":
			metal = true
	check("Anomaliler taramanın kendi verisinden (metal hedef dahil)", hr.anoms.size() == expect.size() and hr.markers.size() == hr.anoms.size() and metal)
	hr.toggle_band(0)
	check("Derinlik katmanı kapatılır / açılır", not hr.band_nodes[0].visible and hr.band_nodes[1].visible)
	hr.toggle_band(0)
	var y0: float = hr.holo.rotation.y
	hr._process(0.5)
	var sw0: float = hr.scan_line.position.x
	hr._process(0.5)
	check("Hologram döner, tarama çizgisi hareket eder", hr.holo.rotation.y != y0 and hr.scan_line.position.x != sw0)
	var d0: float = hr.cam_dist
	hr.select_anomaly(0)
	for i in 40:
		hr._process(0.05)
	check("Anomali seçilince kamera yakınlaşır + sonuç yazılır/okunur", hr.cam_dist < d0 * 0.6 and "Anomali 1" in hr.info.text and "Derinlik" in hr.subtitle.text)
	var rep := hr.report()
	check("Oyun içi analiz raporu (kurgusal, tarama verisinden)", "kurgusal" in rep and ("%d anomali" % hr.anoms.size()) in rep)
	hr.set_compare(1)
	await frames(1)
	check("Çoklu tarama karşılaştırması", hr.scan_b != null and "Karşılaştırma" in hr.info.text)
	var btns := 0
	for c in hr.side.get_children():
		if c is Button or c is HBoxContainer:
			btns += 1
	check("Holo kontrol paneli dolu (boş menü yok)", btns >= 6)
	hr.close()
	m.ui.open_hq()
	var has_btn := false
	for c in m.ui.hq_list.get_child(0).get_children():
		if c is Button and c.text == "Holografik Analiz":
			has_btn = true
	check("Kâşif Merkezi'nde Holografik Analiz düğmesi", has_btn)
	m.ui.close_all()
	GameState.saved_scans = saved


func fusion_tests() -> void:
	var w := w_()
	var eq0: Array = GameState.equipment.duplicate()
	var dr0: int = GameState.upgrades["drone"]
	var hist0: Array = GameState.fusion_history.duplicate()
	GameState.fusion_history.clear()
	for e in ["gpr", "rezistivite", "sismik", "tekne"]:
		GameState.equipment.erase(e)
	GameState.upgrades["drone"] = 0
	var tk := first_of("kulce")
	var r0 := ScanCenter.survey(w, Vector3(tk["x"], 0, tk["z"]), 0.0, 1)
	check("Füzyon: ekipmansız yalnız manyetik sensör", r0["sensors"] == ["mag"])
	for e in ["gpr", "rezistivite", "sismik"]:
		GameState.equipment.append(e)
	GameState.upgrades["drone"] = 1
	var r := ScanCenter.survey(w, Vector3(tk["x"], 0, tk["z"]), 0.0, 2)
	check("Füzyon: 5 kara sensörü, sonar karada yok", r["sensors"].size() == 5 and not r["sensors"].has("sonar"))
	r["fusion"] = ScanCenter.fusion(r)
	var cls := ScanCenter.classify(r)
	var metal_near := false
	for c in cls:
		if c["label"] == "Metal kütle" and Vector2(c["wx"] - tk["x"], c["wz"] - tk["z"]).length() < 2.0:
			metal_near = true
	check("Otomatik sınıflandırma: külçe = metal kütle (doğru konum)", metal_near, str(cls.map(func(c): return c["label"])))
	# boşluk: yeraltı odası
	var va: AABB = w.voids[0]["aabb"]
	var vc := va.get_center()
	var rv := ScanCenter.survey(w, Vector3(vc.x, 0, vc.z), 0.0, 3)
	rv["fusion"] = ScanCenter.fusion(rv)
	var void_ok := false
	for c in ScanCenter.classify(rv):
		if "boşluk" in c["label"] or "Oda" in c["label"] or "Tünel" in c["label"]:
			void_ok = true
	check("Otomatik sınıflandırma: yeraltı odası boşluk olarak", void_ok)
	# sensör karakteri: termal derini görmez, GPR ıslakta söner
	var c_deep := {"metal": 0.0, "void": 1.0, "mineral": 0.0, "water": 0.0, "depth": 4.0}
	check("Termal yalnız sığ, sismik derini görür", ScanCenter.sensor_value("therm", c_deep, 0.0, false) < 0.01 and ScanCenter.sensor_value("seis", c_deep, 0.0, false) > 0.5)
	var c_mid := {"metal": 1.0, "void": 0.0, "mineral": 0.0, "water": 0.0, "depth": 2.0}
	check("GPR ıslak zeminde zayıflar", ScanCenter.sensor_value("gpr", c_mid, 1.0, false) < ScanCenter.sensor_value("gpr", c_mid, 0.0, false) * 0.6)
	# panel + kayıt
	place(tk["x"], tk["z"] + 1.0)
	GameState.battery = 100.0
	m.ui.open_fusion()
	await frames(1)
	var fc: ScanCenter = m.ui.fusion
	var msg := fc.survey_here()
	check("Arazide tarama: kayıt + batarya", msg.begins_with("Füzyon taraması tamam") and GameState.fusion_history.size() == 1 and GameState.battery < 100.0, msg)
	check("3D hacim + kesit görüntüsü", fc.voxel_count() > 0 and fc.slice_rect.texture != null)
	var v0 := fc.voxel_count()
	fc.set_layer(6)
	check("Derinlik katmanı değişir (sığ katmanlar gizlenir)", fc.voxel_count() < v0)
	fc.set_channel("res")
	check("Kanal seçimi (rezistivite)", fc.channel == "res" and fc.channel_data() == fc.cur["data"]["res"])
	fc.set_channel("fusion")
	fc.set_section(8)
	check("Etkileşimli düşey kesit", fc.section_row == 8 and fc.slice_rect.texture.get_height() == ScanCenter.LAYERS)
	fc.set_section(-1)
	fc.set_layer(0)
	var back := ScanCenter.unpack(GameState.fusion_history[0])
	check("Kayıt sıkıştırma birebir", back["data"]["mag"] == fc.cur["data"]["mag"])
	# geçmiş karşılaştırma: hedef bulununca alan değişir
	tk["found"] = true
	fc.survey_here()
	tk["found"] = false
	var rep := ScanCenter.ai_report(fc.cur, fc.cur["cls"], fc._prev_same_area())
	check("YZ raporu kurgusal + geçmiş karşılaştırma değişimi bulur", "kurgusal" in rep and "değişti — " in rep, rep.split("\n")[-1])
	var has_btn := false
	for c in m.ui.scan_row2.get_children():
		if c is Button and c.text == "Füzyon":
			has_btn = true
	check("Arazide Füzyon düğmesi", has_btn)
	m.ui.close_all()
	GameState.equipment = eq0
	GameState.upgrades["drone"] = dr0
	GameState.fusion_history = hist0


func diag_tests() -> void:
	var dg: DiagPanel = m.ui.diag
	dg.open(m)
	await frames(2)
	var mt := dg.metrics()
	check("Tanılama: FPS, RAM, CPU, fizik ölçümleri (motor monitörlerinden)", mt["ram_mb"] > 1.0 and mt["cores"] >= 1 and mt["nodes"] > 100 and "FPS" in dg.live.text and "Fizik" in dg.live.text, "RAM %.0f MB, %d düğüm" % [mt["ram_mb"], mt["nodes"]])
	check("Tanılama: yüklü bölgeler + aktif YZ", dg.regions().size() >= 3 and "NPC" in dg.ai_summary())
	GameState.save_game()
	var sv := dg.check_save()
	check("Kayıt bütünlüğü denetimi: sağlam", sv.begins_with("KAYIT BÜTÜNLÜĞÜ: SAĞLAM"), sv.replace("\n", " | "))
	# bozuk kayıt algılanır (geçici kopya üzerinde)
	var orig := FileAccess.get_file_as_string(GameState.SAVE_PATH)
	var f := FileAccess.open(GameState.SAVE_PATH, FileAccess.WRITE)
	f.store_string("{bozuk")
	f.close()
	var bad := dg.check_save()
	f = FileAccess.open(GameState.SAVE_PATH, FileAccess.WRITE)
	f.store_string(orig)
	f.close()
	check("Bozuk kayıt algılanır (kayıt geri yazıldı)", bad.begins_with("HATA") and FileAccess.get_file_as_string(GameState.SAVE_PATH) == orig)
	var c := dg.self_test_counts()
	check("Oyun içi otomatik testler çalışır ve geçer", c.y >= 8 and c.x == c.y, "%d/%d" % [c.x, c.y])
	check("Hata günlüğü kayıtları gösterir", "Oyun içi günlük" in dg.show_log() and DiagPanel.events.size() >= 2)
	var btn := false
	for b in m.ui.settings_modal.get_node("V").get_children():
		if b is Button and b.text == "Geliştirici Tanılama Paneli":
			btn = true
	check("Ayarlarda tanılama düğmesi", btn)
	dg.visible = false


func controls_tests() -> void:
	var c: Controls = m.controls
	var pl: Player = m.player
	var set0: Dictionary = GameState.settings.duplicate(true)
	var vs: Vector2 = m.get_viewport().get_visible_rect().size
	# otomatik cihaz profili
	var pf := Controls.detect_profile()
	check("Otomatik cihaz profili (çekirdek/GPU/ekrandan)", pf["quality"] >= 0 and pf["quality"] <= 3 and pf["fps"] in [30, 60] and str(GameState.settings["profile"]) != "", pf["name"])
	# 120 FPS
	GameState.settings["fps"] = 120
	m.atmo.apply_settings()
	check("120 FPS seçeneği uygulanır", Engine.max_fps == 120)
	GameState.settings["fps"] = 60
	m.atmo.apply_settings()
	# solak düzen
	GameState.settings["left_hand"] = true
	c.apply_layout()
	await frames(2)
	check("Solak düzen: joystick sağda, düğmeler solda", c.joy_rest().x > vs.x * 0.5 and m.ui.action_box.global_position.x < vs.x * 0.5 and c.joy_zone(Vector2(vs.x - 150, vs.y - 150)) and not c.joy_zone(Vector2(150, vs.y - 150)))
	GameState.settings["left_hand"] = false
	c.apply_layout()
	# joystick boyutu
	GameState.settings["joy_size"] = 1.4
	c.apply_layout()
	m.ui.joystick.begin(Vector2(200, 500))
	m.ui.joystick.move(Vector2(200 + 85 * 1.4, 500))
	check("Joystick boyutu ayarlanır (tam itiş yarıçapı büyür)", absf(m.ui.joystick.value().x - 1.0) < 0.01 and m.ui.joystick.scale_r == 1.4)
	m.ui.joystick.finish()
	GameState.settings["joy_size"] = 1.0
	c.apply_layout()
	# düğme taşıma (düzen düzenleyici)
	c.begin_edit()
	var bp: Vector2 = m.ui.action_box.global_position + Vector2(20, 20)
	var t := InputEventScreenTouch.new()
	t.pressed = true
	t.position = bp
	c.edit_input(t)
	var dr := InputEventScreenDrag.new()
	dr.position = Vector2(300, 200)
	c.edit_input(dr)
	t.pressed = false
	c.edit_input(t)
	var jt := InputEventScreenTouch.new()
	jt.pressed = true
	jt.position = c.joy_rest()
	c.edit_input(jt)
	var jd := InputEventScreenDrag.new()
	jd.position = Vector2(400, 500)
	c.edit_input(jd)
	jt.pressed = false
	c.edit_input(jt)
	c.end_edit()
	await frames(1)
	check("Düğmeler ve joystick sürüklenerek taşınır (kalıcı ayar)", m.ui.action_box.global_position.distance_to(Vector2(280, 180)) < 2.0 and c.joy_rest().distance_to(Vector2(400, 500)) < 1.0 and GameState.settings["layout"].has("actions"))
	c.reset_layout()
	check("Düzen sıfırlanır", GameState.settings["layout"].is_empty() and c.joy_rest().x < vs.x * 0.5)
	# oto koşu + çömelme
	place(0, 0)
	pl.yaw = 0.0
	var p0 := pl.global_position
	pl.auto_run = true
	for i in 30:
		await m.get_tree().physics_frame
	var run_d := Vector2(pl.global_position.x - p0.x, pl.global_position.z - p0.z).length()
	pl.auto_run = false
	check("Otomatik koşu: joystick bırakılınca ileri gider", run_d > 1.0, "%.2f m" % run_d)
	pl.crouching = true
	p0 = pl.global_position
	pl.joy = Vector2(0, -1)
	pl.auto_run = true
	for i in 30:
		await m.get_tree().physics_frame
	var cr_d := Vector2(pl.global_position.x - p0.x, pl.global_position.z - p0.z).length()
	pl.auto_run = false
	check("Çömelme: yavaş yürür, baş alçalır", cr_d < run_d * 0.6 and pl.head.position.y < 1.2, "%.2f m" % cr_d)
	pl.crouching = false
	# kumanda düğme eşlemesi
	check("Kumanda: A zıpla, B çömel, LB oto-koş", c.pad_button(JOY_BUTTON_A) == "zıpla" and c.pad_button(JOY_BUTTON_B) == "çömel" and pl.crouching and c.pad_button(JOY_BUTTON_LEFT_SHOULDER) == "oto-koş" and pl.auto_run)
	pl.crouching = false
	pl.auto_run = false
	check("Kumanda yokken hareket vektörü sıfır", c.pad_move() == Vector2.ZERO)
	var gy := false
	for sp in m.ui.settings_modal.find_children("*", "SettingsPanel", true, false):
		for ch in sp.get_children():
			if ch is Label and "Jiroskop" in ch.text:
				gy = true
	check("Ayarlarda jiroskop, solak, joystick, kumanda satırları", gy)
	# tırmanma: duvara karşı ileri
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4, 2.0, 0.5)
	cs.shape = bs
	wall.add_child(cs)
	m.add_child(wall)
	place(10, 10)
	pl.yaw = 0.0
	pl.joy = Vector2.ZERO
	for i in 40:
		await m.get_tree().physics_frame
	var gy0 := pl.global_position.y
	wall.global_position = Vector3(10, gy0 + 1.0, 9.0)
	pl.joy = Vector2(0, -1)
	var climbed := false
	for i in 90:
		pl.joy = Vector2(0, -1)
		await m.get_tree().physics_frame
		if pl.climbing:
			climbed = true
	pl.joy = Vector2.ZERO
	check("Tırmanma: dik engele karşı ileri basınca yukarı çıkar", climbed and pl.global_position.y > gy0 + 0.5, "%.2f m" % (pl.global_position.y - gy0))
	wall.queue_free()
	GameState.settings = set0
	c.apply_layout()
	m.atmo.apply_settings()


func moment_tests() -> void:
	var tm: TreasureMoment = m.moment
	var t := first_of("sandik")
	var inv0 := GameState.inventory.size()
	m._on_found(t)
	await frames(2)
	check("Hazine anı: sinematik kamera + müzik + oyuncu kilitli", tm.active and tm.cam.current and tm.music.playing and m.player.frozen)
	var root: Node3D = tm.chest["node"]
	var y0 := root.global_position.y
	await m.get_tree().create_timer(1.0).timeout
	check("Sandık topraktan yavaşça yükselir", root.global_position.y > y0 + 0.2 and tm._phase == "rise")
	await m.get_tree().create_timer(1.2).timeout
	check("Kapak açılır, içi parlar, eşyalar verilir", tm._phase == "open" and tm.glow.light_energy > 0.5 and GameState.inventory.size() > inv0)
	var b: RigidBody3D = tm.loot[0]
	var by := b.global_position.y
	await m.get_tree().create_timer(1.0).timeout
	check("Fiziksel altın ve mücevherler saçılır (%d)" % tm.loot.size(), tm.loot.size() == TreasureMoment.COIN_N + TreasureMoment.GEM_N and absf(b.global_position.y - by) > 0.05)
	for i in 300:
		await frames(1)
		if not tm.active:
			break
	check("Toplanır, kamera oyuncuya döner", not tm.active and m.player.cam.current and not m.player.frozen and tm.collected > 0)
	var f := TreasureMoment.fanfare(3)
	check("Uygarlığa özgü prosedürel hazine müziği", f.data.size() > 100000 and TreasureMoment.fanfare(1).data != f.data)


func economy_tests() -> void:
	var ec := Economy.e()
	var gold := {"name": "Altın Külçe", "value": 1000, "kind": ""}
	var sea_it := {"name": "Batık Amfora", "value": 1000, "kind": "deniz"}
	check("Kategori ayrımı (altın / deniz / hurda / eser)", Economy.category(gold) == "altin" and Economy.category(sea_it) == "deniz" and Economy.category({"name": "Çivi", "value": 2}) == "hurda" and Economy.category({"name": "x", "value": 300, "kind": "eser"}) == "eser")
	ec["idx"]["altin"] = 1.0
	var p0 := Economy.price(gold)
	ec["idx"]["altin"] = 1.3
	check("Piyasa endeksi fiyatı değiştirir", Economy.price(gold) > p0 * 1.25)
	ec["idx"]["altin"] = 1.0
	Economy.on_sold(gold, 20000)
	check("Çok satış fiyatı düşürür (arz)", float(ec["idx"]["altin"]) < 1.0)
	GameState.equipment.append("tekne")
	var pv := Economy.price(sea_it)
	check("Liman Borsası: deniz buluntusuna bonus", Economy.set_hub("liman").begins_with("Satışlar") and Economy.price(sea_it) > pv)
	ec["hub"] = "vadi"
	GameState.money = 100000
	var m0 := GameState.money
	check("Bölge yatırımı", Economy.invest("liman").begins_with("Göl Limanı") and int(ec["inv"]["liman"]) == 1 and GameState.money < m0)
	Company.c()["rnd_done"].append("bobin")
	var dmsg := Economy.design("GH-Test", "buyuk", "cok", "karbon")
	check("Kendi dedektör modeli tasarlanır", dmsg.begins_with("GH-Test tasarlandı") and ec["models"].size() == 1, dmsg)
	var md: Dictionary = ec["models"][0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var d_cheap := 0
	var d_exp := 0
	for i in 20:
		md["price"] = int(md["unit_cost"]) * 1.2
		d_cheap += Economy.model_demand(md, rng)
		md["price"] = int(md["unit_cost"]) * 2.6
		d_exp += Economy.model_demand(md, rng)
	check("Talep fiyata bağlı (ucuz model daha çok satar)", d_cheap > d_exp, "%d / %d" % [d_cheap, d_exp])
	md["price"] = int(md["unit_cost"]) * 1.5
	var h0: int = ec["hist"].size()
	var mon0 := GameState.money
	GameState.add_money(-50)
	var msgs := Economy.new_day(int(ec["day"]) + 1)
	check("Gün dönümü: yatırım getirisi + cihaz satışı + geçmiş kaydı", ec["hist"].size() == h0 + 1 and int(ec["hist"][-1]["exp"]) >= 50 and int(md["sold"]) > 0 and GameState.money != mon0, str(msgs))
	check("Rakip şirketlerle pazar payı", float(ec["share"]) > 0.0 and float(ec["share"]) < 1.0)
	GameState.inventory.append({"name": "Altın Yüzük", "value": 220, "kind": "", "rarity": 0})
	var pe := Economy.price(GameState.inventory[-1])
	check("Satış piyasa fiyatıyla yapılır", GameState.sell_item(GameState.inventory.size() - 1) == pe)
	m.ui.hq_tab = "economy"
	m.ui.open_hq()
	await frames(2)
	check("Ekonomi sekmesi + grafikler", m.ui.econ_chart != null and m.ui.econ_chart.point_count() >= 1 and m.ui.econ_chart2.point_count() >= 1 and m.ui.hq_list.get_child_count() > 15)
	m.ui.hq_tab = "museum"
	m.ui.close_all()
	GameState.equipment.erase("tekne")


func ai_tests() -> void:
	var np: Npcs = m.npcs
	var veli: Dictionary = np.rivals[0]
	var sinan: Dictionary = np.rivals[1]
	GameState.relations.clear()
	# ilişki değişimi ve ruh hali
	AISocial.change("Sessiz Sinan", 70)
	check("İlişki ve ruh hali (Dost/Müttefik)", AISocial.mood("Sessiz Sinan") == "Müttefik" and AISocial.mood("Kara Veli") == "Nötr")
	AISocial.new_day(np)
	check("İlişkiler zamanla nötre döner", AISocial.rel("Sessiz Sinan") == 69)
	# davranış ağacı
	var pp: Vector3 = m.player.global_position
	check("BT: gece sabırlı rakip uyur, aceleci çalışır", np.think(sinan, pp, true) == "sleep" and np.think(veli, pp, true) == "work")
	var t := first_of("kulce")
	sinan["target"] = t
	check("BT: dost rakip oyuncunun yakınındaki hedefi bırakır", np.think(sinan, Vector3(t["x"], 0, t["z"]), false) == "yield")
	sinan["target"] = null
	AISocial.change("Kara Veli", -80)
	check("BT: düşman rakip yakında laf atar", np.think(veli, veli["node"].global_position + Vector3(2, 0, 0), false) == "taunt")
	# rakibi geçmek ilişkiyi bozar, itibar verir
	var rep0 := GameState.reputation
	var r0 := AISocial.rel("Sessiz Sinan")
	sinan["target"] = t
	sinan["state"] = "dig"
	np.on_player_found(t)
	check("Rakibin hedefini kapmak: ilişki −, itibar +", AISocial.rel("Sessiz Sinan") < r0 and GameState.reputation > rep0)
	sinan["target"] = null
	# tüccar kendi kararını verir
	Economy.e()["idx"]["deniz"] = 1.5
	AISocial.merchant_decide()
	check("Tüccar en pahalı kategoriyi arar ve limana gider", GameState.merchant["wanted"] == "deniz" and GameState.merchant["at_harbor"] and AISocial.routine_key("Tüccar Selim", 10.0) == "harbor")
	Economy.e()["idx"]["deniz"] = 1.0
	AISocial.merchant_decide()
	check("Günlük rutin: profesör sabah harabede, gece merkezde", AISocial.routine_key("Profesör Ayla", 9.0) == "ruins" and AISocial.routine_key("Profesör Ayla", 23.0) == "hq")
	var ayla: Dictionary = np.list[1]
	var ap: Vector2 = AISocial.place_pos("ruins", m)
	GameState.time_of_day = 9.0
	for i in 200:
		np._physics_process(0.1)
	check("NPC rutine göre yürür", Vector2(ayla["node"].global_position.x, ayla["node"].global_position.z).distance_to(ap) < 1.0)
	GameState.inventory.append({"name": "Altın Yüzük", "value": 220, "kind": "", "rarity": 0})
	var off: int = AISocial.merchant_offer(GameState.inventory[-1])
	var mon := GameState.money
	var msg := AISocial.sell_to_merchant(GameState.inventory.size() - 1)
	check("Tüccara satış: ilişkiye bağlı teklif", off > 0 and GameState.money == mon + off and AISocial.rel("Tüccar Selim") > 0, msg)
	# itibar görevleri
	GameState.reputation = 25
	var q := AISocial.start_rep_quest()
	GameState.inventory.append({"name": "Test Eseri", "value": 300, "kind": "eser", "rarity": 1})
	check("İtibara göre görev (teslim)", "teslim" in q and AISocial.rep_quest_ready())
	var c := AISocial.claim_rep_quest()
	check("İtibar görevi ödülü + itibar artışı", GameState.reputation > 25 and GameState.rep_quest.is_empty(), c)
	# dinamik diyalog
	GameState.weather = "kar"
	var dl: Array = np.dialog_for(ayla)
	var gift_opt := false
	var rq := false
	for o in dl[1]:
		if "Hediye" in o[0]:
			gift_opt = true
		if "İtibar görevi" in o[0]:
			rq = true
	check("Dinamik diyalog: hava + ilişki + itibar + yeni seçenekler", "Toprak dondu" in dl[0] and "İtibarın" in dl[0] and gift_opt and rq)
	GameState.weather = "acik"
	GameState.inventory.append({"name": "Paslı Çivi", "value": 2, "kind": "", "rarity": 0})
	var before := AISocial.rel("Neşeli Nermin")
	AISocial.give_gift("Neşeli Nermin")
	check("Hediye ilişkiyi artırır", AISocial.rel("Neşeli Nermin") > before)
	GameState.relations.clear()


func civ_tests() -> void:
	var cv: Civilizations = m.civs
	var w := w_()
	check("6 kayıp uygarlık alanı, her biri ayrı mimari", cv.sites.size() == 6 and Civilizations.ARCH.size() == 6)
	var ok := true
	for st in cv.sites:
		var p: Vector3 = st["pos"]
		if World.river_dist(p.x, p.z) < 8.0 or w.in_lake(p.x, p.z) or absf(p.x) > 62 or absf(p.z) > 62:
			ok = false
	check("Alanlar nehir/göl dışında, harita içinde", ok)
	check("Her uygarlığın kendi ortam müziği", Civilizations.ambient(0).data != Civilizations.ambient(4).data and Civilizations.ambient(2).loop_mode == AudioStreamWAV.LOOP_FORWARD)
	var st0: Dictionary = cv.sites[0]
	place(st0["pos"].x, st0["pos"].z + 6.0)
	await m.get_tree().create_timer(0.7).timeout
	check("Yaklaşınca keşif + müzik", Civilizations.flag("found", 0) and st0["music"].playing)
	place(st0["tablet"].x, st0["tablet"].z + 0.8)
	m._update_interact()
	check("Tablet etkileşimi", m.interact_kind == "civ_tab")
	m.do_interact()
	check("Tablet ekranı açılır (seçenekli)", m.ui.dialog_panel.visible and m.ui.dialog_body.get_child_count() >= 4)
	m.ui.close_all()
	check("Kasa önce kilitli", cv.open_vault(0, false).begins_with("Kasa kilitli"))
	check("Şifre: yanlış sözcük reddedilir", cv.solve_tablet(0, "YANLIS").begins_with("Yanlış") and not Civilizations.flag("tab", 0))
	check("Şifreleme tutarlı (Sezar)", Civilizations.encode(Civilizations.answer(0), 26 - Civilizations.shift(0) % 26) != "" and Civilizations.encode(Civilizations.encode("KAPI", 5), 21) == "KAPI")
	check("Tablet çözülür", cv.solve_tablet(0, Civilizations.answer(0)).begins_with("Tablet çözüldü") and Civilizations.flag("tab", 0))
	check("İkinci uygarlık mühürsüz kilitli", not Civilizations.unlocked(1) and cv.solve_tablet(1, Civilizations.answer(1)) == "Tablet kilitli.")
	var tg := Civilizations.target(0)
	for k in 3:
		for n in 6:
			if Civilizations.rings_of(0)[k] == tg[k]:
				break
			cv.turn_ring(0, k)
	check("Halka mekanizması çözülür, halkalar 3B döner", cv.mech_ok(0) and absf(st0["rings"][0].rotation.y - TAU * tg[0] / 6.0) < 0.01)
	var inv0 := GameState.inventory.size()
	var door: Node3D = st0["door"]
	var dy := door.position.y
	var msg := cv.open_vault(0, true)
	await frames(2)
	check("Kasa açılır: hazine anı + uygarlık müziği", Civilizations.flag("vault", 0) and m.moment.active, msg)
	for i in 400:
		await frames(1)
		if not m.moment.active:
			break
	var relic := false
	for it in GameState.inventory:
		if "Toprak Mührü" in str(it["name"]):
			relic = true
	check("Mühür + uygarlık eserleri verildi, kapı indi", relic and GameState.inventory.size() >= inv0 + 3 and door.position.y < dy - 1.0)
	check("Bağlı hikâye: sonraki uygarlık açıldı", Civilizations.unlocked(1))
	var money0 := GameState.money
	for i in range(1, 6):
		cv.solve_tablet(i, Civilizations.answer(i))
		var tgi := Civilizations.target(i)
		for k in 3:
			while Civilizations.rings_of(i)[k] != tgi[k]:
				cv.turn_ring(i, k)
		cv.open_vault(i, false)
	check("Altı mühür: Yıldız Kapısı final ödülü", Civilizations.opened_count() == 6 and Civilizations.s()["final"] and GameState.money >= money0 + 20000)
	GameState.save_game()
	var snap: Dictionary = GameState.civ.duplicate(true)
	GameState.load_game()
	check("Uygarlık ilerlemesi kaydedilir/yüklenir", Civilizations.opened_count() == 6 and str(GameState.civ["tab"]) == str(snap["tab"]))
	m.ui.hq_tab = "civ"
	m.ui.open_hq()
	check("Merkez 'Uygarlıklar' sekmesi dolu", m.ui.hq_list.get_child_count() >= 8)
	m.ui.close_all()
	m.ui.hq_tab = "museum"


func machine_tests() -> void:
	var mc: Machines = m.machines
	var pl: Player = m.player
	for id in Machines.DEFS:
		GameState.equipment.append("m_" + id)
	mc.refresh()
	check("İş makineleri parkta (5)", mc.nodes.size() == 5)
	GameState.money = 200000
	# ekskavatör: sür, yakıt yak, kepçe ile kaz
	var ex: Node3D = mc.nodes["ekskavator"]
	place(ex.global_position.x + 1.0, ex.global_position.z)
	m._update_interact()
	check("Makineye binme etkileşimi", m.interact_kind == "mach_on")
	var r := mc.enter("ekskavator")
	check("Ekskavatör çalışır, dış kamera", mc.cur == "ekskavator" and pl.driving and mc.chase_cam.current and mc.hud.visible, r)
	var f0: float = Machines.st("ekskavator")["fuel"]
	pl.yaw = 0.0
	pl.joy = Vector2(0, -1)
	for i in 60:
		pl.joy = Vector2(0, -1)
		await m.get_tree().physics_frame
	pl.joy = Vector2.ZERO
	await m.get_tree().physics_frame
	check("Sürüş yakıt harcar, makine oyuncuyu izler", float(Machines.st("ekskavator")["fuel"]) < f0 and ex.global_position.distance_to(pl.global_position) < 1.5)
	pl.global_position = Vector3(10, w_().height_at(10, 14) + 0.5, 14)
	for i in 3:
		await m.get_tree().physics_frame
	var bp: Vector3 = ex.global_position - ex.global_transform.basis.z * 3.6
	var h0 := w_().height_at(bp.x, bp.z)
	var er := mc.excavate()
	check("Kepçe ile büyük kazı", w_().height_at(bp.x, bp.z) < h0 - 0.2 and w_().last_removed > 2.0, er)
	mc.set_cab(true)
	check("Kabin içi kamera", pl.cam.current and mc.cab_view)
	mc.set_cab(false)
	mc.exit()
	check("Makineden inilir, konum kaydedilir", mc.cur == "" and not pl.driving and Machines.st("ekskavator")["pos"].size() == 4)
	# servis + parça yükseltme
	Machines.st("ekskavator")["cond"] = 20.0
	check("Arıza: bakım düşükse hız düşer", Machines.speed_mul("ekskavator") < float(Machines.DEFS["ekskavator"]["speed"]))
	var m0 := GameState.money
	check("Bakım + yakıt + motor yükseltme", mc.repair("ekskavator").ends_with("Akçe).") and mc.refuel("ekskavator").ends_with("Akçe).") and mc.upgrade("ekskavator", "motor").ends_with("seviye 1") and GameState.money < m0 and Machines.speed_mul("ekskavator") > float(Machines.DEFS["ekskavator"]["speed"]))
	# kamyon: fiziksel yük
	var tk: Node3D = mc.nodes["kamyon"]
	place(tk.global_position.x + 1.0, tk.global_position.z)
	mc.enter("kamyon")
	for i in 40:
		await m.get_tree().physics_frame
	check("Kamyon kasasında fiziksel sandıklar", mc.crates.size() >= 3 and mc.cargo_on_bed() == mc.crates.size(), "%d/%d truck=%s bed=%s crate=%s" % [mc.cargo_on_bed(), mc.crates.size(), str(tk.global_position), str(mc.bed.global_position), str(mc.crates[0].global_position)])
	var far := mc.deliver()
	check("Teslim noktası uzaktaysa teslim olmaz", "uzakta" in far)
	pl.global_position = Vector3(mc.site.x, w_().height_at(mc.site.x, mc.site.y) + 0.5, mc.site.y)
	for i in 5:
		await m.get_tree().physics_frame
	# ışınlama yükü geride bırakır (gerçek fizik) — test için yük teslim noktasında yeniden yüklenir
	for b in mc.crates:
		b.queue_free()
	mc.crates.clear()
	mc.spawn_cargo()
	for i in 30:
		await m.get_tree().physics_frame
	var onb := mc.cargo_on_bed()
	var dr := mc.deliver()
	check("Ekipman teslimatı: kasadaki sandık başına ödeme", dr.begins_with("Ekipman teslim edildi") and onb >= 3 and mc.crates.is_empty(), dr + " (kasada %d)" % onb)
	mc.exit()
	# vinç: yük kaldırma
	mc.spawn_cargo()
	var vc: Node3D = mc.nodes["vinc"]
	var hook: Node3D = vc.get_node("Boom/Hook")
	var c0: RigidBody3D = mc.crates[0]
	c0.global_position = hook.global_position + Vector3(0, -2.0, 0)
	place(vc.global_position.x + 1.0, vc.global_position.z)
	mc.enter("vinc")
	await m.get_tree().physics_frame
	var cr := mc.crane_toggle()
	for i in 10:
		await m.get_tree().physics_frame
	check("Vinç kancayla yük kaldırır", mc.hook_load == c0 and c0.global_position.distance_to(hook.global_position) < 1.5, cr)
	mc.crane_toggle()
	mc.exit()
	for b in mc.crates:
		b.queue_free()
	mc.crates.clear()
	# mobil lab
	var ml: Node3D = mc.nodes["mobil_lab"]
	place(ml.global_position.x + 1.0, ml.global_position.z)
	mc.enter("mobil_lab")
	GameState.battery = 20.0
	var lr := mc.action()
	check("Mobil laboratuvar: şarj + tarama merkezi", GameState.battery == 100.0 and m.ui.fusion.visible and mc.cur == "", lr)
	m.ui.close_all()
	m.ui.hq_tab = "machines"
	m.ui.open_hq()
	await frames(1)
	check("Merkez: Makineler sekmesi (yakıt/bakım/parça)", m.ui.hq_list.get_child_count() >= 11)
	m.ui.hq_tab = "museum"
	m.ui.close_all()
	Machines.st("kamyon")["fuel"] = 0.0
	place(tk.global_position.x + 1.0, tk.global_position.z)
	check("Yakıt bitince makine çalışmaz", "yakıt bitmiş" in mc.enter("kamyon") and mc.cur == "")


func w_() -> World:
	return m.world


func tutorial_tests() -> void:
	var tu: Tutorial = m.tutor
	GameState.tutorial_step = 0
	GameState.settings["tutorial"] = true   # ekran görüntüsü betiği ayarı kapatıp kaydetmiş olabilir
	m.ui.close_all()
	tu._snapshot()
	tu._process(0.1)
	var open_modals := []
	for mp in m.ui._modals():
		if mp.visible:
			open_modals.append(mp.name)
	check("Öğretici başlığı görünür", tu.banner.visible and "1/8" in tu.lbl.text,
		"%s · mağara=%s · modal=%s · foto=%s" % [tu.lbl.text, m.in_cave, str(open_modals), m.ui.photo.visible])
	GameState.stats["walk"] = float(GameState.stats["walk"]) + 11.0
	tu._process(0.1)
	check("Öğretici: yürüyünce sonraki adım", GameState.tutorial_step == 1)
	tu._process(0.1)
	check("Öğretici: sinyal yokken ilerlemez", GameState.tutorial_step == 1)
	m.cur_signal = 0.8
	tu._process(0.1)
	m.cur_signal = 0.0
	check("Öğretici: güçlü sinyalde ilerler", GameState.tutorial_step == 2)
	GameState.stats["sold"] = int(GameState.stats.get("sold", 0))
	GameState.tutorial_step = 7
	tu._snapshot()
	GameState.inventory.append({"name": "Test Sikkesi", "value": 50, "rarity": 0})
	GameState.sell_item(GameState.inventory.size() - 1)
	tu._process(0.1)
	check("Öğretici: satış adımı gerçek satışla tamamlanır", tu.done() and not tu.banner.visible)
	# uyarlanır yardım
	var r0 := GameState.detector_range()
	for i in Tutorial.EMPTY_DIGS:
		tu.on_dig(Vector3(-40, 0, -45))
	tu._process(0.1)
	check("Boş kazılar sonrası yardım seviye 1 (+%10 menzil)", tu.assist == 1 and GameState.detector_range() > r0 * 1.05)
	tu.since_find = Tutorial.ASSIST2_TIME + 1.0
	tu._process(0.1)
	var ht = tu.nearest_valuable()
	check("Uzun süre bulgu yoksa haritada gerçek hedef işaretlenir", tu.assist == 2 and ht != null and tu.hint_target == int(ht["id"]))
	tu.on_found()
	tu._process(0.1)
	check("Bulguda yardım sıfırlanır", tu.assist == 0 and GameState.detector_range() <= r0 * 1.001 and tu.hint_target == -1)
	GameState.battery = 10.0
	var recs := tu.recommendations()
	check("Öneri: düşük batarya", recs.size() > 0 and "Batarya" in recs[0])
	GameState.battery = 100.0
	GameState.settings["tutorial"] = false
	tu.since_find = Tutorial.ASSIST2_TIME + 1.0
	tu._process(0.1)
	check("Ayarla kapatılınca yardım ve başlık kapanır", tu.assist == 0 and not tu.banner.visible)
	GameState.settings["tutorial"] = true
	tu.since_find = 0.0


func audio_tests() -> void:
	var a: AudioDirector = m.audio
	var w: World = m.world
	check("Ayak sesi: çölde kum", a.surface_at(Vector3(World.DESERT.x, 0, World.DESERT.y)) == "sand")
	check("Ayak sesi: harabede çakıl", a.surface_at(Vector3(World.RUIN_CENTER.x + 3, 0, World.RUIN_CENTER.y)) == "gravel")
	var rz := 0.0
	for zz in range(-40, 40):
		if World.river_dist(0.0, float(zz)) < 2.0:
			rz = zz
			break
	check("Ayak sesi: akarsuda su", a.surface_at(Vector3(0, 0, rz)) == "water")
	check("Ayak sesi: çayırda çimen", a.surface_at(Vector3(-30, 0, -40)) in ["grass", "gravel"])
	var differ := true
	var b0: PackedByteArray = a.steps["grass"][0].data
	for sf in ["sand", "gravel", "stone", "water"]:
		if a.steps[sf][0].data == b0:
			differ = false
	check("Her yüzeyin sesi farklı", differ)
	place(World.DESERT.x, World.DESERT.y)
	m.player.velocity = Vector3(3, 0, 0)
	a._step_acc = 1.34
	for i in 3:
		await m.get_tree().physics_frame
	m.player.velocity = Vector3(3, 0, 0)
	a._process(0.1)
	check("Yürürken adım sesi çalar (konumsal 3D)", a.last_surface == "sand" and a.step_player is AudioStreamPlayer3D, a.last_surface)
	m.player.velocity = Vector3.ZERO
	# dinamik müzik
	m.cur_signal = 0.0
	GameState.time_of_day = 12.0
	place(-30, -40)
	for i in 60:
		a._process(0.1)
	var calm_t := a.tension.volume_db
	m.cur_signal = 1.0
	for i in 60:
		a._process(0.1)
	check("Dinamik müzik: güçlü sinyalde gerilim katmanı yükselir, tema kısılır", a.tension.volume_db > calm_t + 10.0 and a.music.volume_db < a.music_target + 0.5,
		"%.1f → %.1f dB" % [calm_t, a.tension.volume_db])
	m.cur_signal = 0.0
	GameState.settings["music"] = false
	for i in 120:
		a._process(0.1)
	check("Müzik kapatılabilir", a.music.volume_db <= -79.0 and a.tension.volume_db <= -79.0)
	GameState.settings["music"] = true
	check("Rakip kazısı için 3D ses kaynağı", a.rival_players.size() >= 1 or m.npcs.list.filter(func(r): return r["kind"] == "rival").size() == 0)
	GameState.settings["narration"] = true
	var spoke := a.narrate("Deneme")
	check("Anlatım: Türkçe ses yoksa sessizce atlanır", spoke == a.narration_available())
	GameState.settings["narration"] = false


func photo_tests() -> void:
	m.player.toggle_view()
	check("3. şahıs görünüm: karakter görünür", m.player.third_person and m.player.hero.visible and m.player.cam.position.z > 3.0)
	m.player.toggle_view()
	check("1. şahsa dönüş", not m.player.third_person and not m.player.hero.visible)
	var pm: PhotoMode = m.ui.photo
	pm.enter()
	await frames(2)
	var hud_hidden := true
	for c in m.ui.root.get_children():
		if c != pm and c.visible:
			hud_hidden = false
	check("Fotoğraf modu: arayüz gizli, serbest kamera", pm.visible and hud_hidden and pm.cam.current and m.player.frozen)
	var p0 := pm.cam.global_position
	var mv := InputEventMouseButton.new()
	mv.pressed = true
	mv.button_index = MOUSE_BUTTON_LEFT
	pm._gui_input(mv)
	var dr := InputEventMouseMotion.new()
	dr.relative = Vector2(120, 0)
	pm._gui_input(dr)
	pm._update_cam()
	check("Sürükleyince kamera yörüngede döner", pm.cam.global_position.distance_to(p0) > 1.0)
	pm.filter = 1
	pm._apply_filter()
	check("Sepya filtresi ortamı değiştirir", m.env.adjustment_enabled and m.env.adjustment_saturation == 0.0 and m.env.adjustment_color_correction != null)
	var path: String = await pm.take()
	if DisplayServer.get_name() == "headless":
		check("Fotoğraf: başsız modda görüntü yok, çökmeden reddedilir", path == "")
	else:
		check("Fotoğraf PNG olarak kaydedildi", path != "" and FileAccess.file_exists(path), path)
	pm.exit()
	await frames(1)
	check("Fotoğraf modundan çıkış: arayüz ve filtre geri", not pm.visible and m.ui.joystick.visible and not m.env.adjustment_enabled and m.player.cam.current and not m.player.frozen)


func company_tests() -> void:
	GameState.company = {}
	var hq0 := GameState.hq_level
	if GameState.hq_level < 2:
		GameState.money += 20000
		while GameState.hq_level < 2:
			GameState.buy_hq()
	GameState.money = 30000
	check("Şirket: işe alma", Company.hire("arkeolog") == "OK" and Company.hire("muhendis") == "OK" and Company.hire("isci") == "OK" and Company.hire("isci") == "OK")
	var sb0 := GameState.sell_bonus()
	check("Arkeolog satış bonusu verir", Company.staff("arkeolog") == 1 and sb0 >= 0.04)
	check("Ar-Ge başlar", Company.start_rnd("bobin") == "OK")
	var r0 := GameState.detector_range()
	var m0 := GameState.money
	var msgs: Array = []
	for d in 3:
		msgs += Company.new_day()
	check("Ar-Ge tamamlanır ve dedektör menzilini artırır", Company.has_rnd("bobin") and GameState.detector_range() > r0 * 1.1, str(msgs))
	check("Günlük gelir ve maaş gideri deftere işlenir", Company.c()["ledger"].size() >= 4 and GameState.money != m0)
	check("Görev için personel yetersizse reddedilir", Company.start_mission(2) != "OK")
	var inv0 := GameState.inventory.size()
	check("Uluslararası görev başlar, personel meşgul", Company.start_mission(0) == "OK" and Company.busy("isci") == 2 and Company.fire("isci") != "OK")
	msgs = Company.new_day()
	msgs += Company.new_day()
	check("Görev süresi dolunca sonuçlanır", Company.c()["missions"].is_empty() and msgs.size() > 0, str(msgs))
	# gün dönümü tespiti
	var d0 := int(Company.c()["day"])
	Company.c()["last_tod"] = 23.9
	GameState.time_of_day = 0.1
	Company.tick()
	check("Gece yarısı yeni gün işlenir", int(Company.c()["day"]) == d0 + 1)
	# ödenemeyen maaş
	GameState.money = 0
	var n0 := Company.total_staff()
	Company.new_day()
	check("Maaş ödenemezse bir çalışan ayrılır", Company.total_staff() == n0 - 1)
	check("Rakip sıralaması", Company.ranking().size() == 4)
	m.ui.hq_tab = "company"
	m.ui.open_hq()
	await frames(2)
	check("Şirket sekmesi içerik üretir", m.ui.hq_list.get_child_count() > 20)
	m.ui.close_all()
	GameState.money = 5000
	GameState.hq_level = hq0
	GameState.company = {}
	m.vehicles._build_hq()


func restore_tests() -> void:
	GameState.inventory.clear()
	GameState.add_item("Bakır Krallığı Bronz Kolyesi", 120, "eser", 0)
	var it: Dictionary = GameState.inventory[-1]
	var c: Dictionary = it["cond"]
	check("Yeni buluntu kirli ve paslı (bronz)", float(c["dirt"]) == 1.0 and float(c["rust"]) > 0.3)
	check("Kirli eşya restorasyon bekler", Restoration.needs(it))
	m.ui.open_inventory()
	await frames(1)
	m.ui.restore.open(0)
	await frames(2)
	var rp: RestorePanel = m.ui.restore
	check("Restorasyon paneli açıldı, model yüklendi", rp.visible and rp.viewer.model != null)
	var mi: MeshInstance3D = rp.viewer.model.get_child(0)
	var dirty_col: Color = mi.material_override.albedo_color
	var ev := InputEventMouseButton.new()
	ev.pressed = true
	ev.button_index = MOUSE_BUTTON_LEFT
	rp.viewer._gui_input(ev)
	for i in 60:
		var mv := InputEventMouseMotion.new()
		mv.relative = Vector2(14, 3)
		mv.position = Vector2(200, 150)
		rp.viewer._gui_input(mv)
	check("Fırçalama (sürükleme) kiri temizler ve renk değişir", float(c["dirt"]) < 0.1 and mi.material_override.albedo_color != dirty_col, "kir %.2f" % c["dirt"])
	rp.stage = "rust"
	rp._fill()
	rp.chem_held = true
	for i in 200:
		rp._process(0.02)
		if float(c["rust"]) <= 0.0:
			break
	rp.chem_held = false
	check("Pas giderme (basılı tut) pası siler, patina korunur", float(c["rust"]) == 0.0 and float(c["over"]) < 0.6)
	var v0 := int(it["value"])
	var before_over := Restoration.new_value(it)
	c["over"] = 1.0
	check("Aşırı kimyasal değeri düşürür", Restoration.new_value(it) < before_over)
	c["over"] = 0.0
	# kırık parça birleştirme
	var it2 := {"name": "Kızıl Kale Gümüş Tacı", "value": 500, "rarity": 1}
	var rng := RandomNumberGenerator.new()
	Restoration.init_condition(it2, rng)
	it2["cond"]["frags"] = 1
	it2["cond"]["angles"] = [70.0]
	check("Yanlış açı reddedilir", not Restoration.try_place(it2, 0, 20.0))
	check("Doğru açı oturur", Restoration.try_place(it2, 0, 72.0) and it2["cond"]["placed"] == [0])
	rp.stage = "report"
	rp._fill()
	var rep := Restoration.report(it)
	check("Uzman raporu: uygarlık + kalite + değer", "Bakır Krallığı" in rep and "Kalite puanı" in rep and "Tahmini değer" in rep)
	var nv := Restoration.finalize(it)
	check("Restorasyon değeri artırır, bir kez yapılır", nv > v0 and it["restored"] and not Restoration.needs(it), "%d → %d" % [v0, nv])
	rp.close()
	check("Panel kapanınca envantere dönülür", not rp.visible and m.ui.inv_panel.visible)
	m.ui.close_all()
	GameState.inventory.clear()


func dig_tests() -> void:
	var w: World = m.world
	# Hacim korunumu: çukurdan çıkan toprak kenarda yığın olur (×1.25 kabarma)
	var pz := Vector3(-30, 0, 20)
	var hv0 := w.hole_volume(pz.x, pz.z)
	var sv0 := w.spoil_volume(pz.x, pz.z)
	for i in 4:
		w.dig(pz, 0.3, 3.0)
	var hv := w.hole_volume(pz.x, pz.z) - hv0
	var sv := w.spoil_volume(pz.x, pz.z) - sv0
	check("Kazı hacmi ölçülür", hv > 1.0, "%.2f m³" % hv)
	check("Toprak yığını hacmi korunur (kabarma payıyla)", absf(sv - hv * World.SPOIL_BULK) < hv * 0.15, "çukur %.2f · yığın %.2f" % [hv, sv])
	var rim := w.height_at(pz.x + 1.0 + 1.2 * 0.75 + 0.6, pz.z) - w.base_height_at(pz.x + 1.0 + 1.2 * 0.75 + 0.6, pz.z)
	check("Yığın çukurun kenarında yükselir", rim > 0.02, "%.2f m" % rim)
	# Biyoma göre katmanlar
	var ds := World.DESERT
	check("Çölde üst katman kum", w.layer_index_at(ds.x, ds.y, 0.3) == 3)
	var rp := Vector3.ZERO
	for zz in range(-40, 40):
		var d := World.river_dist(10.0, float(zz))
		if d > 5.0 and d < 7.0:
			rp = Vector3(10, 0, zz)
			break
	check("Akarsu yakınında çakıl bandı", w.layer_index_at(rp.x, rp.z, 0.8) == 4 and w.layer_index_at(rp.x, rp.z, 0.2) == 0)
	check("Su tablası akarsuya yakın sığ, çölde derin", w.water_table(rp.x, rp.z) < 1.6 and w.water_table(ds.x, ds.y) > 3.0,
		"%.2f / %.2f" % [w.water_table(rp.x, rp.z), w.water_table(ds.x, ds.y)])
	for i in 10:
		w.dig(rp, 0.3, 2.4)
	check("Su tablasının altında çamur/su", w.in_groundwater(rp.x, rp.z) and w.water_mesh.mesh != null)
	# Aletler
	GameState.money += 20000
	GameState.xp = GameState.xp_for(8)
	check("Kırıcı ve ekskavatör satın alınır", GameState.buy_equipment("breaker") == "OK" and GameState.buy_equipment("excavator") == "OK")
	GameState.tool = "pickaxe"
	m.toggle_tool()
	check("Alet döngüsü: kırıcı", GameState.tool == "breaker")
	m.toggle_tool()
	check("Alet döngüsü: ekskavatör", GameState.tool == "excavator")
	var ep := Vector3(-25, 0, 32)
	w.dig(ep, 0.3, 3.0, 1.8)
	var big := w.hole_volume(ep.x, ep.z, 6.0)
	var sp := Vector3(-25, 0, 12)
	w.dig(sp, 0.3, 3.0, 1.0)
	check("Ekskavatör daha geniş kazar", big > w.hole_volume(sp.x, sp.z, 6.0) * 2.0)
	m.toggle_tool()
	m.toggle_tool()
	GameState.tool = "shovel"
	GameState.save_game()
	var h0 := w.heights.duplicate()
	check("Kazılar ve yığınlar kayda yazılır", GameState.decode_heights(World.VN * World.VN) == h0)


func quest_tests() -> void:
	var q: QuestEngine = m.quest
	for meth in ["caesar", "atbash", "number"]:
		var pl := "KARARGAHTAN GÜNEYDOĞU YÖNÜNE OTUZ İKİ ADIM"
		check("Şifre gidiş-dönüş: %s" % meth, QuestEngine.decode(QuestEngine.encode(pl, meth, 11), meth, 11) == pl)
	GameState.adventure = {}
	q.ensure()
	var a: Dictionary = GameState.adventure
	var t = q.target()
	check("Macera: gerçek, bulunmamış hedef seçildi", t != null and not t["found"] and Npcs.VALUABLE.has(t["type"]), a.get("plain", ""))
	var hq := Vehicles.HQ_POS
	check("İpucu gerçek konumu gösterir", int(a["steps"]) == int(round(Vector2(t["x"] - hq.x, t["z"] - hq.y).length())))
	check("Yanlış çözüm reddedilir", not q.try_solve("caesar", int(a["shift"]) + 1 if a["method"] != "atbash" else 0) or a["method"] == "number")
	check("Doğru çözüm kabul edilir", q.try_solve(a["method"], int(a["shift"])) and int(a["step"]) == 1)
	m.ui.career_tab = "adv"
	m.ui.open_quests()
	await frames(2)
	var has_map := false
	for c in m.ui.quest_list.get_children():
		if c is OldMap:
			has_map = true
	check("Eski harita gösterildi", has_map)
	m.ui.close_all()
	q.tick(0.5, Vector3(t["x"] + 30, 0, t["z"]))
	check("Uzakta adım ilerlemez", int(a["step"]) == 1)
	q.tick(0.5, Vector3(t["x"] + 2, 0, t["z"]))
	check("Haritadaki yere varınca karar adımı", int(a["step"]) == 2)
	q.choose("secret")
	q.tick(QuestEngine.SECRET_TIME + 1.0, Vector3(t["x"], 0, t["z"]))
	check("Gizli seçimde süre dolunca rakip kapar, yeni zincir", t["found"] and GameState.adv_chain == 1 and int(GameState.adventure.get("id", -1)) != int(t["id"]))
	var a2: Dictionary = GameState.adventure
	var t2 = q.target()
	q.try_solve(a2["method"], int(a2["shift"]))
	a2["step"] = 2
	q.choose("report")
	var m0 := GameState.money
	m._on_found(t2)
	check("Zincir tamamlanınca ödül + tekrar yok", GameState.money > m0 and GameState.adv_used.has(int(t2["id"])) and GameState.adv_chain == 2 \
		and int(GameState.adventure.get("id", -1)) not in GameState.adv_used)


func lab_tests(gs: Gradiometer) -> void:
	m.ui.open_lab()
	await frames(3)
	var lab: LabPanel = m.ui.lab
	check("Lab: tam ekran açıldı", lab.visible and lab.view.scan == gs)
	for mode in ["2d", "surface", "iso", "volume", "height"]:
		lab.view.set_mode(mode)
		await frames(1)
		check("Lab görünümü %s içerik üretir" % mode, lab.view.content.get_child_count() > 0)
	var metal := false
	for a in lab.view.anoms:
		if a["kind"] == "metal" and a["volume"] > 0.0 and a["depth_bottom"] > a["depth_top"]:
			metal = true
	check("Lab: metal anomali ölçüleri (derinlik/hacim)", metal, "%d anomali" % lab.view.anoms.size())
	# Rank filtresi tekil sıçramayı siler
	var n := 5
	var vol := []
	for x in n:
		var col := []
		for y in n:
			var lay := []
			for z in 2:
				lay.append(1.0 if x == 2 and y == 2 and z == 0 else 0.0)
			col.append(lay)
		vol.append(col)
	check("Rank filtresi tekil gürültüyü siler", absf(LabData.rank_filter(vol, n, 2)[2][2][0]) < 0.01)
	var hp := LabData.fourier_filter(vol, n, 2, "high")
	var lp := LabData.fourier_filter(vol, n, 2, "low")
	check("Fourier: alçak geçiren yayar, yüksek geçiren tepeyi korur", lp[2][2][0] < 0.9 and lp[2][1][0] > 0.0 and hp[2][2][0] > 0.5,
		"lp=%.2f hp=%.2f" % [lp[2][2][0], hp[2][2][0]])
	check("Paletler farklı renk verir", LabData.palette("rainbow", 0.8) != LabData.palette("rainbow2", 0.8) and LabData.palette("rainbow", -0.8) != LabData.palette("rainbow", 0.8))
	# Boşluk (tünel) ve mineral sınıflandırması
	var v2 := []
	for x in 10:
		var col := []
		for y in 10:
			var lay := []
			for z in 4:
				var val := 0.0
				if y == 2 and z == 2:
					val = -0.8
				if x >= 6 and y >= 6 and z == 0:
					val = 0.3
				lay.append(val)
			col.append(lay)
		v2.append(col)
	var kinds := {}
	for a in LabData.anomalies(v2, 10, 4, 0.45):
		kinds[a["label"]] = true
	check("Anomali türleri: tünel ve mineral ayrılır", kinds.has("Tünel") and kinds.has("Mineral (sığ, yaygın)"), str(kinds.keys()))
	lab.view.slice_axis = "z"
	lab.view.slice_pos = 1
	lab.view.set_mode("volume")
	var full_v: int = lab.view.content.get_child_count()
	check("Lab: Z kesiti üretildi", full_v > 0)
	lab.view.slice_axis = ""
	lab.view.isolate = 0
	lab.view.rebuild()
	lab.view.isolate = -1
	var csv := LabData.to_csv(gs)
	check("CSV: başlık + 169 satır", csv.split("\n").size() == 170 and csv.begins_with("cizgi,nokta"))
	var msg := lab.export_csv()
	check("CSV dosyası yazıldı", msg.begins_with("CSV kaydedildi"), msg)
	var n0 := GameState.saved_scans.size()
	lab.save_scan()
	var back := LabData.deserialize(GameState.saved_scans[-1])
	check("Tarama kaydı ve geri yükleme birebir", GameState.saved_scans.size() == n0 + 1 and back.size == gs.size \
		and absf(float(back.volume[3][4][5]) - float(gs.volume[3][4][5])) < 0.0001)
	check("Karşılaştırma: aynı alan değişmemiş", "değişmemiş" in LabData.compare(gs, back))
	lab._fill()
	await frames(2)
	check("Lab paneli kontrolleri oluştu", lab.side.get_child_count() > 20)
	lab.close()
	GameState.saved_scans.clear()


func phase3() -> void:
	var w: World = m.world
	GameState.add_money(200000)
	GameState.xp = GameState.xp_for(12)
	m.ui.close_all()
	# Dünya / biyomlar
	check("F3 Biyomlar: göl, çöl, köy, tapınak", w.get_node_or_null("Lake") != null and w.get_node_or_null("Desert") != null \
		and w.get_node_or_null("Village") != null and w.get_node_or_null("Temple") != null and w.lake_r >= 3.0,
		"göl r=%.0f @%s" % [w.lake_r, str(w.lake_center)])
	var eser_n := 0
	var has_legend := false
	for t in w.targets:
		if t["type"] == "eser" and int(t["id"]) < LivingWorld.FISSURE_BASE: eser_n += 1
		if t["type"] == "efsane": has_legend = true
	check("F3 Antik eserler + efsanevi hedef", eser_n == 24 and has_legend)
	# Her yeni oyunda farklı hazine konumları
	var old_seed := GameState.world_seed
	GameState.world_seed = 12345
	var w2 := World.new()
	w2.generate()
	GameState.world_seed = 67890
	var w3 := World.new()
	w3.generate()
	var p2 := Vector2(w2.targets[5]["x"], w2.targets[5]["z"])
	var p3 := Vector2(w3.targets[5]["x"], w3.targets[5]["z"])
	check("F3 Tohuma göre farklı hazine yerleri", p2.distance_to(p3) > 1.0, "%s vs %s" % [str(p2), str(p3)])
	w2.free()
	w3.free()
	GameState.world_seed = old_seed
	# Katalog / nadirlik
	var all := Catalog.all_items()
	var rc := [0, 0, 0, 0]
	var rr := RandomNumberGenerator.new()
	rr.seed = 1
	for i in 2000:
		rc[Catalog.roll(rr)["rarity"]] += 1
	check("F3 Katalog: 192 eşya, 4 nadirlik", all.size() == 192 and rc[0] > rc[1] and rc[1] > rc[2] and rc[2] > rc[3] and rc[3] > 0, str(rc))
	# Cihazlar: PI, demir eleme, batarya, kalibrasyon, GPR
	var civi := first_of("civi")
	place(civi["x"], civi["z"] + 1.0)
	GameState.detector = "gh2"
	GameState.battery = 100.0
	GameState.calibration = 1.0
	GameState.sensitivity = 1.0
	GameState.iron_filter = false
	m.detector_on = true
	await frames(20)
	var s_off: float = m.cur_signal
	GameState.iron_filter = true
	await frames(20)
	var s_on: float = m.cur_signal
	check("F3 Demir eleme filtresi", s_off > 0.3 and s_on < s_off * 0.4, "%.2f → %.2f" % [s_off, s_on])
	GameState.iron_filter = false
	check("F3 Batarya tüketimi", GameState.battery < 100.0, "%%%.2f" % GameState.battery)
	GameState.battery = 0.0
	await frames(20)
	check("F3 Batarya bitince sinyal yok", m.cur_signal < 0.05)
	GameState.battery = 100.0
	var sk := first_of("sikke")
	var v1: int = m.classify(sk, 0.6)["vdi"]
	GameState.calibration = 0.5
	var v2: int = m.classify(sk, 0.6)["vdi"]
	check("F3 Kalibrasyon bozukluğu VDI kaydırır", v2 - v1 >= 12, "%d → %d" % [v1, v2])
	GameState.calibration = 1.0
	GameState.owned_detectors.append("pi1")
	GameState.detector = "pi1"
	check("F3 PI: ayrım yok", m.classify(sk, 0.8)["guess"].begins_with("PI"))
	var mn: Dictionary = w.minerals[1]
	var mp := w.target_pos(mn) + Vector3(0, mn["depth"] + 0.05, 0)
	check("F3 PI mineralden etkilenmez", w.signal_at(mp, 3.0, 0.97)["s"] < 0.1)
	GameState.detector = "gh2"
	m.ui.open_device()
	await frames(3)
	check("F3 Cihaz paneli + animasyonlu ekran", m.ui.dev_panel.visible and m.ui.dev_screen.main == m)
	GameState.buy_equipment("gpr")
	var kc := first_of("kulce")
	place(kc["x"], kc["z"] + 3.0, 0.0)
	await frames(2)
	m.ui.dev_screen.scan_gpr()
	check("F3 Yer radarı metal yansıması (gerçek hedeften)", m.ui.dev_screen.gpr_info.begins_with("Metal") and m.ui.dev_screen.gpr_tex != null,
		m.ui.dev_screen.gpr_info)
	check("F3 Üç eksenli gradyometre okuması", m.ui.dev_screen.grad3.length() > 0.0, str(m.ui.dev_screen.grad3))
	m.ui.calibrate()
	GameState.calibration = 0.6
	await m.get_tree().create_timer(3.2).timeout
	check("F3 Kalibrasyon işlemi", GameState.calibration > 0.99 and not m.player.frozen)
	m.ui.close_all()
	# NPC'ler ve rakipler
	check("F3 NPC'ler: tüccar, profesör, 3 rakip", m.npcs.list.size() == 5 and m.npcs.rivals.size() == 3)
	var rv: Dictionary = m.npcs.rivals[0]
	var rt := first_of("gumus")
	rv["target"] = rt
	rv["state"] = "dig"
	rv["timer"] = 0.0
	m.npcs._rival_step(rv, 0.016)
	check("F3 Rakip hedefi kendisi çıkarır (kalıcı)", rt["found"] and GameState.rival_taken.has(int(rt["id"])))
	var rv2: Dictionary = m.npcs.rivals[1]
	rv2["state"] = "rest"
	rv2["timer"] = 0.0
	rv2["skill"] = 1.0
	var moved := false
	var st0: Vector3 = rv2["node"].global_position
	for i in 200:
		m.npcs._rival_step(rv2, 0.05)
	moved = rv2["node"].global_position.distance_to(st0) > 1.0 or (rv2["state"] in ["detect", "dig"] and rv2["target"] != null)
	check("F3 Rakip bağımsız hareket eder", moved, rv2["state"])
	var merchant: Dictionary = m.npcs.list[0]
	var money0 := GameState.money
	var hn := GameState.hint_targets.size()
	var r: String = m.npcs.buy_hint(300)
	var ht = null
	for t in w.targets:
		if GameState.hint_targets.size() > 0 and int(t["id"]) == GameState.hint_targets[-1]:
			ht = t
	check("F3 Tüccardan ipucu haritası (gerçek hedef)", GameState.money == money0 - 300 and GameState.hint_targets.size() == hn + 1 and ht != null and not ht["found"], r)
	m.npcs.buy_legend(2500)
	check("F3 Efsanevi harita", GameState.legend_map)
	m.ui.open_dialog(merchant)
	check("F3 Diyalog paneli", m.ui.dialog_panel.visible and m.ui.dialog_body.get_child_count() >= 3)
	m.ui.close_all()
	m.npcs.give_side_quest()
	var sq: Dictionary = GameState.side_quest.duplicate()
	var sqt = null
	for t in w.targets:
		if int(t["id"]) == int(sq.get("id", -1)):
			sqt = t
	var mq := GameState.money
	if sqt != null:
		m._on_found(sqt)
	check("F3 Dinamik yan görev", sqt != null and GameState.side_quest.is_empty() and GameState.money >= mq + int(sq["money"]), sq.get("text", ""))
	GameState.story_step = 0
	GameState.stats["scan"] = max(1, int(GameState.stats["scan"]))
	var claimed := 0
	for i in 4:
		if GameState.claim_story():
			claimed += 1
	check("F3 Hikâye görevleri ilerler", claimed >= 3 and GameState.story_step >= 3, "bölüm %d" % GameState.story_step)
	# Araçlar
	GameState.buy_equipment("atv")
	m.vehicles.refresh()
	check("F3 ATV satın alındı", m.vehicles.atv != null)
	place(m.vehicles.atv.global_position.x + 1.0, m.vehicles.atv.global_position.z)
	m._update_interact()
	check("F3 Etkileşim: ATV'ye bin", m.interact_kind == "atv_on")
	m.do_interact()
	check("F3 ATV sürüş modu", m.player.driving and m.player.speed_mul > 2.0 and not m.detector_on)
	m.do_dig()
	check("F3 ATV'de kazı engelli", not m.player.swinging and "ATV" in m.ui.msg_lbl.text)
	var ap0: Vector3 = m.player.global_position
	m.ui.set_process(false)
	m.player.joy = Vector2(0, -1)
	for i in 30:
		await m.get_tree().physics_frame
		m.player.joy = Vector2(0, -1)
	m.player.joy = Vector2.ZERO
	m.ui.set_process(true)
	var drove: float = m.player.global_position.distance_to(ap0)
	check("F3 ATV hızlı gider ve araç takip eder", drove > 2.0 and m.vehicles.atv.global_position.distance_to(m.player.global_position) < 1.5, "%.1f m" % drove)
	m.vehicles.toggle_drive()
	check("F3 ATV'den inildi", not m.player.driving and m.detector_on)
	GameState.buy_equipment("tent")
	GameState.buy_equipment("generator")
	m.vehicles.set_camp()
	check("F3 Kamp + jeneratör kuruldu", m.vehicles.tent != null and m.vehicles.generator != null)
	GameState.energy = 10.0
	GameState.battery = 5.0
	m.vehicles.sleep()
	check("F3 Uyku enerjiyi, jeneratör bataryayı doldurur", GameState.energy == 100.0 and GameState.battery == 100.0)
	GameState.buy_equipment("drone")
	var ex0 := GameState.explored_ratio()
	m.vehicles.start_drone()
	check("F3 Drone kamerası", m.vehicles.flying and m.vehicles.drone_cam.current)
	m.player.joy = Vector2.ZERO
	for i in 60:
		m.vehicles._drone_step(0.1)
		m.vehicles.drone.global_position.x += 0.6
	var ex1 := GameState.explored_ratio()
	m.vehicles.stop_drone()
	check("F3 Drone haritanın gizli bölümlerini açar", ex1 > ex0 and not m.vehicles.flying and m.player.cam.current, "%.1f%% → %.1f%%" % [ex0 * 100, ex1 * 100])
	await drone_tests()
	# Merkez, müze, açık artırma
	var r1 := GameState.buy_hq()
	m.vehicles._build_hq()
	check("F3 Kâşif Merkezi inşa", r1 == "OK" and m.vehicles.hq != null and GameState.hq_level == 1)
	GameState.add_item("Kızıl Kale Altın Tacı", 1440, "eser", 2)
	var sp0 := GameState.sell_price(1000)
	var inv_n := GameState.inventory.size()
	GameState.donate(inv_n - 1)
	m.vehicles._build_hq()
	check("F3 Müzeye bağış + bonus + sergi", GameState.museum.size() >= 1 and GameState.sell_price(1000) > sp0 and m.vehicles.hq.get_node_or_null("Exhibit0") != null)
	GameState.add_item("Gölge Tapınağı Gümüş Kolyesi", 264, "eser", 1)
	var ma := GameState.money
	GameState.start_auction(GameState.inventory.size() - 1)
	check("F3 Açık artırma başladı", GameState.auctions.size() == 1)
	for i in 200:
		GameState._tick_auctions(0.5)
	check("F3 Açık artırma sonuçlandı (NPC alıcı)", GameState.auctions.is_empty() and (GameState.money > ma or GameState.inventory.size() > 0))
	m.ui.open_hq()
	check("F3 Merkez paneli", m.ui.hq_panel.visible)
	m.ui.close_all()
	# 3D inceleme ve sinematik
	m.ui.open_inspect({"name": "Yıldız Rahipleri Mücevherli Tacı", "value": 2880, "rarity": 3})
	await frames(3)
	check("F3 3D eser incelemesi (PBR model)", m.ui.inspect_panel.visible and m.ui.inspect_view.model != null and m.ui.inspect_view.model.get_child_count() > 3)
	m.ui.close_all()
	var eser := first_of("eser")
	var nb := GameState.inventory.size()
	m._on_found(eser)
	check("F3 Antik eser kazısı katalog eşyası verir", GameState.inventory.size() == nb + 1 and GameState.inventory[-1].has("rarity"))
	m.ui.cinematic(Catalog.make(0, 7, 3))
	check("F3 Sinematik keşif", m.ui.cine_layer.visible)
	# Kariyer
	var ds := GameState.dig_step()
	var pts := GameState.skill_points()
	check("F3 Yetenek ağacı", pts > 0 and GameState.learn_skill("kazici") and GameState.dig_step() > ds, "%d puan" % pts)
	GameState.xp = GameState.xp_for(150)
	check("F3 100 seviye sınırı", GameState.level() == 100)
	GameState.check_achievements()
	check("F3 Başarım + unvan", GameState.achievements.has("seviye100") and GameState.title != "")
	GameState.xp = GameState.xp_for(12)
	m.ui.open_quests()
	for tb in ["story", "skills", "ach", "map"]:
		m.ui.career_tab = tb
		m.ui.open_quests()
		check("F3 Kariyer sekmesi %s" % tb, m.ui.quest_list.get_child_count() > 2)
	m.ui.career_tab = "quests"
	m.ui.close_all()
	# Keşif sisi + bölge ödülü
	for x in range(-60, 0, 4):
		for z in range(-60, 0, 4):
			GameState.reveal(x, z, 3.0)
	var mr := GameState.money
	GameState.check_regions()
	check("F3 Bölgesel keşif ödülü", GameState.region_rewards.size() >= 1 and GameState.money > mr)
	# Yeraltı: enkaz, su basmış oda, ışık, yankı
	GameState.buy_equipment("torch")
	GameState.buy_equipment("nightvision")
	m._set_cave(true)
	await frames(2)
	check("F3 Yeraltı yankısı (reverb)", AudioServer.get_bus_effect_count(0) == 1)
	GameState.light_mode = "flashlight"
	m.ui.cycle_light()
	check("F3 Meşale", GameState.light_mode == "torch" and m.player.torch_mesh.visible and not m.player.flashlight.visible)
	m.ui.cycle_light()
	m.ui.update_detector(0.0, null, true, 0.0, true)
	check("F3 Gece görüşü", GameState.light_mode == "nightvision" and m.ui.nv_rect.visible)
	GameState.light_mode = "flashlight"
	m.player.refresh_light()
	m.ui.update_detector(0.0, null, true, 0.0, true)
	m.player.global_position = m.underground.rubble_pos + Vector3(1.5, -0.2, 0)
	m._update_interact()
	check("F3 Çökmüş geçit etkileşimi", m.interact_kind == "rubble")
	for i in Underground.RUBBLE_HITS:
		m.underground.hit_rubble()
	await m.get_tree().create_timer(1.7).timeout
	check("F3 Enkaz kazılarak geçit açıldı", GameState.rubble_cleared and m.underground.rubble == null)
	m.player.global_position = Underground.ORIGIN + Vector3(-15, 0.2, 14)
	await frames(3)
	check("F3 Su basmış oda: yavaş hareket", m.player.speed_mul == 0.5)
	var c5: Dictionary = m.underground.chests[4]
	m.player.global_position = c5["node"].global_position + Vector3(1.2, 0.3, 0)
	m._update_interact()
	m.do_interact()
	check("F3 Su basmış odadaki sandık açıldı", c5["opened"])
	m._set_cave(false)
	await frames(2)
	check("F3 Yüzeyde yankı kalkar", AudioServer.get_bus_effect_count(0) == 0 and m.player.speed_mul == 1.0)
	# Yıldırım, otomatik grafik
	var s0: int = m.atmo.strikes
	m.atmo.strike()
	check("F3 Yıldırım efekti", m.atmo.strikes == s0 + 1 and m.atmo.lightning.visible)
	GameState.settings["quality"] = 2
	m.atmo.apply_settings()
	m.atmo.res_scale = 0.5
	var dropped := false
	for i in 3:
		dropped = m.atmo.auto_quality(10.0, 60.0) or dropped
	check("F3 Otomatik grafik optimizasyonu", dropped and GameState.settings["quality"] == 1)
	# Çok oyunculu altyapı (yalnızca sunucu mantığı)
	var cs := CoopServer.new(w)
	cs.register("A", Vector3.ZERO, 0.0)
	cs.register("B", Vector3(1, 0, 0), 0.0)
	cs.register("C", Vector3(2, 0, 0), 0.0)
	cs.register("D", Vector3(3, 0, 0), 0.0)
	cs.register("E", Vector3(4, 0, 0), 0.0)
	var code := cs.create_party("A")
	var j_ok: bool = cs.join(code, "B")["ok"] and cs.join(code, "C")["ok"] and cs.join(code, "D")["ok"]
	check("F3 Ortak keşif: 4 kişilik parti, 5. reddedilir", j_ok and not cs.join(code, "E")["ok"] and not cs.join("000000", "E")["ok"])
	check("F3 Hile önleme: ışınlanma", not cs.move("A", Vector3(80, 0, 0), 1.0)["ok"] and cs.move("A", Vector3(3, 0, 0), 1.0)["ok"])
	check("F3 Hile önleme: uzak kazı + hız sınırı", not cs.dig("A", Vector3(20, 0, 0), 2.0)["ok"] and cs.dig("A", Vector3(3, 0, 1), 2.0)["ok"] \
		and not cs.dig("A", Vector3(3, 0, 1), 2.1)["ok"])
	var ut := first_of("teneke")
	cs.players["A"]["pos"] = Vector3(ut["x"], 0, ut["z"])
	check("F3 Sunucu doğrulaması: kazılmamış hedef sahiplenilemez", not cs.claim("A", int(ut["id"]))["ok"] and not cs.claim("A", 424242)["ok"])
	check("F3 Hazine paylaşımı", cs.share("A", 1000)["each"] == 250 and cs.players["B"]["money"] == 250)
	cs.players["A"]["inventory"] = ["Altın Sikke"]
	cs.players["B"]["inventory"] = ["Gümüş Kolye"]
	var tr: Dictionary = cs.offer_trade("A", "B", 0, 0)
	cs.players["A"]["inventory"].clear()
	check("F3 Takas: çift harcama engellenir", tr["ok"] and not cs.accept_trade(tr["id"], "B")["ok"])
	cs.players["A"]["inventory"] = ["Altın Sikke"]
	tr = cs.offer_trade("A", "B", 0, 0)
	check("F3 Takas: iki taraf onayıyla atomik", not cs.accept_trade(tr["id"], "A")["ok"] and cs.accept_trade(tr["id"], "B")["ok"] \
		and cs.players["A"]["inventory"] == ["Gümüş Kolye"])
	# Kayıt v3 + Faz 2 kaydı uyumluluğu
	GameState.save_game()
	var snap3 := [GameState.world_seed, GameState.hq_level, GameState.museum.size(), GameState.skills["kazici"], GameState.equipment.size(),
		GameState.rubble_cleared, GameState.explored_ratio(), GameState.story_step, GameState.achievements.size()]
	GameState.hq_level = 0
	GameState.museum = []
	GameState.explored = PackedByteArray()
	GameState.load_game()
	var after3 := [GameState.world_seed, GameState.hq_level, GameState.museum.size(), GameState.skills["kazici"], GameState.equipment.size(),
		GameState.rubble_cleared, GameState.explored_ratio(), GameState.story_step, GameState.achievements.size()]
	check("F3 Kayıt v3 alanları", snap3 == after3, str(after3))
	var bak := FileAccess.get_file_as_string(GameState.SAVE_PATH)
	var save_v2 := {"version": 2, "money": 777, "xp": 500, "found_ids": [1, 2], "detector": "gh2", "owned_detectors": ["gh1", "gh2"],
		"inventory": [{"name": "Altın Kadeh", "value": 1200, "kind": ""}], "collection": ["Altın Kadeh"]}
	var f := FileAccess.open(GameState.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(save_v2))
	f.close()
	GameState.load_game()
	check("F3 Faz 2 kaydı geriye dönük uyumlu", GameState.money == 777 and GameState.world_seed == 0 and GameState.battery == 100.0 \
		and GameState.hq_level == 0 and Catalog.rarity_of(GameState.inventory[0]) == 2 and GameState.detector == "gh2")
	f = FileAccess.open(GameState.SAVE_PATH, FileAccess.WRITE)
	f.store_string(bak)
	f.close()
	GameState.load_game()


# --- Ekran görüntüleri (geliştirme) ---
func snap(dir: String, name: String) -> void:
	await frames(25)
	m.get_viewport().get_texture().get_image().save_png(dir.path_join(name + ".png"))
	print("[SHOT] ", name)


func shots(main, dir: String) -> void:
	m = main
	var w: World = m.world
	m.ui.close_all()
	m.atmo.auto_time = false
	GameState.time_of_day = 10.0
	GameState.add_money(20000)
	place(-6, -12, 0.4)
	m.player.pitch = -0.15
	await snap(dir, "01_orman_gunduz")
	place(4.0, World.river_z(4.0) + 9.0, 0.0)
	m.player.pitch = -0.25
	await snap(dir, "02_akarsu")
	place(World.CAVE.x + 6.0, World.CAVE.y, PI / 2)
	m.player.pitch = -0.05
	await snap(dir, "03_magara")
	place(World.HUT.x + 7.0, World.HUT.y + 6.0, 0.9)
	await snap(dir, "04_kulube")
	m.atmo.set_weather("yagmur")
	for i in 40:
		m.atmo._process(0.5)
	place(-6, -12, 0.4)
	await snap(dir, "05_yagmur")
	m.atmo.set_weather("acik")
	for i in 40:
		m.atmo._process(0.5)
	GameState.time_of_day = 17.4
	m.atmo._process(0.01)
	await snap(dir, "06_gunbatimi")
	GameState.time_of_day = 23.0
	m.atmo._process(0.01)
	await snap(dir, "07_gece")
	GameState.time_of_day = 10.0
	m.atmo._process(0.01)
	var t := first_of("yuzuk")
	place(t["x"], t["z"] + 1.0)
	m.player.pitch = -0.5
	await snap(dir, "08_dedektor")
	GameState.has_pickaxe = true
	GameState.tool = "pickaxe"
	m.do_dig()
	await m.get_tree().create_timer(0.2).timeout
	m.get_viewport().get_texture().get_image().save_png(dir.path_join("09_kazma_anim.png"))
	await m.get_tree().create_timer(1.0).timeout
	for i in 6:
		var p: Vector3 = m.coil_pos()
		m._dig_hit(p, 0.35, "pickaxe", World.layer_index(w.hole_depth_at(p.x, p.z)))
	await snap(dir, "10_kazi_katman")
	GameState.has_gradiometer = true
	place(-6, -10, 0.3)
	m.start_grad_scan(9, "zigzag", 2.0)
	await m.get_tree().create_timer(2.6).timeout
	await snap(dir, "11_gradyometre_tarama")
	m.player.yaw += 0.0
	m.cancel_grad_scan()
	var hall_c := World.RUIN_CENTER + Vector2(0, 14)
	place(hall_c.x, hall_c.y + 2.0)
	m.start_grad_scan(9, "zigzag", 14.0)
	for i in 1500:
		await m.get_tree().physics_frame
		if m.scanning == null:
			break
	await m.get_tree().create_timer(1.8).timeout
	m.ui.open_analysis()
	m.ui.an_view.set_mode("2d")
	m.ui._an_refresh()
	await snap(dir, "12_analiz_2d")
	m.ui.an_view.set_mode("surface")
	m.ui._an_refresh()
	await snap(dir, "13_analiz_yuzey")
	m.ui.an_view.set_mode("voxel")
	m.ui._an_refresh()
	await snap(dir, "14_analiz_voksel")
	m.ui.an_view.slice_on = true
	m.ui.an_view.rebuild()
	m.ui._an_refresh()
	await snap(dir, "15_analiz_kesit")
	m.ui.close_all()
	var ch: Dictionary = w.chamber_target
	place(ch["x"], ch["z"] + 1.0)
	for i in 40:
		var p: Vector3 = m.coil_pos()
		m._dig_hit(p, 0.35, "pickaxe", World.layer_index(w.hole_depth_at(p.x, p.z)))
		if ch["found"]:
			break
	m._set_cave(true)
	m.player.global_position = m.underground.global_position + Vector3(0, 0.2, 9.5)
	m.player.yaw = PI
	m.player.pitch = -0.1
	await snap(dir, "16_bulmaca_salon")
	for i in 3:
		while GameState.puzzle_state[i] != Underground.SOLUTION[i]:
			m.underground.rotate_symbol(i)
	await m.get_tree().create_timer(3.2).timeout
	m.player.global_position = m.underground.global_position + Vector3(3.5, 0.2, 14)
	m.player.yaw = -PI / 2
	await snap(dir, "17_gizli_oda")
	m._set_cave(false)
	m.ui.open_shop()
	await snap(dir, "18_magaza")
	m.ui.open_quests()
	await snap(dir, "19_gorevler")
	m.ui._toggle(m.ui.settings_modal)
	await snap(dir, "20_ayarlar")
	GameState.reset_game()
	m.get_tree().quit()


# --- Faz 3 ekran görüntüleri ---
func shots3(main, dir: String) -> void:
	m = main
	var w: World = m.world
	m.npcs.set_physics_process(false)
	m.ui.close_all()
	m.ui.help_panel.visible = false
	m.atmo.auto_time = false
	GameState.time_of_day = 10.5
	m.atmo._process(0.01)
	GameState.add_money(90000)
	GameState.xp = GameState.xp_for(14)
	for id in ["atv", "drone", "gpr", "tent", "generator", "torch", "nightvision", "laptop"]:
		GameState.buy_equipment(id)
	GameState.buy_hq()
	GameState.buy_hq()
	m.vehicles.refresh()
	for x in range(-60, 61, 6):
		for z in range(-60, 20, 6):
			GameState.reveal(x, z, 4.0)
	place(World.VILLAGE.x - 12.0, World.VILLAGE.y - 9.0, -2.2)
	m.player.pitch = -0.12
	await snap(dir, "f3_01_koy")
	place(World.TEMPLE.x + 9.0, World.TEMPLE.y + 9.0, 0.78)
	m.player.pitch = 0.0
	await snap(dir, "f3_02_tapinak")
	place(World.DESERT.x - 14.0, World.DESERT.y + 12.0, -2.3)
	m.player.pitch = -0.05
	await snap(dir, "f3_03_col")
	var lc: Vector2 = w.lake_center
	place(lc.x, lc.y + w.lake_r + 6.0, 0.0)
	m.player.pitch = -0.3
	await snap(dir, "f3_04_gol")
	var mer: Dictionary = m.npcs.list[0]
	var mp: Vector3 = mer["node"].global_position
	place(mp.x + 0.3, mp.z - 3.0, PI)
	m.player.pitch = -0.1
	await snap(dir, "f3_05_tuccar")
	m.ui.open_dialog(mer)
	await snap(dir, "f3_06_diyalog")
	m.ui.close_all()
	var rv: Dictionary = m.npcs.rivals[0]
	var gt := first_of("gumus")
	rv["node"].global_position = Vector3(gt["x"], w.height_at(gt["x"], gt["z"]), gt["z"] + 0.9)
	rv["target"] = gt
	rv["state"] = "dig"
	rv["timer"] = 30.0
	for i in 10:
		m.npcs._rival_step(rv, 0.05)
	place(gt["x"] + 3.0, gt["z"] + 3.5, 0.7)
	m.player.pitch = -0.2
	await snap(dir, "f3_07_rakip_kaziyor")
	var hq: Node3D = m.vehicles.hq
	GameState.add_item("Kızıl Kale Mücevherli Tacı", 2880, "eser", 3)
	GameState.add_item("Kayıp Vadi Altın Kadehi", 720, "eser", 2)
	GameState.add_item("Gölge Tapınağı Gümüş Heykelciği", 484, "eser", 1)
	for i in 3:
		GameState.donate(GameState.inventory.size() - 1)
	m.vehicles._build_hq()
	place(Vehicles.HQ_POS.x, Vehicles.HQ_POS.y + 7.5, 0.0)
	m.player.pitch = -0.05
	await snap(dir, "f3_08_merkez_muze")
	m.ui.open_hq()
	await snap(dir, "f3_09_merkez_panel")
	m.ui.close_all()
	m.ui.open_inspect({"name": "Kızıl Kale Mücevherli Tacı", "value": 2880, "rarity": 3})
	await snap(dir, "f3_10_3d_inceleme")
	m.ui.close_all()
	var kc := first_of("kulce")
	place(kc["x"], kc["z"] + 3.0, 0.0)
	m.ui.open_device()
	m.ui.dev_screen.scan_gpr()
	m.ui._fill_device()
	await snap(dir, "f3_11_gpr")
	m.ui.dev_screen.mode = "auto"
	m.ui.close_all()
	place(kc["x"], kc["z"] + 1.0, 0.0)
	await snap(dir, "f3_12_vlf_ekran")
	var a: Node3D = m.vehicles.atv
	place(a.global_position.x + 1.0, a.global_position.z)
	m._update_interact()
	m.do_interact()
	m.player.pitch = -0.2
	await snap(dir, "f3_13_atv")
	m.vehicles.toggle_drive()
	m.vehicles.start_drone()
	for i in 20:
		m.vehicles._drone_step(0.05)
	await snap(dir, "f3_14_drone")
	m.vehicles.stop_drone()
	m.vehicles.set_camp()
	var tp: Vector3 = m.vehicles.tent.global_position
	GameState.time_of_day = 21.5
	m.atmo._process(0.01)
	place(tp.x + 4.0, tp.z + 4.0, 0.78)
	await snap(dir, "f3_15_kamp_gece")
	GameState.time_of_day = 10.5
	m.atmo._process(0.01)
	m.ui.cinematic(Catalog.make(5, 7, 3))
	await m.get_tree().create_timer(1.0).timeout
	m.get_viewport().get_texture().get_image().save_png(dir.path_join("f3_16_sinematik.png"))
	await m.get_tree().create_timer(3.0).timeout
	m.ui.career_tab = "skills"
	m.ui.open_quests()
	await snap(dir, "f3_17_yetenek")
	m.ui.career_tab = "map"
	m.ui.open_quests()
	await snap(dir, "f3_18_kesif")
	m.ui.close_all()
	GameState.chamber_open = true
	m._set_cave(true)
	GameState.rubble_cleared = false
	m.player.global_position = m.underground.rubble_pos + Vector3(2.5, -0.2, 0)
	m.player.yaw = PI / 2
	m.player.pitch = -0.1
	GameState.light_mode = "torch"
	m.player.refresh_light()
	await snap(dir, "f3_19_enkaz_mesale")
	for i in 4:
		m.underground.hit_rubble()
	await m.get_tree().create_timer(1.7).timeout
	m.player.global_position = Underground.ORIGIN + Vector3(-12.0, 0.3, 14)
	m.player.yaw = PI / 2
	await snap(dir, "f3_20_su_basmis_oda")
	GameState.light_mode = "nightvision"
	m.player.refresh_light()
	await snap(dir, "f3_21_gece_gorusu")
	GameState.light_mode = "flashlight"
	m._set_cave(false)
	m.atmo.set_weather("firtina")
	for i in 40:
		m.atmo._process(0.5)
	place(-6, -12, 0.4)
	m.atmo.strike()
	await m.get_tree().create_timer(0.06).timeout
	m.get_viewport().get_texture().get_image().save_png(dir.path_join("f3_22_yildirim.png"))
	print("[SHOT] bitti")
	GameState.reset_game()
	m.get_tree().quit()


func shots4(main, dir: String) -> void:
	m = main
	var w: World = m.world
	m.npcs.set_physics_process(false)
	m.ui.close_all()
	m.ui.help_panel.visible = false
	m.atmo.auto_time = false
	GameState.time_of_day = 11.0
	m.atmo._process(0.01)
	DirAccess.make_dir_recursive_absolute(dir)
	# kazı yığını + yeraltı suyu
	var rp := Vector3.ZERO
	for zz in range(-40, 40):
		var d := World.river_dist(14.0, float(zz))
		if d > 5.5 and d < 7.0:
			rp = Vector3(14, 0, zz)
			break
	for i in 10:
		w.dig(rp, 0.3, 2.4)
	place(rp.x + 7.0, rp.z, PI / 2)
	m.player.global_position.y += 1.5
	m.player.pitch = -0.42
	print("[SHOT] çukur derinliği %.2f m, su tablası %.2f m" % [w.hole_depth_at(rp.x, rp.z), w.water_table(rp.x, rp.z)])
	await snap(dir, "f4_01_kazi_yigin_su")
	# lab
	var tk := first_of("kulce")
	place(tk["x"], tk["z"] + 0.8 + 6 * 0.5 + 0.8)
	GameState.upgrades["scanner"] = 2
	m.start_grad_scan(13, "parallel", 14.0)
	for i in 3000:
		await m.get_tree().physics_frame
		if m.scanning == null:
			break
	await m.get_tree().create_timer(1.8).timeout
	m.ui.open_lab()
	m.ui.lab.view.set_mode("iso")
	m.ui.lab._fill()
	await snap(dir, "f4_02_lab_iso")
	m.ui.lab.view.pal = "rainbow"
	m.ui.lab.view.set_mode("volume")
	m.ui.lab._fill()
	await snap(dir, "f4_03_lab_volume")
	m.ui.lab.close()
	# macera
	GameState.adventure = {}
	m.quest.ensure()
	m.ui.career_tab = "adv"
	m.ui.open_quests()
	await snap(dir, "f4_04_macera_sifre")
	var a: Dictionary = GameState.adventure
	m.quest.try_solve(a["method"], int(a["shift"]))
	m.ui.open_quests()
	await snap(dir, "f4_05_macera_harita")
	m.ui.close_all()
	# restorasyon
	GameState.add_item("Bakır Krallığı Bronz Taçı", 300, "eser", 0)
	GameState.add_item("Kayıp Vadi Bronz Kolyesi", 120, "eser", 0)
	m.ui.restore.open(GameState.inventory.size() - 1)
	await snap(dir, "f4_06_restorasyon_kirli")
	Restoration.brush(GameState.inventory[-1], 0.7)
	Restoration.apply_look(m.ui.restore.viewer.model, GameState.inventory[-1])
	m.ui.restore.stage = "report"
	m.ui.restore._fill()
	await snap(dir, "f4_07_restorasyon_rapor")
	m.ui.restore.close()
	m.ui.close_all()
	GameState.add_money(9000)
	GameState.xp = GameState.xp_for(8)
	GameState.buy_equipment("drone")
	GameState.upgrades["drone"] = 2
	place(World.RUIN_CENTER.x + 6.0, World.RUIN_CENTER.y + 6.0)
	m.vehicles.start_drone()
	m.vehicles.drone.global_position = Vector3(World.RUIN_CENTER.x, 40, World.RUIN_CENTER.y + 4.0)
	m.vehicles.drone_mode = "thermal"
	m.vehicles.hud._modes()
	await snap(dir, "f4_08_drone_termal")
	m.vehicles.drone_mode = "multi"
	m.vehicles.hud._modes()
	m.vehicles.hud._t = 9.0
	await snap(dir, "f4_09_drone_multispektral")
	m.vehicles.stop_drone()
	m.ui.photo.enter()
	m.ui.photo.filter = 1
	m.ui.photo._apply_filter()
	m.ui.photo._fill()
	await snap(dir, "f4_10_foto_modu")
	var fp: String = await m.ui.photo.take()
	print("[SHOT] foto kaydı: ", fp, " var=", FileAccess.file_exists(fp) if fp != "" else false)
	m.ui.photo.exit()
	m.player.toggle_view()
	await snap(dir, "f4_11_ucuncu_sahis")
	m.get_tree().quit()


func shots5(main, dir: String) -> void:
	m = main
	m.npcs.set_physics_process(false)
	m.ui.close_all()
	m.ui.help_panel.visible = false
	GameState.settings["tutorial"] = false
	m.atmo.auto_time = false
	GameState.time_of_day = 12.0
	GameState.weather = "acik"
	DirAccess.make_dir_recursive_absolute(dir)
	GameState.add_money(90000)
	GameState.xp = GameState.xp_for(10)
	for id in ["dalis", "tekne", "rov", "liftbag"]:
		GameState.buy_equipment(id)
	m.sea.boat.visible = true
	m.set_sea(true)
	m.player.pitch = -0.1
	await snap(dir, "f5_01_iskele")
	var sea: Sea = m.sea
	m.player.global_position = Sea.to_world(Sea.WRECK + Vector2(0, 8), -7.0)
	m.player.yaw = 0.0
	m.player.pitch = -0.25
	await snap(dir, "f5_02_batik_gemi")
	m.player.global_position = Sea.to_world(Sea.CITY + Vector2(0, 9), -10.5)
	m.player.yaw = 0.0
	m.player.pitch = -0.15
	await snap(dir, "f5_03_batik_sehir")
	sea.boat_lp = Vector2(-30, -10)
	sea.boat_yaw = -PI / 2
	sea.board(true)
	sea.sonar_on = true
	for i in 200:
		sea.drive_boat(0.1, Vector2(0.15, -1))
	await snap(dir, "f5_04_tekne_sonar")
	m.sea_hud.open_map()
	await snap(dir, "f5_05_deniz_haritasi")
	m.sea_hud.map_view.visible = false
	sea.launch_rov()
	for i in 25:
		sea.rov_step(0.1, Vector2(0, -1), -1.0, 0.0)
	await snap(dir, "f5_06_rov")
	sea.recall_rov()
	sea.board(false)
	m.set_sea(false)
	var lw: LivingWorld = m.living
	lw.set_day(9)
	m.atmo.set_weather("kar")
	m.atmo.cur_fog = 0.02
	place(-10, 12)
	m.player.yaw = 0.6
	m.player.pitch = -0.2
	for i in 30:
		await frames(1)
	await snap(dir, "f5_07_kis")
	lw.set_day(3)
	m.atmo.set_weather("kum")
	place(36, -34)
	for i in 40:
		await frames(1)
	await snap(dir, "f5_08_kum_firtinasi")
	lw.set_day(6)
	m.atmo.set_weather("acik")
	m.atmo.cur_fog = 0.008
	m.atmo.fog_tint.a = 0.0
	var r: Dictionary = lw.quake(Vector2(-20, 20), 4.5)
	var f: Dictionary = r["fissure"]
	place(f["x"] + 4.0, f["z"] + 4.0)
	m.player.yaw = PI * 0.25
	m.player.pitch = -0.45
	lw.shake = 0.0
	for i in 20:
		await frames(1)
	await snap(dir, "f5_09_deprem_yarik")
	GameState.saved_scans.append(LabData.serialize(make_scan("kulce", 13), "Külçe alanı"))
	m.ui.open_holo()
	var hr: HoloRoom = m.ui.holo
	for i in 40:
		await frames(1)
	await snap(dir, "f5_10_holo_oda")
	hr.select_anomaly(0)
	for i in 60:
		await frames(1)
	await snap(dir, "f5_11_holo_anomali")
	m.ui.close_all()
	for e in ["gpr", "rezistivite", "sismik"]:
		GameState.buy_equipment(e)
	GameState.upgrades["drone"] = 1
	var tk := first_of("kulce")
	place(tk["x"], tk["z"] + 1.0)
	GameState.battery = 100.0
	m.ui.open_fusion()
	m.ui.fusion.survey_here()
	m.ui.fusion.set_layer(1)
	for i in 30:
		await frames(1)
	await snap(dir, "f5_12_tarama_merkezi")
	m.ui.close_all()
	for id in Machines.DEFS:
		GameState.equipment.append("m_" + id)
	m.machines.refresh()
	place(Machines.PARK.x + 10.0, Machines.PARK.y + 12.0)
	m.player.yaw = PI * 0.95
	m.player.pitch = -0.15
	for i in 20:
		await frames(1)
	await snap(dir, "f5_13_makine_parki")
	var mc: Machines = m.machines
	place(mc.nodes["kamyon"].global_position.x + 1.0, mc.nodes["kamyon"].global_position.z)
	mc.enter("kamyon")
	for i in 40:
		await frames(1)
	await snap(dir, "f5_14_kamyon_yuk")
	mc.exit()
	GameState.time_of_day = 11.0
	for ci in [1, 2, 5]:
		var st: Dictionary = m.civs.sites[ci]
		place(st["pos"].x + 4.0, st["pos"].z + 13.0)
		m.player.yaw = atan2(-4.0, -13.0) + PI
		m.player.pitch = -0.05
		for i in 30:
			await frames(1)
		await snap(dir, "f5_15_uygarlik_%d" % ci)
	m.get_tree().quit()
