class_name ScanCenter
extends PanelContainer
## Birleşik Tarama Merkezi (Faz 5): manyetik, GPR, rezistivite, termal, sismik ve sonar verisi.
## Her sensör YALNIZCA oyun dünyasının kendi gizli yapısından (hedefler, boşluklar, mineraller,
## yeraltı suyu) kendi fiziksel karakteriyle (derinlik sönümü, çözünürlük, neyi göremediği) ölçer.
## Gerçek dünyada tespit iddiası yoktur — tamamen kurgusal oyun mekaniği.
## Sensör füzyonu, 3D hacim, derinlik katmanı, otomatik sınıflandırma, geçmiş karşılaştırma,
## etkileşimli kesit ve oyun içi yapay zekâ analiz raporu.

const N := 16                 # 16×16 ızgara, 1 m aralık
const CELL := 1.0
const LAYERS := 12            # 0.5 m katman → 6 m
const LH := 0.5
const SENSORS := ["mag", "gpr", "res", "therm", "seis", "sonar"]
const SENSOR_NAMES := {"mag": "Manyetik", "gpr": "GPR (yer radarı)", "res": "Rezistivite", "therm": "Termal",
	"seis": "Sismik", "sonar": "Sonar"}
## Sensörün açılması için gereken ekipman / koşul
const SENSOR_REQ := {"mag": "", "gpr": "gpr", "res": "rezistivite", "therm": "drone", "seis": "sismik", "sonar": "tekne"}
const MAX_HISTORY := 10

var main
var view: SubViewportContainer
var vp: SubViewport
var pivot: Node3D
var cam: Camera3D
var side: VBoxContainer
var info: Label
var slice_rect: TextureRect
var cur: Dictionary = {}       # açık tarama (çözülmüş)
var cur_idx := -1
var channel := "fusion"
var layer := 0
var section_row := -1          # etkileşimli düşey kesit satırı (-1: yatay kesit)
var dragging := false


# ============================================================ ölçüm (dünyadan)
## Bir noktada dünyanın gizli bileşenleri: metal, boşluk, mineral, su
static func components(w: World, p: Vector3) -> Dictionary:
	var metal := 0.0
	for t in w.targets:
		if t["found"] or absf(t["x"] - p.x) > 4.0 or absf(t["z"] - p.z) > 4.0:
			continue
		var d := p.distance_to(w.target_pos(t))
		var r: float = 0.35 + 0.3 * World.TYPES[t["type"]]["mass"]
		metal = maxf(metal, 1.0 / (1.0 + pow(d / r, 3.0)))
	var vd := 0.0
	for v in w.voids:
		var a: AABB = v["aabb"]
		vd = maxf(vd, exp(-p.distance_to(p.clamp(a.position, a.end)) * 2.2))
	var mn := 0.0
	for m in w.minerals:
		if m["found"] or absf(m["x"] - p.x) > 4.0 or absf(m["z"] - p.z) > 4.0:
			continue
		var dh := Vector2(m["x"] - p.x, m["z"] - p.z).length()
		var dz := maxf(0.0, (w.base_height_at(m["x"], m["z"]) - p.y) - 0.3)
		mn += float(m["strength"]) * 0.45 * exp(-pow(dh / 1.6, 2.0)) * exp(-dz * 1.6)
	var depth := w.base_height_at(p.x, p.z) - p.y
	var water := clampf((depth - w.water_table(p.x, p.z)) * 2.0, 0.0, 1.0)
	return {"metal": metal, "void": vd, "mineral": minf(mn, 1.0), "water": water, "depth": depth}

## Sensör yanıtı: her sensör farklı fiziksel özelliğe duyarlı
static func sensor_value(s: String, c: Dictionary, wet: float, in_water: bool) -> float:
	var d: float = c["depth"]
	match s:
		"mag":      # yalnız ferromanyetik/iletken kütle ve manyetik mineral; boşluğu göremez
			return clampf((c["metal"] + c["mineral"] * 0.8) * exp(-d * 0.18), -1, 1)
		"gpr":      # dielektrik karşıtlık yansıması; ıslak zeminde ve su tablası altında hızla söner
			var att: float = exp(-d * (0.22 + wet * 0.5)) * (1.0 - c["water"] * 0.7)
			return clampf((c["metal"] * 0.85 + c["void"] * 0.95 + c["mineral"] * 0.15) * att, -1, 1)
		"res":      # hava boşluğu yüksek direnç (+), su ve metal iletken (−)
			return clampf(c["void"] * 0.9 - c["water"] * 0.6 - c["metal"] * 0.5, -1, 1)
		"therm":    # yalnız sığ: boşluk üstünde ısı farkı; 1.5 m altını görmez
			return clampf(c["void"] * exp(-d * 1.6) * 0.8 + c["metal"] * exp(-d * 2.5) * 0.2, -1, 1)
		"seis":     # derin, kaba çözünürlük: büyük boşluklar; küçük metal görünmez
			return clampf(c["void"] * 0.85 * (0.6 + minf(d, 4.0) * 0.1), -1, 1)
		"sonar":    # yalnız su altında çalışır
			return clampf((c["metal"] * 0.7 + c["void"] * 0.6) * exp(-d * 0.6), -1, 1) if in_water else 0.0
	return 0.0

static func available(s: String) -> bool:
	var req: String = SENSOR_REQ[s]
	if req == "":
		return true
	if req == "drone":
		return int(GameState.upgrades.get("drone", 0)) >= 1
	return GameState.has_eq(req)

## Oyuncunun konumunda tarama: mevcut sensörlerle hacim ölçümü (gürültü dahil)
static func survey(w: World, center: Vector3, wet: float, seed_v: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var origin := Vector2(center.x - (N - 1) * 0.5 * CELL, center.z - (N - 1) * 0.5 * CELL)
	var in_water := w.lake_r > 0.0 and Vector2(center.x, center.z).distance_to(w.lake_center) < w.lake_r
	var used := []
	for s in SENSORS:
		if available(s) and (s != "sonar" or in_water):
			used.append(s)
	var data := {}
	for s in used:
		data[s] = PackedFloat32Array()
		data[s].resize(N * N * LAYERS)
	for x in N:
		for y in N:
			var wx := origin.x + x * CELL
			var wz := origin.y + y * CELL
			var g := w.base_height_at(wx, wz)
			for z in LAYERS:
				var c := components(w, Vector3(wx, g - (z + 0.5) * LH, wz))
				for s in used:
					var noise := 0.04 if s != "seis" else 0.07
					data[s][(x * N + y) * LAYERS + z] = sensor_value(s, c, wet, in_water) + rng.randf_range(-noise, noise)
	# kaba çözünürlüklü sensörler: komşu ortalaması (sismik, rezistivite)
	for s in ["seis", "res"]:
		if data.has(s):
			data[s] = _blur(data[s])
	return {"x": origin.x, "z": origin.y, "cx": center.x, "cz": center.z, "sensors": used, "data": data,
		"day": int(GameState.living.get("day", 0)), "date": Time.get_datetime_string_from_system()}

static func _blur(a: PackedFloat32Array) -> PackedFloat32Array:
	var o := a.duplicate()
	for x in N:
		for y in N:
			for z in LAYERS:
				var s := 0.0
				var n := 0
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						var xx: int = x + dx
						var yy: int = y + dy
						if xx < 0 or yy < 0 or xx >= N or yy >= N:
							continue
						s += a[(xx * N + yy) * LAYERS + z]
						n += 1
				o[(x * N + y) * LAYERS + z] = s / n
	return o

## Sensör füzyonu: her kanalı kendi dağılımına göre normalize et, ağırlıklı birleştir.
## İşaret: metal (+), boşluk (−) — rezistivite ve sismik boşluğu pozitif gösterdiği için ters çevrilir.
static func fusion(r: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(N * N * LAYERS)
	var wts := {"mag": 1.0, "gpr": 0.7, "res": 0.8, "therm": 0.4, "seis": 0.6, "sonar": 0.6}
	var wsum := 0.0
	for s in r["sensors"]:
		wsum += wts[s]
	# bölgesel trend giderme: her sensörün her katmandaki medyanı çıkarılır (yeraltı suyu gibi yaygın katmanlar)
	var dt := {}
	for s in r["sensors"]:
		var a: PackedFloat32Array = r["data"][s].duplicate()
		for z in LAYERS:
			var vals := []
			for x in N:
				for y in N:
					vals.append(a[(x * N + y) * LAYERS + z])
			vals.sort()
			var med: float = vals[vals.size() / 2]
			for x in N:
				for y in N:
					a[(x * N + y) * LAYERS + z] -= med
		dt[s] = a
	for i in out.size():
		var mag: float = dt["mag"][i] if dt.has("mag") else 0.0
		var v := 0.0
		for s in r["sensors"]:
			var x: float = dt[s][i]
			match s:
				"mag": v += x * wts[s]
				"gpr": v += (x if mag > 0.25 else -x) * wts[s]     # GPR yansıması: manyetik eşlikse metal, yoksa boşluk
				"res", "seis", "therm": v -= x * wts[s]
				"sonar": v += x * wts[s]
		out[i] = clampf(v / maxf(wsum, 0.001) * 1.6, -1.0, 1.0)
	return out

## Otomatik sınıflandırma: füzyon kümeleri + sensör imzası
static func classify(r: Dictionary) -> Array:
	var f: PackedFloat32Array = r["fusion"] if r.has("fusion") else fusion(r)
	var seen := {}
	var out := []
	for i in f.size():
		if seen.has(i) or absf(f[i]) < 0.22:
			continue
		var sgn := signf(f[i])
		var stack := [i]
		seen[i] = true
		var cells := []
		while not stack.is_empty():
			var c: int = stack.pop_back()
			cells.append(c)
			var x := c / (N * LAYERS)
			var y := (c / LAYERS) % N
			var z := c % LAYERS
			for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				var nz: int = z + d.z
				if nx < 0 or ny < 0 or nz < 0 or nx >= N or ny >= N or nz >= LAYERS:
					continue
				var ni := (nx * N + ny) * LAYERS + nz
				if not seen.has(ni) and signf(f[ni]) == sgn and absf(f[ni]) >= 0.22:
					seen[ni] = true
					stack.append(ni)
		if cells.size() < 2:
			continue
		var sig := {}
		for s in r["sensors"]:
			var a := 0.0
			for c in cells:
				a += r["data"][s][c]
			sig[s] = a / cells.size()
		var zmin := 99
		var zmax := 0
		var cx := 0.0
		var cy := 0.0
		for c in cells:
			zmin = mini(zmin, c % LAYERS)
			zmax = maxi(zmax, c % LAYERS)
			cx += c / (N * LAYERS)
			cy += (c / LAYERS) % N
		cx /= cells.size()
		cy /= cells.size()
		var label := "Belirsiz"
		var mag: float = sig.get("mag", 0.0)
		var res: float = sig.get("res", 0.0)
		if sgn > 0:
			if mag > 0.3 and (res < 0.0 or not sig.has("res")):
				label = "Metal kütle"
			elif mag > 0.1 and zmax <= 2:
				label = "Mineralli toprak"
			else:
				label = "Metal kütle" if mag > 0.25 else "Belirsiz pozitif"
		else:
			var ext := cells.size()
			if res > 0.15 or sig.get("seis", 0.0) > 0.15 or sig.get("gpr", 0.0) > 0.15:
				label = "Oda / büyük boşluk" if ext >= 40 else ("Tünel / boşluk" if ext >= 8 else "Küçük boşluk")
			elif res < -0.2:
				label = "Yeraltı suyu"
		# güven: anomaliyi gören sensör sayısı
		var seers := 0
		for s in sig:
			if absf(sig[s]) > 0.12:
				seers += 1
		out.append({"label": label, "cells": cells.size(), "x": cx, "y": cy, "wx": float(r["x"]) + cx * CELL, "wz": float(r["z"]) + cy * CELL,
			"depth_top": zmin * LH, "depth_bottom": (zmax + 1) * LH, "sig": sig, "conf": float(seers) / maxf(r["sensors"].size(), 1)})
	out.sort_custom(func(a, b): return a["cells"] > b["cells"])
	return out

## Oyun içi yapay zekâ raporu — yalnızca bu taramanın verisinden, kurgusal
static func ai_report(r: Dictionary, cls: Array, prev = null) -> String:
	var s := "Oyun içi YZ analiz raporu (kurgusal oyun verisi — gerçek dünyada tespit değildir)\n"
	var names := []
	for k in r["sensors"]:
		names.append(SENSOR_NAMES[k])
	s += "Kullanılan sensörler (%d): %s\n" % [names.size(), ", ".join(names)]
	if cls.is_empty():
		s += "Eşik üstü anomali yok. Öneri: başka bir alanı tarayın."
	else:
		for i in mini(cls.size(), 5):
			var c: Dictionary = cls[i]
			s += "%d) %s · %.1f–%.1f m · %d hücre · güven %%%d\n" % [i + 1, c["label"], c["depth_top"], c["depth_bottom"], c["cells"], int(c["conf"] * 100)]
		var top: Dictionary = cls[0]
		match top["label"]:
			"Metal kütle": s += "Öneri: en büyük metal kütleyi kazın (yön: %.0f, %.0f)." % [top["wx"], top["wz"]]
			"Yeraltı suyu": s += "Öneri: su seviyesi sığ, pompa bulundurun."
			"Mineralli toprak": s += "Öneri: mineralli toprak yanıltıcı olabilir, dedektör ayrımını açın."
			_: s += "Öneri: yapı/boşluk olası, kazıda çökme riskine dikkat."
	if names.size() < 3:
		s += "\nNot: daha fazla sensör (GPR, rezistivite, sismik) füzyon güvenini artırır."
	if prev != null:
		s += "\n" + compare(prev, r)
	return s

static func compare(a: Dictionary, b: Dictionary) -> String:
	var d := Vector2(float(a["cx"]) - float(b["cx"]), float(a["cz"]) - float(b["cz"])).length()
	if d > 3.0:
		return "Geçmiş karşılaştırma: önceki tarama %.0f m uzakta, aynı alan değil." % d
	# ham sensör verisi karşılaştırılır (ortak sensörler); gürültü payının üstündeki farklar sayılır
	var changed := 0
	var total := N * N * LAYERS
	for i in total:
		for s in a["sensors"]:
			if b["data"].has(s) and absf(float(a["data"][s][i]) - float(b["data"][s][i])) > 0.25:
				changed += 1
				break
	return "Geçmiş karşılaştırma (gün %d → %d): %d hücre (%%%d) değişti%s." % [int(a["day"]), int(b["day"]), changed,
		int(changed * 100.0 / total), " — kazı/deprem ya da bulunan eser" if changed > 5 else ", alan sabit"]


# ============================================================ kayıt
static func pack(r: Dictionary) -> Dictionary:
	var o := r.duplicate()
	var d := {}
	for s in r["data"]:
		d[s] = Marshalls.raw_to_base64((r["data"][s] as PackedFloat32Array).to_byte_array().compress(FileAccess.COMPRESSION_DEFLATE))
	o["data"] = d
	o.erase("fusion")
	return o

static func unpack(o: Dictionary) -> Dictionary:
	var r := o.duplicate()
	var d := {}
	for s in o["data"]:
		d[s] = Marshalls.base64_to_raw(str(o["data"][s])).decompress(N * N * LAYERS * 4, FileAccess.COMPRESSION_DEFLATE).to_float32_array()
	r["data"] = d
	r["fusion"] = fusion(r)
	return r


# ============================================================ arayüz
func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.05, 0.98)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := Label.new()
	t.text = "BİRLEŞİK TARAMA MERKEZİ  ·  sensör füzyonu (kurgusal oyun verisi)"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	top.add_child(t)
	_b(top, "Kapat", func(): visible = false, Vector2(110, 50))
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(left)
	view = SubViewportContainer.new()
	view.stretch = true
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.gui_input.connect(_input_view)
	left.add_child(view)
	vp = SubViewport.new()
	vp.own_world_3d = true
	view.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.7)
	we.environment = env
	vp.add_child(we)
	pivot = Node3D.new()
	vp.add_child(pivot)
	cam = Camera3D.new()
	cam.position = Vector3(0, 14, 18)
	cam.rotation.x = -0.65
	vp.add_child(cam)
	slice_rect = TextureRect.new()
	slice_rect.custom_minimum_size = Vector2(0, 190)
	slice_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	slice_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	slice_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	slice_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	slice_rect.gui_input.connect(_input_slice)
	left.add_child(slice_rect)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(380, 0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(sc)
	side = VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(side)

func _b(p: Control, text: String, cb: Callable, ms := Vector2(0, 46), on := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = ms
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.button_pressed = on
	b.pressed.connect(cb)
	p.add_child(b)
	return b

func _l(text: String, size := 16, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	side.add_child(l)
	return l

func open(m) -> void:
	main = m
	position = Vector2.ZERO
	size = get_viewport_rect().size
	visible = true
	if cur_idx < 0 and not GameState.fusion_history.is_empty():
		show_scan(GameState.fusion_history.size() - 1)
	else:
		_fill()

## Oyuncunun bulunduğu alanı tüm mevcut sensörlerle tara (batarya harcar)
func survey_here() -> String:
	if main.in_sea or main.in_cave:
		return "Füzyon taraması yalnızca yüzeyde yapılabilir."
	if GameState.battery < 10.0:
		return "Batarya yetersiz (en az %10)."
	GameState.battery -= 10.0
	var p: Vector3 = main.player.global_position
	var r := survey(main.world, p, main.living.wetness if main.living else 0.0, randi())
	GameState.fusion_history.append(pack(r))
	while GameState.fusion_history.size() > MAX_HISTORY:
		GameState.fusion_history.pop_front()
	GameState.add_xp(15)
	GameState.save_game()
	show_scan(GameState.fusion_history.size() - 1)
	return "Füzyon taraması tamam: %d sensör, %d anomali." % [r["sensors"].size(), cur["cls"].size()]

func show_scan(i: int) -> void:
	cur_idx = i
	cur = unpack(GameState.fusion_history[i])
	cur["cls"] = classify(cur)
	if channel != "fusion" and not cur["data"].has(channel):
		channel = "fusion"
	rebuild()

func channel_data() -> PackedFloat32Array:
	return cur["fusion"] if channel == "fusion" else cur["data"][channel]

func _prev_same_area():
	if cur_idx <= 0:
		return null
	for j in range(cur_idx - 1, -1, -1):
		var o: Dictionary = GameState.fusion_history[j]
		if Vector2(float(o["cx"]) - float(cur["cx"]), float(o["cz"]) - float(cur["cz"])).length() < 3.0:
			return unpack(o)
	return null

func rebuild() -> void:
	_build_volume()
	_build_slice()
	_fill()

func voxel_count() -> int:
	var n := 0
	for c in pivot.get_children():
		if c is MultiMeshInstance3D and not c.is_queued_for_deletion():
			n += c.multimesh.instance_count
	return n

func _build_volume() -> void:
	for c in pivot.get_children():
		c.queue_free()
	if cur.is_empty():
		return
	var d := channel_data()
	var cells := []
	for x in N:
		for y in N:
			for z in LAYERS:
				var val: float = d[(x * N + y) * LAYERS + z]
				if absf(val) >= 0.2 and z >= layer:
					cells.append([x, y, z, val])
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bx := BoxMesh.new()
	bx.size = Vector3(0.9, 0.45, 0.9)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bx.material = mat
	mm.mesh = bx
	mm.instance_count = cells.size()
	for i in cells.size():
		var c: Array = cells[i]
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(c[0] - N * 0.5, -c[2] * LH * 1.6, c[1] - N * 0.5)))
		var col := LabData.palette("rainbow", c[3])
		col.a = clampf(absf(c[3]), 0.25, 0.85)
		mm.set_instance_color(i, col)
	mmi.multimesh = mm
	pivot.add_child(mmi)
	# yüzey çerçevesi + katman düzlemi
	var fr := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(N, N)
	fr.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.4, 0.8, 1.0, 0.12)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fr.material_override = fm
	fr.position = Vector3(-0.5, -layer * LH * 1.6 + 0.3, -0.5)
	pivot.add_child(fr)

## Kesit görüntüsü: yatay (seçili katman) ya da düşey (dokunulan satır boyunca)
func _build_slice() -> void:
	if cur.is_empty():
		slice_rect.texture = null
		return
	var d := channel_data()
	var img: Image
	if section_row < 0:
		img = Image.create(N, N, false, Image.FORMAT_RGB8)
		for x in N:
			for y in N:
				img.set_pixel(x, y, LabData.palette("rainbow", d[(x * N + y) * LAYERS + layer]))
	else:
		img = Image.create(N, LAYERS, false, Image.FORMAT_RGB8)
		for x in N:
			for z in LAYERS:
				img.set_pixel(x, z, LabData.palette("rainbow", d[(x * N + section_row) * LAYERS + z]))
	slice_rect.texture = ImageTexture.create_from_image(img)

func slice_value(x: int, y_or_z: int) -> float:
	var d := channel_data()
	if section_row < 0:
		return d[(x * N + y_or_z) * LAYERS + layer]
	return d[(x * N + section_row) * LAYERS + y_or_z]

func set_channel(c: String) -> void:
	channel = c
	rebuild()

func set_layer(z: int) -> void:
	layer = clampi(z, 0, LAYERS - 1)
	rebuild()

func set_section(row: int) -> void:
	section_row = row
	_build_slice()
	_fill()

func _fill() -> void:
	for c in side.get_children():
		c.queue_free()
	_b(side, "Burayı Füzyonla Tara (%10 batarya)", func():
		main.ui.toast(survey_here(), 4.0), Vector2(0, 54), true)
	_l("Sensörler", 17, Color(1, 0.85, 0.4))
	for s in SENSORS:
		var ok := available(s)
		var req: String = SENSOR_REQ[s]
		var how := "hazır" if ok else ("Mağaza: %s" % (GameState.EQUIPMENT[req]["name"] if GameState.EQUIPMENT.has(req) else "Drone Paketi Sv1"))
		if s == "sonar":
			how += " · yalnız göl/su üstünde"
		_l("%s %s — %s" % ["●" if ok else "○", SENSOR_NAMES[s], how], 14, Color(0.6, 1, 0.6) if ok else Color(0.7, 0.7, 0.7))
	if cur.is_empty():
		_l("Henüz füzyon taraması yok. Arazide bir noktaya git ve yukarıdaki düğmeyle tara. Sonuçlar yalnızca oyun dünyasından ölçülür.", 15)
		return
	_l("Kanal", 17, Color(1, 0.85, 0.4))
	var row := HFlowContainer.new()
	side.add_child(row)
	_b(row, "Füzyon", func(): set_channel("fusion"), Vector2(100, 44), channel == "fusion")
	for s in cur["sensors"]:
		var ss: String = s
		_b(row, SENSOR_NAMES[s].split(" ")[0], func(): set_channel(ss), Vector2(100, 44), channel == ss)
	_l("Derinlik katmanı: %.1f–%.1f m" % [layer * LH, (layer + 1) * LH], 17, Color(1, 0.85, 0.4))
	var lr := HBoxContainer.new()
	side.add_child(lr)
	_b(lr, "▲ Sığ", func(): set_layer(layer - 1), Vector2(110, 44))
	_b(lr, "▼ Derin", func(): set_layer(layer + 1), Vector2(110, 44))
	_b(lr, "Yatay" if section_row >= 0 else "Kesit: dokun", func(): set_section(-1), Vector2(130, 44), section_row < 0)
	if section_row >= 0:
		_l("Düşey kesit: satır %d (alt görüntüye dokunarak değiştir)" % section_row, 13)
	_l("Otomatik sınıflandırma (%d)" % cur["cls"].size(), 17, Color(1, 0.85, 0.4))
	for i in mini(cur["cls"].size(), 8):
		var c: Dictionary = cur["cls"][i]
		_l("%d. %s · %.1f–%.1f m · güven %%%d" % [i + 1, c["label"], c["depth_top"], c["depth_bottom"], int(c["conf"] * 100)], 14)
	_l("Geçmiş taramalar", 17, Color(1, 0.85, 0.4))
	for j in GameState.fusion_history.size():
		var jj := j
		var o: Dictionary = GameState.fusion_history[j]
		_b(side, "%d. Gün %d · (%.0f, %.0f) · %d sensör" % [j + 1, int(o["day"]) + 1, float(o["cx"]), float(o["cz"]), o["sensors"].size()], func(): show_scan(jj), Vector2(0, 42), jj == cur_idx)
	_b(side, "YZ Analiz Raporu", func():
		info.text = ai_report(cur, cur["cls"], _prev_same_area())
		if main.audio:
			main.audio.narrate(info.text.split("\n")[2] if info.text.split("\n").size() > 2 else info.text), Vector2(0, 50), true)
	info = _l("", 14, Color(0.8, 0.95, 1.0))

func _input_view(e: InputEvent) -> void:
	if e is InputEventMouseButton or e is InputEventScreenTouch:
		dragging = e.pressed
	elif (e is InputEventMouseMotion or e is InputEventScreenDrag) and dragging:
		pivot.rotation.y += e.relative.x * 0.01

func _input_slice(e: InputEvent) -> void:
	if cur.is_empty():
		return
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
		var tex_size := slice_rect.size
		var s := minf(tex_size.x, tex_size.y * N / float(N if section_row < 0 else LAYERS))
		var y := clampi(int(e.position.y / tex_size.y * N), 0, N - 1)
		set_section(y)

func _process(delta: float) -> void:
	if visible and not dragging:
		pivot.rotation.y += delta * 0.2
