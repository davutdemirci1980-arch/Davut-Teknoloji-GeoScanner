class_name HoloRoom
extends PanelContainer
## Holografik Analiz Odası (Faz 5) — Kâşif Merkezi'nde.
## Masadaki hologram YALNIZCA oyuncunun kaydettiği gradyometre taramalarından (GameState.saved_scans)
## ve tarama alanının oyun dünyasındaki arazi yüksekliklerinden kurulur; uydurma grafik yoktur.
## Döndürülebilir arazi, saydam yeraltı vokselleri, hareketli tarama çizgisi, derinlik katmanı
## aç/kapa, seçilen anomaliye kamera yakınlaştırma, ışıklı kontrol paneli, sesli (TTS) Türkçe
## sonuç ve iki taramanın karşılaştırması. Tamamen kurgusal oyun dünyasına aittir.

const TABLE_Y := 1.0
const HOLO_Y := 1.95           # hologram zemin (yüzey) seviyesi
const HOLO_R := 0.85           # masadaki hologram yarıçapı
const BANDS := [[0, 4, "0–2 m"], [4, 8, "2–4 m"], [8, 12, "4–6 m"]]
const THR := 0.45

var main
var view: SubViewportContainer
var vp: SubViewport
var cam: Camera3D
var holo: Node3D              # döndürülen hologram kökü
var scan_line: MeshInstance3D
var side: VBoxContainer
var title_lbl: Label
var info: Label
var subtitle: Label
var scan_a: Gradiometer = null
var scan_b: Gradiometer = null
var idx_a := -1
var idx_b := -1
var anoms: Array = []
var band_nodes: Array = []    # her derinlik bandı için MultiMeshInstance3D (A taraması)
var band_on := [true, true, true]
var markers: Array = []
var selected := -1
var terrain_mesh: MeshInstance3D
var terrain_samples: Array = []   # [[dünya_x, dünya_z, dünya_h, holo_y]] doğrulama için
var center := Vector3.ZERO
var k := 0.1                  # dünya metresi → hologram birimi
var cam_target := Vector3(0, HOLO_Y, 0)
var cam_dist := 3.2
var cam_goal_dist := 3.2
var cam_goal_target := Vector3(0, HOLO_Y, 0)
var yaw := 0.6
var pitch := -0.5
var auto_rot := true
var dragging := false
var holo_mat: ShaderMaterial
var vox_mat: StandardMaterial3D
var last_report := ""
var _t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.02, 0.04, 0.98)
	add_theme_stylebox_override("panel", sb)
	var root := VBoxContainer.new()
	add_child(root)
	var top := HBoxContainer.new()
	root.add_child(top)
	title_lbl = Label.new()
	title_lbl.text = "HOLOGRAFİK ANALİZ ODASI"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 22)
	title_lbl.add_theme_color_override("font_color", Color(0.4, 0.95, 1.0))
	top.add_child(title_lbl)
	_lit_btn(top, "Kapat", close, Vector2(120, 50))
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(h)
	view = SubViewportContainer.new()
	view.stretch = true
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.gui_input.connect(_input_view)
	h.add_child(view)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(360, 0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(sc)
	side = VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 6)
	sc.add_child(side)
	subtitle = Label.new()
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD
	subtitle.add_theme_font_size_override("font_size", 17)
	subtitle.add_theme_color_override("font_color", Color(0.6, 1.0, 0.9))
	root.add_child(subtitle)
	_build_room()


# ------------------------------------------------------------ oda
func _build_room() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	view.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.02, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.3, 0.4)
	env.ambient_light_energy = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.5
	we.environment = env
	vp.add_child(we)
	var floor_m := World.mat(Color(0.08, 0.09, 0.11), 0.6, 0.3)
	var wall_m := World.mat(Color(0.1, 0.12, 0.15), 0.8, 0.1)
	_box(Vector3(0, -0.05, 0), Vector3(10, 0.1, 10), floor_m)
	_box(Vector3(0, 2.5, -4.5), Vector3(10, 5, 0.2), wall_m)
	_box(Vector3(-4.5, 2.5, 0), Vector3(0.2, 5, 10), wall_m)
	_box(Vector3(4.5, 2.5, 0), Vector3(0.2, 5, 10), wall_m)
	# masa: koyu gövde + parlak kenar halkası + projektör camı
	var table := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 1.15
	tm.bottom_radius = 0.9
	tm.height = TABLE_Y
	table.mesh = tm
	table.material_override = World.mat(Color(0.12, 0.13, 0.16), 0.4, 0.6)
	table.position.y = TABLE_Y * 0.5
	vp.add_child(table)
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 1.1
	rm.outer_radius = 1.17
	ring.mesh = rm
	ring.material_override = _glow(Color(0.2, 0.85, 1.0), 3.0)
	ring.position.y = TABLE_Y + 0.01
	vp.add_child(ring)
	var lens := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.95
	lm.bottom_radius = 0.95
	lm.height = 0.02
	lens.mesh = lm
	lens.material_override = _glow(Color(0.05, 0.3, 0.45), 1.2)
	lens.position.y = TABLE_Y + 0.01
	vp.add_child(lens)
	# ışıklı duvar kontrol panelleri
	for i in 5:
		var x := -3.2 + i * 1.6
		_box(Vector3(x, 2.0, -4.35), Vector3(1.2, 0.7, 0.05), _glow(Color(0.1, 0.5 + 0.1 * i, 0.9), 1.4), )
		for j in 4:
			_box(Vector3(x - 0.4 + j * 0.27, 1.45, -4.33), Vector3(0.15, 0.1, 0.05), _glow([Color(1, 0.3, 0.2), Color(0.3, 1, 0.4), Color(1, 0.8, 0.2), Color(0.3, 0.7, 1)][(i + j) % 4], 2.5))
	var top_l := OmniLight3D.new()
	top_l.light_color = Color(0.3, 0.8, 1.0)
	top_l.light_energy = 2.0
	top_l.omni_range = 5.0
	top_l.position = Vector3(0, TABLE_Y + 0.3, 0)
	vp.add_child(top_l)
	var key := SpotLight3D.new()
	key.position = Vector3(0, 4.6, 0)
	key.rotation.x = -PI / 2
	key.spot_angle = 35
	key.light_energy = 1.2
	vp.add_child(key)
	holo = Node3D.new()
	holo.position = Vector3(0, 0, 0)
	vp.add_child(holo)
	cam = Camera3D.new()
	cam.fov = 50
	vp.add_child(cam)
	_build_materials()
	scan_line = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.02, HOLO_R * 2.0)
	pm.orientation = PlaneMesh.FACE_Z
	var bm := BoxMesh.new()
	bm.size = Vector3(0.008, 0.9, HOLO_R * 2.0)
	scan_line.mesh = bm
	scan_line.material_override = _glow(Color(0.5, 1.0, 1.0), 1.5, 0.16)
	holo.add_child(scan_line)
	_update_cam(true)


func _box(p: Vector3, s: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.material_override = m
	mi.position = p
	vp.add_child(mi)

func _glow(c: Color, e: float, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _build_materials() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.2, 0.85, 1.0, 1.0);
uniform float sweep = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	// kontur çizgileri (yükseklik) + ızgara + hareketli tarama bandı
	float g = 0.0;
	vec2 gp = fract(lp.xz * 12.0);
	g = max(g, step(0.93, gp.x) + step(0.93, gp.y));
	float c = fract(lp.y * 40.0);
	g = max(g, step(0.9, c) * 0.6);
	float band = exp(-pow((lp.x - sweep) * 18.0, 2.0));
	float flick = 0.85 + 0.15 * sin(TIME * 23.0 + lp.z * 40.0);
	ALBEDO = tint.rgb * (0.18 + g * 0.9 + band * 1.6) * flick;
	ALPHA = 1.0;
}
"""
	holo_mat = ShaderMaterial.new()
	holo_mat.shader = sh
	vox_mat = StandardMaterial3D.new()
	vox_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vox_mat.vertex_color_use_as_albedo = true
	vox_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vox_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	vox_mat.no_depth_test = false
	vox_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


# ------------------------------------------------------------ açma / doldurma
func open(m) -> void:
	main = m
	position = Vector2.ZERO
	size = get_viewport_rect().size
	visible = true
	if GameState.saved_scans.is_empty():
		idx_a = -1
		scan_a = null
	elif idx_a < 0 or idx_a >= GameState.saved_scans.size():
		idx_a = GameState.saved_scans.size() - 1
	if idx_a >= 0:
		load_scan(idx_a)
	else:
		_clear_holo()
	_fill_side()

func close() -> void:
	visible = false
	DisplayServer.tts_stop()

func load_scan(i: int) -> void:
	idx_a = i
	scan_a = LabData.deserialize(GameState.saved_scans[i])
	scan_b = null
	idx_b = -1
	selected = -1
	build_hologram()
	_fill_side()
	var msg := "%s yüklendi: %d anomali." % [str(GameState.saved_scans[i]["title"]), anoms.size()]
	_say(msg)

func set_compare(i: int) -> void:
	if scan_a == null or i == idx_a:
		return
	idx_b = i
	scan_b = LabData.deserialize(GameState.saved_scans[i])
	build_hologram()
	var rep := LabData.compare(scan_a, scan_b)
	_fill_side()
	info.text = rep
	_say("Karşılaştırma hazır. " + rep.split("\n")[min(2, rep.split("\n").size() - 1)])

func _clear_holo() -> void:
	for c in holo.get_children():
		if c != scan_line:
			c.queue_free()
	band_nodes.clear()
	markers.clear()
	anoms.clear()
	terrain_samples.clear()
	terrain_mesh = null
	scan_line.visible = false


# ------------------------------------------------------------ hologram
func _scan_center(s: Gradiometer) -> Vector3:
	return s.origin + s.right * (s.size - 1) * 0.5 * Gradiometer.SPACING + s.fwd * (s.size - 1) * 0.5 * Gradiometer.SPACING

func build_hologram() -> void:
	_clear_holo()
	if scan_a == null:
		return
	var w: World = main.world
	center = _scan_center(scan_a)
	var half := (scan_a.size - 1) * 0.5 * Gradiometer.SPACING + 2.5
	if scan_b != null:
		var cb := _scan_center(scan_b)
		half = maxf(half, Vector2(cb.x - center.x, cb.z - center.z).length() + (scan_b.size - 1) * 0.5 * Gradiometer.SPACING + 2.5)
	k = HOLO_R / half
	center.y = w.base_height_at(center.x, center.z)
	# arazi: tarama alanı çevresindeki gerçek (kazılmış hâli dahil) yükseklikler
	var G := 28
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for iz in G + 1:
		for ix in G + 1:
			var lx := -half + 2.0 * half * ix / G
			var lz := -half + 2.0 * half * iz / G
			var wx := center.x + lx
			var wz := center.z + lz
			var hh := w.height_at(wx, wz)
			var hy := HOLO_Y + (hh - center.y) * k
			pts.append(Vector3(lx * k, hy, lz * k))
			if ix % 7 == 0 and iz % 7 == 0:
				terrain_samples.append([wx, wz, hh, hy])
	for iz in G:
		for ix in G:
			var a := iz * (G + 1) + ix
			for q in [a, a + 1, a + G + 1, a + 1, a + G + 2, a + G + 1]:
				st.add_vertex(pts[q])
	terrain_mesh = MeshInstance3D.new()
	terrain_mesh.mesh = st.commit()
	terrain_mesh.material_override = holo_mat
	holo.add_child(terrain_mesh)
	# saydam yeraltı: tarama hacmi, 3 derinlik bandı
	_add_volume(scan_a, Color(1, 1, 1), true)
	if scan_b != null:
		_add_volume(scan_b, Color(1.0, 0.6, 1.0), false)
	# anomaliler
	anoms = LabData.anomalies(scan_a.volume, scan_a.size, Gradiometer.LAYERS, THR)
	for i in anoms.size():
		var a: Dictionary = anoms[i]
		var mk := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.035
		sm.height = 0.07
		mk.mesh = sm
		var col := Color(1.0, 0.85, 0.2) if a["kind"] == "metal" else (Color(0.3, 0.6, 1.0) if a["kind"] == "void" else Color(0.6, 1.0, 0.4))
		mk.material_override = _glow(col, 3.0)
		mk.position = anomaly_holo_pos(a)
		holo.add_child(mk)
		markers.append(mk)
	scan_line.visible = true
	scan_line.position = Vector3(0, HOLO_Y - 0.3, 0)
	_apply_bands()

func _holo_of(s: Gradiometer, x: float, y: float, z: float) -> Vector3:
	var p: Vector3 = s.origin + s.right * x * Gradiometer.SPACING + s.fwd * y * Gradiometer.SPACING
	var g: float = main.world.base_height_at(p.x, p.z) - (z + 0.5) * Gradiometer.LAYER_H
	return Vector3((p.x - center.x) * k, HOLO_Y + (g - center.y) * k, (p.z - center.z) * k)

func anomaly_holo_pos(a: Dictionary) -> Vector3:
	var c := Vector3.ZERO
	for cell in a["cells"]:
		c += Vector3(cell)
	c /= float(a["cells"].size())
	return _holo_of(scan_a, c.x, c.y, c.z)

func _add_volume(s: Gradiometer, tint: Color, primary: bool) -> void:
	for b in BANDS.size():
		var cells := []
		for x in s.size:
			for y in s.size:
				for z in range(BANDS[b][0], BANDS[b][1]):
					var v: float = s.volume[x][y][z]
					if absf(v) >= THR * 0.5:
						cells.append([x, y, z, v])
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var bx := BoxMesh.new()
		bx.size = Vector3(Gradiometer.SPACING, Gradiometer.LAYER_H, Gradiometer.SPACING) * k * 0.85
		mm.mesh = bx
		mm.instance_count = cells.size()
		for i in cells.size():
			var c: Array = cells[i]
			var p := _holo_of(s, c[0], c[1], c[2])
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(s.right.z, s.right.x) * -1.0), p))
			var col := LabData.palette("rainbow", c[3]) * tint * 0.55
			col.a = clampf(absf(c[3]) * 0.6, 0.12, 0.55)
			mm.set_instance_color(i, col)
		mmi.multimesh = mm
		mmi.material_override = vox_mat
		holo.add_child(mmi)
		if primary:
			band_nodes.append(mmi)

func voxel_count() -> int:
	var n := 0
	for b in band_nodes:
		n += b.multimesh.instance_count
	return n

func toggle_band(b: int) -> void:
	band_on[b] = not band_on[b]
	_apply_bands()
	_fill_side()

func _apply_bands() -> void:
	for b in band_nodes.size():
		band_nodes[b].visible = band_on[b]
	for i in markers.size():
		var a: Dictionary = anoms[i]
		var z := int((a["depth_top"] + a["depth_bottom"]) * 0.5 / Gradiometer.LAYER_H)
		markers[i].visible = band_on[clampi(z / 4, 0, 2)]


## Anomali seç: kamera ona yaklaşır, sesli ve yazılı sonuç verilir
func select_anomaly(i: int) -> void:
	if i < 0 or i >= anoms.size():
		return
	selected = i
	auto_rot = false
	var a: Dictionary = anoms[i]
	var hp := anomaly_holo_pos(a)
	cam_goal_target = hp.rotated(Vector3.UP, holo.rotation.y)
	cam_goal_dist = 1.5
	var txt := "%s. Derinlik %.1f ile %.1f metre arası, genişlik %.1f metre, hacim %.2f metreküp, şiddet yüzde %d." % [
		a["label"], a["depth_top"], a["depth_bottom"], a["width"], a["volume"], int(a["peak"] * 100)]
	info.text = "Anomali %d: %s" % [i + 1, txt]
	for j in markers.size():
		markers[j].scale = Vector3.ONE * (2.0 if j == i else 1.0)
	_say(txt)

func reset_view() -> void:
	selected = -1
	auto_rot = true
	cam_goal_target = Vector3(0, HOLO_Y, 0)
	cam_goal_dist = 3.2
	for mk in markers:
		mk.scale = Vector3.ONE

## Oyun içi yapay zekâ analiz raporu (yalnızca bu taramanın verisinden)
func report() -> String:
	if scan_a == null:
		return ""
	var metal := 0
	var void_n := 0
	var mineral := 0
	var deepest := 0.0
	for a in anoms:
		match a["kind"]:
			"metal": metal += 1
			"void": void_n += 1
			"mineral": mineral += 1
		deepest = maxf(deepest, a["depth_bottom"])
	var s := "Analiz raporu (oyun içi, kurgusal): %d×%d tarama, %d anomali. Metal %d, boşluk/yapı %d, mineral %d." % [
		scan_a.size, scan_a.size, anoms.size(), metal, void_n, mineral]
	if not anoms.is_empty():
		var top: Dictionary = anoms[0]
		s += " En büyük kütle: %s, %.1f metre derinlikte." % [top["label"], top["depth_top"]]
	if metal > 0:
		s += " Öneri: en güçlü metal hedefi kazın."
	elif void_n > 0:
		s += " Öneri: boşluk yapısı bir oda veya tünel olabilir, dikkatli kazın."
	else:
		s += " Öneri: belirgin hedef yok, başka bir alanı tarayın."
	last_report = s
	return s

func _say(t: String) -> void:
	subtitle.text = "Ses ▸ " + t
	if main and main.audio:
		main.audio.narrate(t)


# ------------------------------------------------------------ yan panel
func _lit_btn(parent: Control, text: String, cb: Callable, ms := Vector2(0, 46), on := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = ms
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.25, 0.32) if on else Color(0.04, 0.1, 0.14)
	sb.border_color = Color(0.3, 0.95, 1.0) if on else Color(0.15, 0.5, 0.6)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0.2, 0.9, 1.0, 0.35 if on else 0.12)
	sb.shadow_size = 6
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", Color(0.7, 1.0, 1.0))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _head(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color(0.4, 0.95, 1.0))
	side.add_child(l)

func _fill_side() -> void:
	for c in side.get_children():
		c.queue_free()
	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD
	info.add_theme_font_size_override("font_size", 15)
	if GameState.saved_scans.is_empty():
		info.text = "Henüz kayıtlı tarama yok. Hologram yalnızca senin kaydettiğin gradyometre taramalarından kurulur.\nBir alanı gradyometreyle tara, Lab'da 'Taramayı Kaydet' de, sonra buraya dön."
		side.add_child(info)
		_lit_btn(side, "Laboratuvarı Aç", func():
			close()
			main.ui.open_lab(), Vector2(0, 50), true)
		return
	_head("Taramalar")
	for i in GameState.saved_scans.size():
		var ii := i
		var d: Dictionary = GameState.saved_scans[i]
		var row := HBoxContainer.new()
		side.add_child(row)
		_lit_btn(row, "%s (%d×%d)" % [d["title"], int(d["size"]), int(d["size"])], func(): load_scan(ii), Vector2(200, 44), ii == idx_a)
		if ii != idx_a:
			_lit_btn(row, "Karşılaştır", func(): set_compare(ii), Vector2(120, 44), ii == idx_b)
	_head("Derinlik katmanları")
	var bh := HBoxContainer.new()
	side.add_child(bh)
	for b in BANDS.size():
		var bb := b
		_lit_btn(bh, BANDS[b][2], func(): toggle_band(bb), Vector2(100, 44), band_on[b])
	_head("Anomaliler (%d)" % anoms.size())
	for i in mini(anoms.size(), 12):
		var ii := i
		var a: Dictionary = anoms[i]
		_lit_btn(side, "%d. %s · %.1f m" % [i + 1, a["label"], a["depth_top"]], func(): select_anomaly(ii), Vector2(0, 42), ii == selected)
	if anoms.is_empty():
		var l := Label.new()
		l.text = "Bu taramada eşik üstü anomali yok."
		side.add_child(l)
	_head("Kontrol")
	_lit_btn(side, "Sesli Analiz Raporu", func():
		info.text = report()
		_say(last_report), Vector2(0, 46), true)
	_lit_btn(side, "Görünümü Sıfırla / Döndür", reset_view)
	side.add_child(info)
	if info.text == "":
		info.text = "Hologram: %s · %d voksel · ölçek 1:%d" % [str(GameState.saved_scans[idx_a]["title"]), voxel_count(), int(1.0 / k)]


# ------------------------------------------------------------ giriş / döngü
func _input_view(e: InputEvent) -> void:
	if e is InputEventMouseButton or e is InputEventScreenTouch:
		dragging = e.pressed
		if e.pressed:
			auto_rot = false
		if e is InputEventMouseButton and e.pressed:
			if e.button_index == MOUSE_BUTTON_WHEEL_UP:
				cam_goal_dist = maxf(cam_goal_dist * 0.9, 0.6)
			elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				cam_goal_dist = minf(cam_goal_dist * 1.1, 5.0)
	elif (e is InputEventMouseMotion or e is InputEventScreenDrag) and dragging:
		holo.rotation.y += e.relative.x * 0.01
		pitch = clampf(pitch - e.relative.y * 0.005, -1.3, -0.1)

func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if auto_rot:
		holo.rotation.y += delta * 0.25
	var sweep := sin(_t * 0.8) * HOLO_R
	holo_mat.set_shader_parameter("sweep", sweep)
	scan_line.position.x = sweep
	_update_cam(false, delta)

func _update_cam(snap: bool, delta := 0.016) -> void:
	var f := 1.0 if snap else clampf(delta * 3.0, 0.0, 1.0)
	cam_target = cam_target.lerp(cam_goal_target, f)
	cam_dist = lerpf(cam_dist, cam_goal_dist, f)
	var dir := Vector3(0, 0, 1).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	cam.position = cam_target + dir * cam_dist
	cam.look_at(cam_target)
