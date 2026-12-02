class_name World
extends Node3D
## Orman haritası: prosedürel arazi, ağaçlar, kayalar, terk edilmiş yapı,
## gömülü hedefler, dinamik kazı ve sinyal hesaplama.

const N := 128                 # hücre sayısı (kenar)
const VN := N + 1              # köşe sayısı
const HALF := N / 2            # dünya -64..+64
const CH := 16                 # parça (chunk) boyutu
const NC := N / CH
const WORLD_SEED := 20261202

const RUIN_CENTER := Vector2(16.0, 12.0)
const SPAWN := Vector2(-6.0, -4.0)

const TYPES := {
	"civi":   {"name": "Paslı Çivi",          "vdi": 12, "mass": 0.55, "value": 2,   "dmin": 0.1, "dmax": 0.5, "ferrous": true},
	"teneke": {"name": "Eski Teneke Kutu",    "vdi": 31, "mass": 0.95, "value": 5,   "dmin": 0.1, "dmax": 0.6, "ferrous": false},
	"sikke":  {"name": "Bronz Sikke",         "vdi": 57, "mass": 0.62, "value": 60,  "dmin": 0.2, "dmax": 0.9, "ferrous": false},
	"gumus":  {"name": "Gümüş Sikke",         "vdi": 79, "mass": 0.62, "value": 140, "dmin": 0.3, "dmax": 1.0, "ferrous": false},
	"yuzuk":  {"name": "Altın Yüzük",         "vdi": 66, "mass": 0.55, "value": 220, "dmin": 0.2, "dmax": 1.0, "ferrous": false},
	"kulce":  {"name": "Altın Külçe",         "vdi": 71, "mass": 1.25, "value": 700, "dmin": 0.6, "dmax": 1.15, "ferrous": false},
	"sandik": {"name": "Gömülü Hazine Sandığı", "vdi": 52, "mass": 2.1, "value": 0, "dmin": 1.4, "dmax": 1.85, "ferrous": false},
	"oda":    {"name": "Yeraltı Odası Kapağı", "vdi": 40, "mass": 2.3, "value": 0, "dmin": 2.5, "dmax": 2.5, "ferrous": true},
}

var heights := PackedFloat32Array()
var base_heights := PackedFloat32Array()
var targets: Array = []
var chunk_meshes: Array = []
var terrain_mat: StandardMaterial3D
var height_shape: HeightMapShape3D
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var mineral := FastNoiseLite.new()
var entrance_node: Node3D
var chamber_target = null


func generate() -> void:
	noise.seed = WORLD_SEED
	noise.frequency = 0.011
	noise.fractal_octaves = 4
	detail.seed = WORLD_SEED + 1
	detail.frequency = 0.09
	mineral.seed = WORLD_SEED + 2
	mineral.frequency = 0.25
	base_heights.resize(VN * VN)
	for iz in VN:
		for ix in VN:
			base_heights[iz * VN + ix] = _gen_height(float(ix - HALF), float(iz - HALF))
	var saved := GameState.decode_heights(VN * VN)
	heights = saved if saved.size() == VN * VN else base_heights.duplicate()
	_make_materials()
	_build_terrain()
	_build_collision()
	_place_targets()
	_build_trees()
	_build_rocks()
	_build_ruins()
	if GameState.chamber_open and chamber_target != null:
		build_entrance()


func _gen_height(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 7.0 + detail.get_noise_2d(x, z) * 0.35
	var rd := Vector2(x, z).distance_to(RUIN_CENTER)
	if rd < 12.0:
		var rh := noise.get_noise_2d(RUIN_CENTER.x, RUIN_CENTER.y) * 7.0
		h = lerpf(rh, h, smoothstep(7.0, 12.0, rd))
	var e := maxf(absf(x), absf(z))
	if e > 50.0:
		h += pow(e - 50.0, 2.0) * 0.12
	return h


# --- Yükseklik sorguları ---
func _idx(ix: int, iz: int) -> int:
	return clampi(iz, 0, N) * VN + clampi(ix, 0, N)

func _sample(arr: PackedFloat32Array, x: float, z: float) -> float:
	var gx := clampf(x + HALF, 0.0, N - 0.001)
	var gz := clampf(z + HALF, 0.0, N - 0.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var a := lerpf(arr[_idx(ix, iz)], arr[_idx(ix + 1, iz)], fx)
	var b := lerpf(arr[_idx(ix, iz + 1)], arr[_idx(ix + 1, iz + 1)], fx)
	return lerpf(a, b, fz)

func height_at(x: float, z: float) -> float:
	return _sample(heights, x, z)

func base_height_at(x: float, z: float) -> float:
	return _sample(base_heights, x, z)

func hole_depth_at(x: float, z: float) -> float:
	return maxf(0.0, base_height_at(x, z) - height_at(x, z))


# --- Malzemeler ---
func _make_materials() -> void:
	terrain_mat = StandardMaterial3D.new()
	terrain_mat.vertex_color_use_as_albedo = true
	terrain_mat.roughness = 0.95
	var nt := NoiseTexture2D.new()
	var nn := FastNoiseLite.new()
	nn.frequency = 0.08
	nn.fractal_octaves = 5
	nt.noise = nn
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	var g := Gradient.new()
	g.set_color(0, Color(0.62, 0.62, 0.62))
	g.set_color(1, Color(1.08, 1.08, 1.08))
	nt.color_ramp = g
	terrain_mat.albedo_texture = nt
	terrain_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


static func mat(c: Color, rough := 0.9, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


# --- Arazi ağı ---
func _build_terrain() -> void:
	chunk_meshes.resize(NC * NC)
	for cz in NC:
		for cx in NC:
			var mi := MeshInstance3D.new()
			mi.material_override = terrain_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mi)
			chunk_meshes[cz * NC + cx] = mi
			_rebuild_chunk(cx, cz)


func _vertex_color(ix: int, iz: int, n: Vector3) -> Color:
	var x := float(ix - HALF)
	var z := float(iz - HALF)
	var v := detail.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5
	var grass := Color(0.22, 0.36, 0.12).lerp(Color(0.36, 0.42, 0.16), v)
	var rd := Vector2(x, z).distance_to(RUIN_CENTER)
	if rd < 9.0:
		grass = grass.lerp(Color(0.42, 0.38, 0.26), (1.0 - rd / 9.0) * 0.7)
	var slope := 1.0 - n.y
	if slope > 0.25:
		grass = grass.lerp(Color(0.38, 0.36, 0.33), clampf((slope - 0.25) * 4.0, 0.0, 1.0))
	var dug := base_heights[_idx(ix, iz)] - heights[_idx(ix, iz)]
	if dug > 0.02:
		var dirt := Color(0.33, 0.22, 0.13).lerp(Color(0.24, 0.16, 0.10), clampf(dug / 2.5, 0.0, 1.0))
		grass = grass.lerp(dirt, clampf(dug * 6.0, 0.0, 1.0))
	return grass


func _normal(ix: int, iz: int) -> Vector3:
	var l := heights[_idx(ix - 1, iz)]
	var r := heights[_idx(ix + 1, iz)]
	var d := heights[_idx(ix, iz - 1)]
	var u := heights[_idx(ix, iz + 1)]
	return Vector3(l - r, 2.0, d - u).normalized()


func _rebuild_chunk(cx: int, cz: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := cx * CH
	var z0 := cz * CH
	for iz in range(z0, z0 + CH + 1):
		for ix in range(x0, x0 + CH + 1):
			var n := _normal(ix, iz)
			st.set_normal(n)
			st.set_color(_vertex_color(ix, iz, n))
			st.set_uv(Vector2(ix, iz) * 0.25)
			st.add_vertex(Vector3(ix - HALF, heights[_idx(ix, iz)], iz - HALF))
	var w := CH + 1
	for z in CH:
		for x in CH:
			var a := z * w + x
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + w)
			st.add_index(a + 1)
			st.add_index(a + w + 1)
			st.add_index(a + w)
	chunk_meshes[cz * NC + cx].mesh = st.commit()


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Terrain"
	add_child(body)
	var cs := CollisionShape3D.new()
	height_shape = HeightMapShape3D.new()
	height_shape.map_width = VN
	height_shape.map_depth = VN
	height_shape.map_data = heights
	cs.shape = height_shape
	body.add_child(cs)


# --- Kazı ---
## p: dünya konumu. Dönüş: "ok", "max" (kürek sınırı) veya "edge".
func dig(p: Vector3, step: float, maxd: float) -> String:
	if absf(p.x) > 48 or absf(p.z) > 48:
		return "edge"
	var cur := hole_depth_at(p.x, p.z)
	var target_depth := minf(cur + step, maxd)
	if target_depth - cur < 0.03:
		return "max"
	var rad := 1.0 + target_depth * 0.75
	var gx := p.x + HALF
	var gz := p.z + HALF
	var dirty := {}
	for iz in range(int(gz - rad) - 1, int(gz + rad) + 2):
		for ix in range(int(gx - rad) - 1, int(gx + rad) + 2):
			if ix < 1 or iz < 1 or ix > N - 1 or iz > N - 1:
				continue
			var d := Vector2(ix - gx, iz - gz).length() / rad
			if d >= 1.0:
				continue
			var prof := 1.0 if d < 0.3 else 1.0 - smoothstep(0.0, 1.0, (d - 0.3) / 0.7)
			var i := _idx(ix, iz)
			var nh := base_heights[i] - target_depth * prof
			if nh < heights[i]:
				heights[i] = nh
				for ddz in [-1, 0, 1]:
					for ddx in [-1, 0, 1]:
						var ccx := clampi((ix + ddx) / CH, 0, NC - 1)
						var ccz := clampi((iz + ddz) / CH, 0, NC - 1)
						dirty[Vector2i(ccx, ccz)] = true
	for k in dirty.keys():
		_rebuild_chunk(k.x, k.y)
	height_shape.map_data = heights
	return "ok"


func check_found(p: Vector3):
	for t in targets:
		if t["found"]:
			continue
		var hd := Vector2(t["x"] - p.x, t["z"] - p.z).length()
		if hd <= 1.05 and hole_depth_at(t["x"], t["z"]) >= t["depth"] - 0.2:
			return t
	return null


# --- Hedefler ---
func _place_targets() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WORLD_SEED + 77
	var bag := []
	for k in [["civi", 12], ["teneke", 8], ["sikke", 12], ["gumus", 6], ["yuzuk", 5], ["kulce", 3], ["sandik", 4]]:
		for i in k[1]:
			bag.append(k[0])
	var id := 0
	for tname in bag:
		var pos := Vector2.ZERO
		for attempt in 40:
			pos = Vector2(rng.randf_range(-44, 44), rng.randf_range(-44, 44))
			var ok := pos.distance_to(SPAWN) > 3.0
			for t in targets:
				if pos.distance_to(Vector2(t["x"], t["z"])) < 3.2:
					ok = false
					break
			if ok:
				break
		var td: Dictionary = TYPES[tname]
		targets.append({
			"id": id, "type": tname, "name": td["name"], "x": pos.x, "z": pos.y,
			"depth": rng.randf_range(td["dmin"], td["dmax"]), "found": GameState.found_ids.has(id),
		})
		id += 1
	# Yıkık yapının altındaki yeraltı odası
	chamber_target = {"id": 999, "type": "oda", "name": TYPES["oda"]["name"],
		"x": RUIN_CENTER.x + 1.0, "z": RUIN_CENTER.y + 0.5, "depth": 2.5,
		"found": GameState.found_ids.has(999)}
	# Yapının içindeki diğer hedefleri uzaklaştır
	for t in targets:
		if Vector2(t["x"], t["z"]).distance_to(RUIN_CENTER) < 5.0:
			t["x"] -= 12.0
	targets.append(chamber_target)


func target_pos(t: Dictionary) -> Vector3:
	return Vector3(t["x"], base_height_at(t["x"], t["z"]) - t["depth"], t["z"])


## Bobin noktasındaki sinyal. Dönüş: {"s": 0..1, "t": hedef veya null}
func signal_at(p: Vector3, rng_range: float) -> Dictionary:
	var best := 0.0
	var bt = null
	for t in targets:
		if t["found"]:
			continue
		if absf(t["x"] - p.x) > 6.0 or absf(t["z"] - p.z) > 6.0:
			continue
		var d := p.distance_to(target_pos(t))
		var r: float = rng_range * TYPES[t["type"]]["mass"]
		var s := 1.0 / (1.0 + pow(d / r, 4.0))
		if s > best:
			best = s
			bt = t
	# zemin mineralizasyonu parazit
	best += maxf(0.0, mineral.get_noise_2d(p.x, p.z)) * 0.05
	return {"s": clampf(best, 0.0, 1.0), "t": bt}


## Voksel analiz için belirli bir 3B noktadaki yoğunluk.
func voxel_value(p: Vector3, rng_range: float) -> float:
	var best := 0.0
	for t in targets:
		if t["found"]:
			continue
		if absf(t["x"] - p.x) > 4.0 or absf(t["z"] - p.z) > 4.0:
			continue
		var d := p.distance_to(target_pos(t))
		var r: float = 0.35 + 0.25 * TYPES[t["type"]]["mass"] * (rng_range / 1.3)
		best = maxf(best, 1.0 / (1.0 + pow(d / r, 3.0)))
	return best


# --- Bitki örtüsü ve yapılar ---
func _clear_of_features(p: Vector2) -> bool:
	return p.distance_to(RUIN_CENTER) > 11.0 and p.distance_to(SPAWN) > 4.0


func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WORLD_SEED + 5
	var trunks := []
	while trunks.size() < 170:
		var p := Vector2(rng.randf_range(-58, 58), rng.randf_range(-58, 58))
		if _clear_of_features(p):
			trunks.append([p, rng.randf_range(0.8, 1.35), rng.randf()])
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 5.0
	trunk_mesh.radial_segments = 7
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.9
	cone.height = 3.2
	cone.radial_segments = 8
	var tm := _multimesh(trunk_mesh, trunks.size(), mat(Color(0.30, 0.21, 0.14)))
	var fm := _multimesh(cone, trunks.size() * 3, mat(Color(1, 1, 1), 0.85))
	var body := StaticBody3D.new()
	add_child(body)
	for i in trunks.size():
		var p: Vector2 = trunks[i][0]
		var sc: float = trunks[i][1]
		var y := height_at(p.x, p.y)
		var b := Basis().scaled(Vector3(sc, sc, sc)).rotated(Vector3.UP, rng.randf() * TAU)
		tm.multimesh.set_instance_transform(i, Transform3D(b, Vector3(p.x, y + 2.4 * sc, p.y)))
		var green := Color(0.10, 0.25, 0.10).lerp(Color(0.18, 0.33, 0.12), trunks[i][2])
		for k in 3:
			var ks := sc * (1.0 - k * 0.22)
			var fb := Basis().scaled(Vector3(ks, ks, ks)).rotated(Vector3.UP, rng.randf() * TAU)
			fm.multimesh.set_instance_transform(i * 3 + k, Transform3D(fb, Vector3(p.x, y + (3.0 + k * 1.5) * sc, p.y)))
			fm.multimesh.set_instance_color(i * 3 + k, green.lightened(k * 0.06))
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.3 * sc
		cyl.height = 4.0
		cs.shape = cyl
		cs.position = Vector3(p.x, y + 2.0, p.y)
		body.add_child(cs)
	# çalılar
	var bush := SphereMesh.new()
	bush.radius = 0.6
	bush.height = 0.9
	bush.radial_segments = 8
	bush.rings = 4
	var bm := _multimesh(bush, 140, mat(Color(1, 1, 1), 0.9))
	for i in 140:
		var p := Vector2(rng.randf_range(-56, 56), rng.randf_range(-56, 56))
		var s := rng.randf_range(0.6, 1.4)
		bm.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s * 0.8, s)), Vector3(p.x, height_at(p.x, p.y) + 0.2, p.y)))
		bm.multimesh.set_instance_color(i, Color(0.16, 0.30, 0.10).lerp(Color(0.25, 0.36, 0.12), rng.randf()))


func _multimesh(m: Mesh, count: int, material: StandardMaterial3D) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = m
	mm.instance_count = count
	for i in count:
		mm.set_instance_color(i, Color.WHITE)
	material.vertex_color_use_as_albedo = true
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = material
	add_child(mi)
	return mi


func _build_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WORLD_SEED + 9
	var rock := SphereMesh.new()
	rock.radial_segments = 7
	rock.rings = 4
	var rmat := mat(Color(0.45, 0.44, 0.42), 0.95)
	var body := StaticBody3D.new()
	add_child(body)
	var i := 0
	while i < 55:
		var p := Vector2(rng.randf_range(-56, 56), rng.randf_range(-56, 56))
		if not _clear_of_features(p):
			continue
		i += 1
		var s := Vector3(rng.randf_range(0.5, 2.2), rng.randf_range(0.4, 1.3), rng.randf_range(0.5, 2.0))
		var mi := MeshInstance3D.new()
		mi.mesh = rock
		mi.material_override = rmat
		mi.transform = Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(s), Vector3(p.x, height_at(p.x, p.y) + s.y * 0.15, p.y))
		add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = minf(s.x, s.z) * 0.45
		cs.shape = sh
		cs.position = mi.position
		body.add_child(cs)


static func stone_mat(c: Color) -> StandardMaterial3D:
	var m := mat(c, 0.97)
	var nt := NoiseTexture2D.new()
	var nn := FastNoiseLite.new()
	nn.frequency = 0.12
	nn.fractal_octaves = 5
	nt.noise = nn
	nt.seamless = true
	var g := Gradient.new()
	g.set_color(0, Color(0.5, 0.5, 0.5))
	g.set_color(1, Color(1.1, 1.1, 1.1))
	nt.color_ramp = g
	m.albedo_texture = nt
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	return m


func add_box(parent: Node3D, pos: Vector3, size: Vector3, material: Material, collide := true, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = pos
	mi.rotation.y = rot_y
	parent.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		mi.add_child(body)
	return mi


func _build_ruins() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WORLD_SEED + 13
	var root := Node3D.new()
	root.name = "Ruins"
	add_child(root)
	var stone := stone_mat(Color(0.36, 0.34, 0.30))
	var stone2 := stone_mat(Color(0.30, 0.28, 0.25))
	var wood := mat(Color(0.28, 0.19, 0.12), 0.9)
	var c := Vector3(RUIN_CENTER.x, height_at(RUIN_CENTER.x, RUIN_CENTER.y), RUIN_CENTER.y)
	var hw := 4.5
	# Duvarlar: blok blok, yer yer yıkık
	for side in 4:
		for k in 9:
			var t := -hw + k * 1.0 + 0.5
			if side == 0 and (k == 4 or k == 5):
				continue   # kapı boşluğu
			var h := rng.randf_range(0.4, 3.0)
			if rng.randf() < 0.18:
				continue
			var pos := Vector3.ZERO
			match side:
				0: pos = Vector3(t, h * 0.5, -hw)
				1: pos = Vector3(t, h * 0.5, hw)
				2: pos = Vector3(-hw, h * 0.5, t)
				3: pos = Vector3(hw, h * 0.5, t)
			var sz := Vector3(1.0, h, 0.5) if side < 2 else Vector3(0.5, h, 1.0)
			add_box(root, c + pos, sz, stone if (k % 2 == 0) else stone2)
	# Devrilmiş kirişler ve taşlar
	var beam := add_box(root, c + Vector3(-1.5, 0.25, 1.0), Vector3(5.0, 0.3, 0.3), wood, true, 0.5)
	beam.rotation.z = 0.12
	add_box(root, c + Vector3(2.0, 0.15, -2.0), Vector3(3.5, 0.25, 0.25), wood, true, -0.9)
	for i in 10:
		var p := Vector3(rng.randf_range(-6, 6), 0.15, rng.randf_range(-6, 6))
		var s := rng.randf_range(0.25, 0.6)
		add_box(root, c + p, Vector3(s, s * 0.7, s * 1.2), stone2, false, rng.randf() * TAU)
	# Eski kuyu
	var well := Node3D.new()
	well.position = Vector3(RUIN_CENTER.x - 8.0, height_at(RUIN_CENTER.x - 8.0, RUIN_CENTER.y - 5.0), RUIN_CENTER.y - 5.0)
	root.add_child(well)
	for i in 10:
		var a := TAU * i / 10.0
		add_box(well, Vector3(cos(a) * 1.0, 0.45, sin(a) * 1.0), Vector3(0.6, 0.9, 0.35), stone, true, -a)
	add_box(well, Vector3(-1.1, 1.3, 0), Vector3(0.15, 2.6, 0.15), wood, false)
	add_box(well, Vector3(1.1, 1.3, 0), Vector3(0.15, 2.6, 0.15), wood, false)
	add_box(well, Vector3(0, 2.5, 0), Vector3(2.4, 0.15, 0.15), wood, false)
	var dark := add_box(well, Vector3(0, 0.05, 0), Vector3(1.4, 0.05, 1.4), mat(Color(0.02, 0.02, 0.03)), false)
	dark.rotation.y = 0.3


## Yeraltı odasının yüzey girişi (oda bulununca).
func build_entrance() -> void:
	if entrance_node != null:
		return
	var t: Dictionary = chamber_target
	entrance_node = Node3D.new()
	entrance_node.name = "Entrance"
	var y := height_at(t["x"], t["z"])
	entrance_node.position = Vector3(t["x"], y, t["z"])
	add_child(entrance_node)
	var stone := mat(Color(0.40, 0.38, 0.34), 0.95)
	add_box(entrance_node, Vector3(0, 0.02, 0), Vector3(1.3, 0.04, 1.3), mat(Color(0.01, 0.01, 0.01)), false)
	add_box(entrance_node, Vector3(0, 0.1, -0.75), Vector3(1.7, 0.2, 0.2), stone, false)
	add_box(entrance_node, Vector3(0, 0.1, 0.75), Vector3(1.7, 0.2, 0.2), stone, false)
	add_box(entrance_node, Vector3(-0.75, 0.1, 0), Vector3(0.2, 0.2, 1.3), stone, false)
	add_box(entrance_node, Vector3(0.75, 0.1, 0), Vector3(0.2, 0.2, 1.3), stone, false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.3)
	l.light_energy = 1.2
	l.omni_range = 3.5
	l.position = Vector3(0, 0.6, 0)
	entrance_node.add_child(l)


func entrance_pos() -> Vector3:
	if entrance_node == null:
		return Vector3.INF
	return entrance_node.global_position
