class_name LivingWorld
extends Node
## Yaşayan dünya (Faz 5): mevsimler, kar / tipi / kum fırtınası, yağmur birikintileri,
## depremler (heyelan + arazi değişimi), deprem sonrası açılan yeni bölgeler (yarıklar),
## değişen mağara bağlantıları. Tüm değişiklikler GameState.living ve arazi yükseklik
## kaydı (heights) ile kalıcıdır. Tamamen kurgusal oyun dünyası.

const DAYS_PER_SEASON := 3
const SEASONS := ["İlkbahar", "Yaz", "Sonbahar", "Kış"]
## Mevsime göre hava ağırlıkları
const WEATHER_W := [
	{"acik": 4, "ruzgar": 2, "sis": 2, "yagmur": 4, "firtina": 1},
	{"acik": 6, "ruzgar": 2, "sis": 1, "yagmur": 1, "firtina": 1, "kum": 2},
	{"acik": 3, "ruzgar": 3, "sis": 3, "yagmur": 3, "firtina": 2},
	{"acik": 3, "sis": 2, "kar": 4, "tipi": 2, "ruzgar": 1},
]
const FISSURE_BASE := 6000
const CAVE_VAULT_ID := 6100

var main
var world: World
var atmo: Atmosphere
var snow: CPUParticles3D
var sand: CPUParticles3D
var puddles: MultiMeshInstance3D
var puddle_spots: Array = []      # [Vector3]
var wetness := 0.0
var shake := 0.0
var quake_timer := 0.0
var cave_ext: Node3D
var fissure_nodes: Array = []
var _prev_t := 0.0
var _applied_season := -1


func setup(m) -> void:
	main = m
	world = m.world
	atmo = m.atmo
	var L := GameState.living
	if not L.has("day"):
		L["day"] = 0
	for k in ["events", "fissures"]:
		if not L.has(k):
			L[k] = []
	if not L.has("cave_open"):
		L["cave_open"] = false
	_prev_t = GameState.time_of_day
	quake_timer = randf_range(900.0, 1500.0)
	atmo.weather_picker = pick_weather
	Economy.e()
	_build_particles()
	_build_puddles()
	# Kayıttan dünya değişikliklerini geri kur
	for f in L["fissures"]:
		_spawn_fissure(f)
	if L["cave_open"]:
		_open_cave(false)
	apply_season(true)


# ------------------------------------------------------------ mevsim
func day() -> int:
	return int(GameState.living.get("day", 0))

func season() -> int:
	return (day() / DAYS_PER_SEASON) % 4

func season_name() -> String:
	return SEASONS[season()]

func set_day(d: int) -> void:
	GameState.living["day"] = d
	apply_season(false)

func pick_weather() -> String:
	var w: Dictionary = WEATHER_W[season()]
	var tot := 0
	for k in w:
		tot += int(w[k])
	var r := randi() % tot
	for k in w:
		r -= int(w[k])
		if r < 0:
			return k
	return "acik"

## Mevsim görünümü: arazi rengi (kar örtüsü / sonbahar / yaz kuruluğu) ve ağaç tonu
func apply_season(force: bool) -> void:
	var s := season()
	if s == _applied_season and not force:
		return
	_applied_season = s
	world.season_snow = 1.0 if s == 3 else 0.0
	world.season_autumn = 1.0 if s == 2 else 0.0
	world.season_dry = 1.0 if s == 1 else 0.0
	var col := Color(0, 0, 0, 0)
	match s:
		2: col = Color(0.78, 0.42, 0.12, 0.55)
		3: col = Color(0.85, 0.88, 0.9, 0.45)
		1: col = Color(0.45, 0.5, 0.18, 0.2)
	world.foliage_mat.set_shader_parameter("season_col", col)
	world.rebuild_all_chunks()
	# Mevsime uymayan hava değişir
	var w: Dictionary = WEATHER_W[s]
	if not w.has(GameState.weather):
		atmo.set_weather(pick_weather())


# ------------------------------------------------------------ parçacıklar
func _flake_mesh(size: Vector2, c: Color) -> QuadMesh:
	var qm := QuadMesh.new()
	qm.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = m
	return qm

func _build_particles() -> void:
	snow = CPUParticles3D.new()
	snow.mesh = _flake_mesh(Vector2(0.07, 0.07), Color(1, 1, 1, 0.85))
	snow.amount = 700
	snow.lifetime = 4.0
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(14, 0.5, 14)
	snow.direction = Vector3(0.2, -1, 0)
	snow.spread = 25
	snow.initial_velocity_min = 1.2
	snow.initial_velocity_max = 2.2
	snow.gravity = Vector3(0, -0.6, 0)
	snow.local_coords = false
	snow.emitting = false
	main.player.add_child(snow)
	snow.position = Vector3(0, 8, -3)
	sand = CPUParticles3D.new()
	sand.mesh = _flake_mesh(Vector2(0.05, 0.03), Color(0.85, 0.68, 0.42, 0.6))
	sand.amount = 900
	sand.lifetime = 1.6
	sand.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sand.emission_box_extents = Vector3(3, 2.5, 14)
	sand.direction = Vector3(1, 0.05, 0.2)
	sand.spread = 8
	sand.initial_velocity_min = 9
	sand.initial_velocity_max = 14
	sand.gravity = Vector3(0, -0.3, 0)
	sand.local_coords = false
	sand.emitting = false
	main.player.add_child(sand)
	sand.position = Vector3(-12, 1.5, -3)


# ------------------------------------------------------------ birikintiler
func _build_puddles() -> void:
	puddles = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.02
	cm.radial_segments = 14
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.28, 0.34, 0.38, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.6
	m.roughness = 0.05
	cm.material = m
	mm.mesh = cm
	puddles.multimesh = mm
	puddles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(puddles)
	find_puddle_spots()

## Yağmur suyu çukurlara ve yerel çöküntülere birikir (kazı çukurları dahil)
func find_puddle_spots() -> void:
	puddle_spots.clear()
	var cands := []
	var x := -44.0
	while x <= 44.0:
		var z := -44.0
		while z <= 44.0:
			if World.river_dist(x, z) > 4.0 and not world.in_lake(x, z) and Vector2(x, z).distance_to(World.DESERT) > World.DESERT_R:
				var h := world.height_at(x, z)
				var avg := 0.0
				for o in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
					avg += world.height_at(x + o.x, z + o.y)
				avg *= 0.25
				var dip := avg - h
				if dip > 0.04:
					cands.append([dip, Vector3(x, h, z)])
			z += 2.0
		x += 2.0
	cands.sort_custom(func(a, b): return a[0] > b[0])
	for i in mini(cands.size(), 48):
		puddle_spots.append(cands[i][1])
	puddles.multimesh.instance_count = puddle_spots.size()
	_update_puddles()

func _update_puddles() -> void:
	var mm := puddles.multimesh
	var n := 0
	for i in puddle_spots.size():
		var p: Vector3 = puddle_spots[i]
		var r := clampf(wetness, 0.0, 1.0) * (0.6 + fmod(absf(p.x * 1.7 + p.z), 1.0) * 1.1)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(maxf(r, 0.001), 1, maxf(r, 0.001))), p + Vector3(0, 0.03, 0)))
		if r > 0.05:
			n += 1
	puddles.visible = wetness > 0.02 and not atmo.in_cave

func puddle_count() -> int:
	return puddle_spots.size() if wetness > 0.05 else 0


# ------------------------------------------------------------ deprem
## Deprem: kamera sarsıntısı, eğimli yamaçta heyelan, yeni yarık bölgesi, mağara bağlantısı değişimi.
func quake(center: Vector2, mag: float) -> Dictionary:
	shake = 1.2 + mag * 0.5
	var slide := _landslide(center, mag)
	var L := GameState.living
	var f := {}
	if L["fissures"].size() < 8:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(int(center.x * 10), int(center.y * 10))) + L["fissures"].size()
		var fp := center + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
		fp = fp.clamp(Vector2(-44, -44), Vector2(44, 44))
		if World.river_dist(fp.x, fp.y) < 5.0 or world.in_lake(fp.x, fp.y):
			fp = center.clamp(Vector2(-40, -40), Vector2(40, 40))
		f = {"id": FISSURE_BASE + L["fissures"].size(), "x": fp.x, "z": fp.y, "rot": rng.randf_range(0, PI), "len": 4.0 + mag * 1.5}
		L["fissures"].append(f)
		_spawn_fissure(f)
	var opened := false
	if not L["cave_open"] and (center.distance_to(World.CAVE) < 30.0 or L["events"].size() >= 1):
		_open_cave(true)
		opened = true
	L["events"].append({"day": day(), "type": "deprem", "mag": snappedf(mag, 0.1), "x": snappedf(center.x, 0.1), "z": snappedf(center.y, 0.1), "slide": snappedf(slide, 0.01)})
	if L["events"].size() > 30:
		L["events"].pop_front()
	find_puddle_spots()
	if main.has_method("_play"):
		main._play("creak")
	var txt := "DEPREM %.1f! Heyelan: %.0f m³" % [mag, slide]
	if not f.is_empty():
		txt += " · Yeni yarık (haritada)"
	if opened:
		txt += " · Mağarada yeni geçit!"
	main.ui.toast(txt, 6.0)
	if not f.is_empty():
		main.ui.minimap.holes.append(Vector2(f["x"], f["z"]))
	GameState.save_game()
	return {"slide": slide, "fissure": f, "cave_opened": opened}

## Yamaçtan toprak kopar ve aşağı akar (hacim korunur). Dönüş: taşınan hacim (m³)
func _landslide(center: Vector2, mag: float) -> float:
	var best := Vector2.ZERO
	var best_s := -1.0
	var gx := -10.0
	while gx <= 10.0:
		var gz := -10.0
		while gz <= 10.0:
			var p := (center + Vector2(gx, gz)).clamp(Vector2(-42, -42), Vector2(42, 42))
			if World.river_dist(p.x, p.y) > 5.0:
				var sx := world.height_at(p.x + 1, p.y) - world.height_at(p.x - 1, p.y)
				var sz := world.height_at(p.x, p.y + 1) - world.height_at(p.x, p.y - 1)
				var s := Vector2(sx, sz).length()
				if s > best_s:
					best_s = s
					best = p
			gz += 2.0
		gx += 2.0
	var grad := Vector2(world.height_at(best.x + 1, best.y) - world.height_at(best.x - 1, best.y),
		world.height_at(best.x, best.y + 1) - world.height_at(best.x, best.y - 1))
	var down := -grad.normalized() if grad.length() > 0.001 else Vector2(1, 0)
	var amt := 0.25 + mag * 0.12
	var dirty := {}
	var moved := 0.0
	var H := World.HALF
	var r := 3.0
	for iz in range(int(best.y + H - r), int(best.y + H + r) + 1):
		for ix in range(int(best.x + H - r), int(best.x + H + r) + 1):
			if ix < 1 or iz < 1 or ix > World.N - 1 or iz > World.N - 1:
				continue
			var d := Vector2(ix - H, iz - H).distance_to(best) / r
			if d >= 1.0:
				continue
			var cut := amt * (1.0 - d * d)
			world.heights[world._idx(ix, iz)] -= cut
			moved += cut
			_mark(dirty, ix, iz)
	# biriktirme alanı: yamaç eteği
	var dep := best + down * 5.5
	var cells := []
	var r2 := 3.8
	var wsum := 0.0
	for iz in range(int(dep.y + H - r2), int(dep.y + H + r2) + 1):
		for ix in range(int(dep.x + H - r2), int(dep.x + H + r2) + 1):
			if ix < 1 or iz < 1 or ix > World.N - 1 or iz > World.N - 1:
				continue
			var d := Vector2(ix - H, iz - H).distance_to(dep) / r2
			if d >= 1.0 or World.river_dist(ix - H, iz - H) < 3.5:
				continue
			cells.append([ix, iz, 1.0 - d * d])
			wsum += 1.0 - d * d
	if wsum > 0.0:
		for c in cells:
			world.heights[world._idx(c[0], c[1])] += moved * c[2] / wsum
			_mark(dirty, c[0], c[1])
	world.apply_height_edit(dirty)
	return moved

func _mark(dirty: Dictionary, ix: int, iz: int) -> void:
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			dirty[Vector2i(clampi((ix + dx) / World.CH, 0, World.NC - 1), clampi((iz + dz) / World.CH, 0, World.NC - 1))] = true

## Yarık: görünür çatlak + içinde sığ bir antik eser hedefi (kalıcı)
func _spawn_fissure(f: Dictionary) -> void:
	var id := int(f["id"])
	var exists := false
	for t in world.targets:
		if int(t["id"]) == id:
			exists = true
	if not exists:
		world.targets.append({"id": id, "type": "eser", "name": "Yarıktaki Antik Eser", "x": float(f["x"]), "z": float(f["z"]),
			"depth": 0.3, "found": GameState.found_ids.has(id) or GameState.rival_taken.has(id)})
	var root := Node3D.new()
	root.name = "Fissure%d" % id
	world.add_child(root)
	var dark := World.mat(Color(0.05, 0.04, 0.03), 1.0, 0.0)
	var rim := World.mat(Color(0.35, 0.27, 0.18), 1.0, 0.0)
	var dir := Vector2(cos(f["rot"]), sin(f["rot"]))
	var n := int(float(f["len"]) / 0.6)
	for i in n:
		var t := (float(i) / maxf(n - 1, 1) - 0.5) * float(f["len"])
		var zig := sin(i * 1.9) * 0.25
		var p := Vector2(f["x"], f["z"]) + dir * t + Vector2(-dir.y, dir.x) * zig
		var y := world.height_at(p.x, p.y)
		var w := 0.35 * (1.0 - absf(t) / (float(f["len"]) * 0.55))
		world.add_box(root, Vector3(p.x, y + 0.005, p.y), Vector3(0.7, 0.03, maxf(w, 0.08)), dark, false, -f["rot"])
		world.add_box(root, Vector3(p.x, y - 0.02, p.y), Vector3(0.75, 0.06, maxf(w, 0.08) + 0.25), rim, false, -f["rot"])
	fissure_nodes.append(root)


# ------------------------------------------------------------ mağara bağlantısı
## Deprem mağaranın dip duvarını yıkar; arkasında kristal galerisi ve bir sandık açılır.
func _open_cave(announce: bool) -> void:
	GameState.living["cave_open"] = true
	if world.cave_end_wall and is_instance_valid(world.cave_end_wall):
		world.cave_end_wall.queue_free()
		world.cave_end_wall = null
	if cave_ext:
		return
	var cave_root: Node3D = world.get_node("Cave")
	cave_ext = Node3D.new()
	cave_ext.name = "CaveExtension"
	cave_root.add_child(cave_ext)
	var rock := World.mat(Color(0.30, 0.28, 0.27), 0.95, 0.0)
	for i in 7:
		var x := -10.0 - i
		world.add_box(cave_ext, Vector3(x, 1.5, -2.4), Vector3(1.1, 3.0, 1.2), rock)
		world.add_box(cave_ext, Vector3(x, 1.5, 2.4), Vector3(1.1, 3.0, 1.2), rock)
		world.add_box(cave_ext, Vector3(x, 3.4, 0), Vector3(1.15, 0.9, 6.0), rock)
	world.add_box(cave_ext, Vector3(-17.5, 1.6, 0), Vector3(1.2, 3.6, 6.0), rock)
	# devrilmiş duvar molozu
	for j in 5:
		world.add_box(cave_ext, Vector3(-9.6 + j * 0.15, 0.2, -1.6 + j * 0.8), Vector3(0.6, 0.4, 0.5), rock, false, j * 0.7)
	var cr := World.mat(Color(0.95, 0.5, 1.0), 0.1, 0.0)
	cr.emission_enabled = true
	cr.emission = Color(0.8, 0.3, 1.0)
	cr.emission_energy_multiplier = 2.2
	for p in [Vector3(-12, 0.3, -1.6), Vector3(-14, 0.4, 1.5), Vector3(-16.5, 0.3, -1.2), Vector3(-16.8, 0.35, 1.3)]:
		var m := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.3, 0.9, 0.3)
		m.mesh = pm
		m.material_override = cr
		m.position = p
		cave_ext.add_child(m)
		var l := OmniLight3D.new()
		l.light_color = Color(0.85, 0.5, 1.0)
		l.light_energy = 1.0
		l.omni_range = 4.0
		l.position = p + Vector3(0, 0.6, 0)
		cave_ext.add_child(l)
	var vp := World.CAVE + Vector2(-15.0, 0.0)
	var exists := false
	for t in world.targets:
		if int(t["id"]) == CAVE_VAULT_ID:
			exists = true
	if not exists:
		world.targets.append({"id": CAVE_VAULT_ID, "type": "magara", "name": "Kristal Galeri Sandığı", "x": vp.x, "z": vp.y,
			"depth": 0.6, "found": GameState.found_ids.has(CAVE_VAULT_ID)})
	if announce:
		GameState.living["events"].append({"day": day(), "type": "magara", "text": "Mağara geçidi açıldı"})


# ------------------------------------------------------------ döngü
func _process(delta: float) -> void:
	var t := GameState.time_of_day
	if t < _prev_t - 12.0:     # gece yarısı geçildi → yeni gün
		GameState.living["day"] = day() + 1
		apply_season(false)
		for msg in Economy.new_day(day()) + AISocial.new_day(main.npcs):
			main.ui.toast(msg, 4.0)
		if day() % DAYS_PER_SEASON == 0:
			main.ui.toast("Mevsim değişti: %s" % season_name(), 4.0)
	_prev_t = t
	var wd: Dictionary = Atmosphere.WEATHERS[GameState.weather]
	var outside: bool = not atmo.in_cave and not main.in_cave and not main.in_sea
	snow.emitting = wd.get("snow", 0.0) > 0.0 and outside
	snow.speed_scale = 2.5 if GameState.weather == "tipi" else 1.0
	snow.direction = Vector3(atmo.cur_wind * 0.6, -1, 0)
	sand.emitting = wd.get("sand", 0.0) > 0.0 and outside
	if GameState.weather == "kum":
		atmo.fog_tint = Color(0.78, 0.6, 0.38, 0.85)
	elif GameState.weather == "tipi":
		atmo.fog_tint = Color(0.88, 0.9, 0.95, 0.8)
	else:
		atmo.fog_tint.a = maxf(atmo.fog_tint.a - delta * 0.3, 0.0)
	# ıslaklık: yağmurda birikir, açıkta buharlaşır (yazın daha hızlı)
	var target_wet := atmo.cur_rain
	var rate := 0.02 if target_wet > wetness else (0.012 if season() == 1 else 0.006)
	wetness = move_toward(wetness, target_wet, delta * rate)
	_update_puddles()
	# kamera sarsıntısı
	if shake > 0.0:
		shake = maxf(shake - delta, 0.0)
		var a := minf(shake, 1.0) * 0.12
		main.player.cam.h_offset = randf_range(-a, a)
		main.player.cam.v_offset = randf_range(-a, a)
		if shake == 0.0:
			main.player.cam.h_offset = 0.0
			main.player.cam.v_offset = 0.0
	# rastgele deprem (yalnız yüzeyde)
	if outside and main._tester == null:
		quake_timer -= delta
		if quake_timer <= 0.0:
			quake_timer = randf_range(900.0, 1500.0)
			var pp := Vector2(main.player.global_position.x, main.player.global_position.z)
			quake(pp + Vector2(randf_range(-15, 15), randf_range(-15, 15)), randf_range(2.5, 5.0))


func status_text() -> String:
	return "%s · Gün %d · %s · Islaklık %%%d" % [season_name(), day() + 1, atmo.weather_name(), int(wetness * 100)]
