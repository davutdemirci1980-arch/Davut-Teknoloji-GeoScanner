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
	await frames(20)
	var y0: float = m.player.hero.body.position.y
	var legs: float = m.player.hero.leg_l.rotation.x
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

	# 12) Ana menü sahnesi
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	m.get_tree().root.add_child(menu)
	await frames(10)
	check("Ana menü yüklenir", menu.world != null and menu.cam != null)
	menu.queue_free()

	print("[TEST] SONUÇ: %d geçti, %d kaldı → %s" % [passed, failed, "BAŞARILI" if failed == 0 else "BAŞARISIZ"])
	GameState.reset_game()
	m.get_tree().quit(0 if failed == 0 else 1)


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
