class_name DiagPanel
extends PanelContainer
## Geliştirici tanılama paneli (Faz 5): canlı FPS / kare süresi, bellek, CPU (işlem/fizik süresi),
## GPU (adaptör, video belleği, çizim çağrısı — cihaz destekliyorsa), yüklü bölgeler, aktif yapay zekâ,
## fizik performansı, hata günlüğü, kayıt bütünlüğü denetimi ve oyun içi otomatik testler (yıkıcı değil).
## Ölçülemeyen değerler "desteklenmiyor" olarak gösterilir; uydurma değer üretilmez.

static var events: Array = []     # oyun içi uyarı/hata günlüğü (en çok 60)

var main
var live: Label
var body: VBoxContainer
var out: Label
var _t := 0.0
var _fps_hist: Array = []


static func note(level: String, msg: String) -> void:
	events.append("[%s] %s %s" % [Time.get_time_string_from_system(), level, msg])
	if events.size() > 60:
		events.pop_front()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.93)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := Label.new()
	t.text = "GELİŞTİRİCİ TANILAMA"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color(0.5, 1.0, 0.5))
	top.add_child(t)
	for b in [["Kayıt Denetimi", check_save], ["Otomatik Testler", run_self_tests], ["Hata Günlüğü", show_log], ["Kapat", func(): visible = false]]:
		var bt := Button.new()
		bt.text = b[0]
		bt.custom_minimum_size = Vector2(170, 50)
		bt.focus_mode = Control.FOCUS_NONE
		var cb: Callable = b[1]
		bt.pressed.connect(func():
			var r = cb.call()
			if r is String:
				out.text = r)
		top.add_child(bt)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(body)
	live = Label.new()
	live.add_theme_font_size_override("font_size", 15)
	live.add_theme_color_override("font_color", Color(0.7, 1.0, 0.7))
	body.add_child(live)
	out = Label.new()
	out.autowrap_mode = TextServer.AUTOWRAP_WORD
	out.add_theme_font_size_override("font_size", 14)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(out)


func open(m) -> void:
	main = m
	position = Vector2.ZERO
	size = get_viewport_rect().size
	visible = true
	refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _t > 0.5:
		_t = 0.0
		refresh()


# ------------------------------------------------------------ canlı ölçümler
func metrics() -> Dictionary:
	var fps := Engine.get_frames_per_second()
	_fps_hist.append(fps)
	if _fps_hist.size() > 60:
		_fps_hist.pop_front()
	var mn := 9999.0
	for f in _fps_hist:
		mn = minf(mn, f)
	var vmem := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	return {
		"fps": fps, "fps_min": mn, "frame_ms": 1000.0 / maxf(fps, 1.0),
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"ram_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"ram_peak_mb": Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0,
		"vmem_mb": vmem / 1048576.0,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"prims": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"phys_active": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		"phys_pairs": Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),
		"phys_islands": Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT),
		"gpu": RenderingServer.get_video_adapter_name(), "gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"cpu": OS.get_processor_name(), "cores": OS.get_processor_count(),
	}

func regions() -> Array:
	var r := []
	var w: World = main.world
	var vis := 0
	for c in w.chunk_meshes:
		if c.visible:
			vis += 1
	r.append("Ana vadi: %d/%d arazi parçası görünür (görüş %.0f m)" % [vis, w.chunk_meshes.size(), w.view_distance])
	if main.sea:
		r.append("Deniz bölgesi: %s" % ("AKTİF (oyuncu içeride)" if main.in_sea else "yüklü, gizli"))
	if main.underground:
		r.append("Yeraltı kompleksi: %s" % ("AKTİF" if main.in_cave else "yüklü, gizli"))
	if main.living:
		r.append("Deprem yarıkları: %d · Mağara galerisi: %s" % [GameState.living.get("fissures", []).size(), "açık" if GameState.living.get("cave_open", false) else "kapalı"])
	return r

func ai_summary() -> String:
	var n: int = main.npcs.list.size() if main.npcs else 0
	var rv: int = main.npcs.rivals.size() if main.npcs else 0
	return "Aktif yapay zekâ: %d NPC, %d rakip ekip" % [n, rv]

func refresh() -> void:
	if main == null:
		return
	var m := metrics()
	var s := "FPS %.0f (son 30 sn en düşük %.0f) · kare %.1f ms · hedef %s FPS\n" % [m["fps"], m["fps_min"], m["frame_ms"], str(GameState.settings.get("fps", 60))]
	s += "CPU: %s (%d çekirdek) · işlem %.2f ms · fizik %.2f ms\n" % [m["cpu"], m["cores"], m["process_ms"], m["physics_ms"]]
	s += "RAM (betik/motor statik): %.1f MB · tepe %.1f MB · düğüm %d\n" % [m["ram_mb"], m["ram_peak_mb"], m["nodes"]]
	s += "GPU: %s %s · " % [m["gpu_vendor"], m["gpu"]]
	s += ("video belleği %.1f MB" % m["vmem_mb"]) if m["vmem_mb"] > 0.0 else "video belleği: bu sürücüde desteklenmiyor"
	s += " · çizim çağrısı %d · nesne %d · üçgen %d\n" % [m["draw_calls"], m["objects"], m["prims"]]
	s += "Fizik: aktif gövde %d · çarpışma çifti %d · ada %d\n" % [m["phys_active"], m["phys_pairs"], m["phys_islands"]]
	s += ai_summary() + "\n"
	s += "Yüklü bölgeler:\n  " + "\n  ".join(regions())
	live.text = s


# ------------------------------------------------------------ kayıt bütünlüğü
func check_save() -> String:
	var lines := []
	var ok := true
	if not FileAccess.file_exists(GameState.SAVE_PATH):
		return "Kayıt dosyası yok (yeni oyun). Denetlenecek veri bulunmuyor."
	var txt := FileAccess.get_file_as_string(GameState.SAVE_PATH)
	var d = JSON.parse_string(txt)
	if not d is Dictionary:
		return "HATA: Kayıt dosyası JSON olarak okunamadı (%d bayt)." % txt.length()
	lines.append("Dosya: %d KB, JSON geçerli" % (txt.length() / 1024))
	var ver := int(d.get("version", 0))
	if ver != GameState.SAVE_VERSION:
		lines.append("UYARI: sürüm %d (beklenen %d) — yükleyici dönüştürür" % [ver, GameState.SAVE_VERSION])
	for k in ["money", "xp", "inventory", "found_ids", "player"]:
		if not d.has(k):
			ok = false
			lines.append("HATA: eksik alan '%s'" % k)
	var hs := GameState.decode_heights(main.world.heights.size())
	if str(d.get("heights", "")) != "":
		if hs.size() == main.world.heights.size():
			lines.append("Arazi yükseklikleri: %d hücre çözüldü" % hs.size())
		else:
			ok = false
			lines.append("HATA: arazi verisi bozuk")
	var ids := {}
	for id in d.get("found_ids", []):
		if ids.has(int(id)):
			lines.append("UYARI: tekrarlanan bulgu kimliği %d" % int(id))
		ids[int(id)] = true
	var bad_scans := 0
	for sc in d.get("saved_scans", []):
		if not (sc is Dictionary and sc.has("data") and sc.has("size")):
			bad_scans += 1
	lines.append("Lab taramaları: %d (%d bozuk)" % [d.get("saved_scans", []).size(), bad_scans])
	if bad_scans > 0:
		ok = false
	var bad_f := 0
	for f in d.get("fusion_history", []):
		var r := ScanCenter.unpack(f)
		if (r["data"].get("mag", PackedFloat32Array()) as PackedFloat32Array).size() != ScanCenter.N * ScanCenter.N * ScanCenter.LAYERS:
			bad_f += 1
	lines.append("Füzyon taramaları: %d (%d bozuk)" % [d.get("fusion_history", []).size(), bad_f])
	if bad_f > 0:
		ok = false
	var sea: Dictionary = d.get("sea", {})
	if sea.has("revealed"):
		var rv := GameState.decode_bytes(sea["revealed"], main.sea.revealed.size())
		lines.append("Sonar haritası: %d hücre" % rv.size())
		if rv.size() != main.sea.revealed.size():
			ok = false
			lines.append("HATA: sonar haritası boyutu hatalı")
	if float(d.get("money", 0)) < 0:
		ok = false
		lines.append("HATA: negatif bakiye")
	lines.push_front("KAYIT BÜTÜNLÜĞÜ: %s" % ("SAĞLAM" if ok else "SORUNLU"))
	note("BİLGİ" if ok else "HATA", lines[0])
	return "\n".join(lines)


# ------------------------------------------------------------ otomatik testler (yıkıcı değil)
func run_self_tests() -> String:
	var res := []
	var w: World = main.world
	var pass_n := 0
	var tests := []
	var p: Vector3 = main.player.global_position
	tests.append(["Arazi yüksekliği sayısal", not is_nan(w.height_at(p.x, p.z))])
	var space: PhysicsDirectSpaceState3D = main.player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(0, 60, 0), Vector3(0, -60, 0))
	tests.append(["Fizik: zemine ışın çarpıyor", not space.intersect_ray(q).is_empty()])
	var ids := {}
	var dup := false
	for t in w.targets:
		if ids.has(int(t["id"])):
			dup = true
		ids[int(t["id"])] = true
	tests.append(["Hedef kimlikleri benzersiz (%d)" % w.targets.size(), not dup])
	var ser := JSON.stringify({"money": GameState.money, "inv": GameState.inventory})
	var back = JSON.parse_string(ser)
	tests.append(["Kayıt verisi serileştirme gidiş-dönüş", back is Dictionary and int(back["money"]) == GameState.money])
	tests.append(["Ses veriyolu hazır", AudioServer.bus_count >= 1])
	tests.append(["Atmosfer hava durumu geçerli", Atmosphere.WEATHERS.has(GameState.weather)])
	var r := ScanCenter.survey(w, p, 0.0, 7)
	tests.append(["Füzyon sensörü ölçüm üretir", (r["data"]["mag"] as PackedFloat32Array).size() == ScanCenter.N * ScanCenter.N * ScanCenter.LAYERS])
	tests.append(["Oyuncu dünya sınırı içinde", absf(p.x) < 70 or main.in_sea])
	tests.append(["FPS > 0", Engine.get_frames_per_second() > 0])
	for t in tests:
		if t[1]:
			pass_n += 1
		res.append("%s  %s" % ["GEÇTİ" if t[1] else "KALDI", t[0]])
	res.push_front("Oyun içi otomatik testler: %d/%d geçti" % [pass_n, tests.size()])
	note("BİLGİ" if pass_n == tests.size() else "HATA", res[0])
	return "\n".join(res)

func self_test_counts() -> Vector2i:
	var t := run_self_tests()
	var head := t.split("\n")[0]
	var nums := head.get_slice(": ", 1).get_slice(" ", 0).split("/")
	return Vector2i(int(nums[0]), int(nums[1]))


# ------------------------------------------------------------ hata günlüğü
func show_log() -> String:
	var s := "Oyun içi günlük (%d kayıt):\n" % events.size()
	s += "\n".join(events.slice(maxi(0, events.size() - 25))) if not events.is_empty() else "(boş)"
	var lp := "user://logs/godot.log"
	if FileAccess.file_exists(lp):
		var f := FileAccess.open(lp, FileAccess.READ)
		var errs := []
		while not f.eof_reached():
			var ln := f.get_line()
			if "ERROR" in ln or "WARNING" in ln:
				errs.append(ln)
		s += "\n\nMotor günlüğü (son hata/uyarılar, %d):\n" % errs.size() + "\n".join(errs.slice(maxi(0, errs.size() - 15)))
	else:
		s += "\n\nMotor günlük dosyası bu platformda kapalı."
	return s
