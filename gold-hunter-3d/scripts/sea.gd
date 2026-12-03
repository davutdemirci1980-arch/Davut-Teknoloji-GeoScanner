class_name Sea
extends Node3D
## DENİZ BÖLGESİ (kurgusal): ana arazinin dışında ayrı bir kıyı + deniz alanı.
## Deniz tabanı yükseklik haritası, batık gemi, batık şehir, su altı mağarası, resif, yosun ve balık sürüleri.
## Dalış (oksijen, derinlik sınırı, dalış çantası), keşif teknesi (multibeam sonar ile taban haritası),
## kaldırma balonu ile ağır eserin yüzeye çıkarılması ve uzaktan kumandalı su altı robotu (ROV).

const O := Vector3(400.0, 0.0, 0.0)     # bölge merkezi (dünya koordinatı); su yüzeyi y = 0
const HALF := 48
const N := 96
const DOCK := Vector2(-42.0, 0.0)       # yerel koordinat
const WRECK := Vector2(2.0, -16.0)
const CITY := Vector2(22.0, 22.0)
const CAVE := Vector2(-16.0, 30.0)
const TRENCH := Vector2(28.0, -24.0)
const SNORKEL_DEPTH := 3.0
const ROV_TETHER := 40.0

var main
var depth := PackedFloat32Array()        # (N+1)² hücre, metre (pozitif)
var revealed := PackedByteArray()        # sonarla haritalanan hücreler
var targets: Array = []                  # {id, name, value, rarity, lp: Vector2, y, heavy, buried, node, state}
var bed_shape: HeightMapShape3D
var fish: Array = []
var boat: Node3D
var boat_yaw := 0.0
var boat_speed := 0.0
var boat_lp := Vector2(-36.0, 4.0)
var driving := false
var sonar_on := false
var sonar_img: Image
var _sonar_row := 0
var rov: Node3D
var rov_cam: Camera3D
var rov_on := false
var rov_battery := 100.0
var bag: Array = []                      # dalış çantasındaki küçük eserler
var turbidity := 0.0
var _t := 0.0
var _sonar_t := 0.0


static func local(p: Vector3) -> Vector2:
	return Vector2(p.x - O.x, p.z - O.z)


static func to_world(lp: Vector2, y := 0.0) -> Vector3:
	return Vector3(lp.x + O.x, y, lp.y + O.z)


func _idx(ix: int, iz: int) -> int:
	return clampi(iz, 0, N) * (N + 1) + clampi(ix, 0, N)


## Prosedürel deniz tabanı derinliği (m)
static func gen_depth(x: float, z: float, nz: FastNoiseLite) -> float:
	var d := 0.3 + smoothstep(-46.0, -18.0, x) * 9.0
	d += 15.0 * exp(-(pow(x - TRENCH.x, 2.0) / 140.0 + pow(z - TRENCH.y, 2.0) / 320.0))
	d -= 4.0 * exp(-pow(x + 6.0, 2.0) / 8.0) * (0.55 + 0.45 * sin(z * 0.28))      # resif sırtı
	var cd := Vector2(x, z).distance_to(CITY)
	if cd < 16.0:
		d = lerpf(d, 13.5, smoothstep(16.0, 9.0, cd))                                # batık şehir platosu
	var md := Vector2(x, z).distance_to(CAVE)
	if md < 9.0:
		d -= 3.0 * smoothstep(9.0, 3.0, md)
	d += nz.get_noise_2d(x, z) * 1.1
	return maxf(0.2, d)


func depth_at(lp: Vector2) -> float:
	var gx := clampf(lp.x + HALF, 0.0, N - 0.001)
	var gz := clampf(lp.y + HALF, 0.0, N - 0.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var a := lerpf(depth[_idx(ix, iz)], depth[_idx(ix + 1, iz)], fx)
	var b := lerpf(depth[_idx(ix, iz + 1)], depth[_idx(ix + 1, iz + 1)], fx)
	return lerpf(a, b, fz)


func floor_y(lp: Vector2) -> float:
	return O.y - depth_at(lp)


func build() -> void:
	var nz := FastNoiseLite.new()
	nz.seed = World.WORLD_SEED + 777
	nz.frequency = 0.06
	depth.resize((N + 1) * (N + 1))
	for iz in N + 1:
		for ix in N + 1:
			depth[iz * (N + 1) + ix] = gen_depth(ix - HALF, iz - HALF, nz)
	revealed = GameState.decode_bytes(GameState.sea.get("revealed", ""), (N + 1) * (N + 1))
	position = Vector3.ZERO
	_build_bed()
	_build_water()
	_build_dock()
	_build_wreck()
	_build_city()
	_build_cave()
	_build_life()
	_build_boat()
	_place_targets()
	sonar_img = Image.create(120, 64, false, Image.FORMAT_RGB8)
	sonar_img.fill(Color(0.02, 0.05, 0.08))


func _build_bed() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in N + 1:
		for ix in N + 1:
			var d := depth[_idx(ix, iz)]
			var sl := absf(depth[_idx(ix + 1, iz)] - depth[_idx(ix - 1, iz)]) + absf(depth[_idx(ix, iz + 1)] - depth[_idx(ix, iz - 1)])
			var sand := Color(0.78, 0.7, 0.52).lerp(Color(0.45, 0.42, 0.36), clampf(d / 20.0, 0.0, 1.0))
			var col := sand.lerp(Color(0.32, 0.3, 0.28), clampf(sl * 0.6, 0.0, 1.0))
			st.set_color(col)
			st.set_normal(Vector3(depth[_idx(ix + 1, iz)] - depth[_idx(ix - 1, iz)], 2.0, depth[_idx(ix, iz + 1)] - depth[_idx(ix, iz - 1)]).normalized())
			st.add_vertex(Vector3(O.x + ix - HALF, O.y - d, O.z + iz - HALF))
	for z in N:
		for x in N:
			var a := z * (N + 1) + x
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + N + 1)
			st.add_index(a + 1)
			st.add_index(a + N + 2)
			st.add_index(a + N + 1)
	var mi := MeshInstance3D.new()
	mi.name = "Seabed"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	mi.material_override = m
	add_child(mi)
	var body := StaticBody3D.new()
	add_child(body)
	var cs := CollisionShape3D.new()
	bed_shape = HeightMapShape3D.new()
	bed_shape.map_width = N + 1
	bed_shape.map_depth = N + 1
	var hd := PackedFloat32Array()
	hd.resize(depth.size())
	for i in depth.size():
		hd[i] = -depth[i]
	bed_shape.map_data = hd
	cs.shape = bed_shape
	cs.position = O
	body.add_child(cs)
	# bölge sınır duvarları (görünmez)
	for s in [[Vector3(HALF, 0, 0), Vector3(1, 60, N)], [Vector3(-HALF, 0, 0), Vector3(1, 60, N)], [Vector3(0, 0, HALF), Vector3(N, 60, 1)], [Vector3(0, 0, -HALF), Vector3(N, 60, 1)]]:
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s[1]
		c.shape = bs
		b.position = O + s[0]
		b.add_child(c)
		add_child(b)


func _build_water() -> void:
	var w := MeshInstance3D.new()
	w.name = "SeaSurface"
	var pm := PlaneMesh.new()
	pm.size = Vector2(N + 60, N + 60)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	w.mesh = pm
	w.material_override = main.world.water_mat
	w.position = O + Vector3(0, 0.0, 0)
	add_child(w)
	# alttan görünen yüzey (su altından bakınca parlak tavan)
	var u := MeshInstance3D.new()
	var um := PlaneMesh.new()
	um.size = Vector2(600, 600)
	um.flip_faces = true
	u.mesh = um
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.65, 0.7, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	u.material_override = m
	u.position = O + Vector3(0, -0.02, 0)
	add_child(u)


func _box(p: Vector3, s: Vector3, m: Material, rot := Vector3.ZERO, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.material_override = m
	mi.position = p
	mi.rotation = rot
	add_child(mi)
	if collide:
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s
		c.shape = bs
		b.position = p
		b.rotation = rot
		b.add_child(c)
		add_child(b)
	return mi


func _build_dock() -> void:
	var wood := World.mat(Color(0.42, 0.3, 0.18), 0.85)
	for i in 6:
		var x := DOCK.x + i * 1.6
		_box(to_world(Vector2(x, DOCK.y), 0.35), Vector3(1.5, 0.15, 2.4), wood)
		for sz in [-1, 1]:
			var pd := depth_at(Vector2(x, DOCK.y + sz))
			_box(to_world(Vector2(x, DOCK.y + sz * 1.1), 0.35 - (pd + 0.4) * 0.5), Vector3(0.2, pd + 0.8, 0.2), wood, Vector3.ZERO, false)
	# kumsal kulübesi (dalış istasyonu)
	var gy := floor_y(DOCK + Vector2(-3, 5))
	_box(to_world(DOCK + Vector2(-3, 5), gy + 1.2), Vector3(3, 2.4, 2.5), World.mat(Color(0.75, 0.7, 0.6)))
	_box(to_world(DOCK + Vector2(-3, 5), gy + 2.55), Vector3(3.4, 0.2, 2.9), World.mat(Color(0.6, 0.15, 0.1)))


func _build_wreck() -> void:
	var wood := World.mat(Color(0.25, 0.18, 0.12), 0.95)
	var y := floor_y(WRECK)
	var base := to_world(WRECK, y)
	var tilt := Vector3(0.0, 0.5, 0.18)
	var b := Basis.from_euler(tilt)
	for side in [-1, 1]:
		for k in 5:
			_box(base + b * Vector3(side * 1.6, 0.7 + k * 0.42, 0), Vector3(0.18, 0.4, 11.0 - k * 1.2 - (2.5 if side > 0 and k > 2 else 0.0)), wood, tilt)
	_box(base + b * Vector3(0, 0.35, 0), Vector3(3.2, 0.2, 10.5), wood, tilt)
	_box(base + b * Vector3(0, 1.9, -2.0), Vector3(3.0, 0.15, 4.0), wood, tilt)
	# kırık direk
	var mast := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.12
	cm.bottom_radius = 0.18
	cm.height = 6.0
	mast.mesh = cm
	mast.material_override = wood
	mast.position = base + b * Vector3(0.0, 2.6, 1.5)
	mast.rotation = Vector3(0.9, 0.5, 0.0)
	add_child(mast)


func _build_city() -> void:
	var stone := World.mat(Color(0.62, 0.66, 0.62), 0.9)
	var moss := World.mat(Color(0.32, 0.45, 0.35), 0.95)
	var gold := World.mat(Color(0.95, 0.75, 0.3), 0.3, 1.0)
	var y := floor_y(CITY)
	_box(to_world(CITY, y + 0.15), Vector3(14, 0.3, 14), stone)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4421
	for i in 10:
		var a := i * TAU / 10.0
		var p := CITY + Vector2(cos(a), sin(a)) * 6.0
		var h := 4.0 if i % 3 != 0 else rng.randf_range(1.0, 2.2)
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.35
		cm.bottom_radius = 0.4
		cm.height = h
		c.mesh = cm
		c.material_override = stone if i % 2 == 0 else moss
		c.position = to_world(p, floor_y(p) + h * 0.5 + 0.3)
		add_child(c)
		var cb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.4
		cy.height = h
		cs.shape = cy
		cb.position = c.position
		cb.add_child(cs)
		add_child(cb)
	# tapınak + hazine kasası odası
	var tp := CITY + Vector2(0, -2)
	_box(to_world(tp + Vector2(-2.6, 0), y + 1.6), Vector3(0.5, 3.0, 5), stone)
	_box(to_world(tp + Vector2(2.6, 0), y + 1.6), Vector3(0.5, 3.0, 5), stone)
	_box(to_world(tp + Vector2(0, -2.3), y + 1.6), Vector3(5.6, 3.0, 0.5), moss)
	_box(to_world(tp, y + 3.3), Vector3(6.2, 0.4, 5.8), stone)
	_box(to_world(tp + Vector2(0, -1.6), y + 0.9), Vector3(1.2, 1.2, 0.8), gold, Vector3.ZERO, false)
	# yıkık duvarlar
	for i in 4:
		var p := CITY + Vector2(rng.randf_range(-7, 7), rng.randf_range(4, 8))
		_box(to_world(p, floor_y(p) + 0.8), Vector3(rng.randf_range(2, 4), 1.6, 0.4), moss, Vector3(0, rng.randf() * PI, rng.randf_range(-0.2, 0.2)))


func _build_cave() -> void:
	var rock := World.mat(Color(0.28, 0.27, 0.26), 1.0)
	var y := floor_y(CAVE)
	# 12 m'lik kaya tüneli (duvarlar + tavan); içi karanlık
	for i in 6:
		var p := CAVE + Vector2(-6.0 + i * 2.2, 0)
		var fy := floor_y(p)
		_box(to_world(p + Vector2(0, -1.6), fy + 1.4), Vector3(2.3, 3.2, 0.8), rock)
		_box(to_world(p + Vector2(0, 1.6), fy + 1.4), Vector3(2.3, 3.2, 0.8), rock)
		_box(to_world(p, fy + 3.2), Vector3(2.3, 0.6, 4.0), rock)
	_box(to_world(CAVE + Vector2(7.4, 0), y + 1.4), Vector3(0.8, 3.2, 4.0), rock)


func _build_life() -> void:
	# yosun ormanı (MultiMesh) ve balık sürüleri
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var qm := QuadMesh.new()
	qm.size = Vector2(0.35, 1.6)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.2, 0.5, 0.25)
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = sm
	mm.mesh = qm
	var rng := RandomNumberGenerator.new()
	rng.seed = 9090
	var xs := []
	for i in 600:
		var lp := Vector2(rng.randf_range(-40, 44), rng.randf_range(-44, 44))
		var d := depth_at(lp)
		if d < 2.0 or d > 16.0 or lp.distance_to(CITY) < 8.0 or lp.distance_to(WRECK) < 6.0:
			continue
		var t := Transform3D(Basis.from_euler(Vector3(0, rng.randf() * PI, 0)).scaled(Vector3.ONE * rng.randf_range(0.6, 1.6)), to_world(lp, -d + 0.7))
		xs.append(t)
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.9, 0.6, 0.2)
	fm.metallic = 0.4
	for s in 4:
		var school := Node3D.new()
		add_child(school)
		var c := Vector2(rng.randf_range(-25, 30), rng.randf_range(-30, 30))
		var items := []
		for i in 14:
			var f := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.08, 0.14, 0.35)
			f.mesh = bm
			f.material_override = fm
			school.add_child(f)
			items.append([f, rng.randf() * TAU, rng.randf_range(0.6, 2.2)])
		fish.append({"node": school, "c": c, "y": -clampf(depth_at(c) * 0.5, 1.5, 8.0), "items": items, "ph": rng.randf() * TAU})


func _build_boat() -> void:
	boat = Node3D.new()
	boat.name = "Boat"
	add_child(boat)
	var hull := World.mat(Color(0.9, 0.9, 0.88), 0.4)
	var trim := World.mat(Color(0.1, 0.3, 0.6), 0.5)
	var parts := [[Vector3(0, 0.15, 0), Vector3(1.8, 0.5, 4.2), hull], [Vector3(0, 0.45, 0.2), Vector3(1.9, 0.12, 4.0), trim],
		[Vector3(0, 0.8, 0.9), Vector3(1.2, 0.7, 1.2), hull], [Vector3(0, 0.25, -2.2), Vector3(1.2, 0.4, 0.6), hull]]
	for pt in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pt[1]
		mi.mesh = bm
		mi.material_override = pt[2]
		mi.position = pt[0]
		boat.add_child(mi)
	var sp: Array = GameState.sea.get("boat", [])
	if sp.size() == 3:
		boat_lp = Vector2(sp[0], sp[1])
		boat_yaw = float(sp[2])
	boat.visible = GameState.has_eq("tekne")


## Hazineler: konumlar tohumdan; bulunanlar kayıttan
func _place_targets() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = GameState.world_seed * 13 + 5
	var spots := [
		[WRECK + Vector2(0.3, -1.2), "Batık Geminin Sandığı", 2400, 2, true],
		[WRECK + Vector2(-1.0, 2.5), "Gemi Çanı", 650, 1, true],
		[WRECK + Vector2(2.6, 1.0), "Mavi Akıntı Gümüş Sikkesi", 180, 1, false],
		[CITY + Vector2(0, -3.6), "Derin Mavi Krallığı Altın Maskesi", 5200, 3, true],
		[CITY + Vector2(4.0, 3.0), "Mercan Taçlı Heykelcik", 900, 2, true],
		[CITY + Vector2(-4.5, 2.0), "Derin Mavi Krallığı Yüzüğü", 420, 1, false],
		[CAVE + Vector2(5.5, 0.0), "Mağara Hazine Kasası", 3100, 2, true],
		[CAVE + Vector2(1.0, 0.6), "İnci Kolye", 700, 2, false],
		[TRENCH + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3)), "Hendek Kehribarı", 1500, 2, false],
	]
	for i in 9:
		var lp := Vector2(rng.randf_range(-30, 40), rng.randf_range(-40, 40))
		if depth_at(lp) < 2.5:
			lp.x += 15.0
		spots.append([lp, ["Bronz Amfora", "Mavi Akıntı Sikkesi", "Denizci Pusulası"][i % 3], [160, 90, 260][i % 3], i % 2, i % 3 == 0])
	var done: Array = GameState.sea.get("found", [])
	for i in spots.size():
		var s: Array = spots[i]
		var id := 5000 + i
		var lp: Vector2 = s[0]
		var buried := rng.randf_range(0.3, 1.0) if not s[4] and i % 2 == 0 else 0.0
		var t := {"id": id, "name": s[1], "value": s[2], "rarity": s[3], "lp": lp, "heavy": s[4], "buried": buried,
			"state": "found" if done.has(id) else "bed", "node": null}
		if t["state"] == "bed":
			t["node"] = _target_mesh(t)
		targets.append(t)


func _target_mesh(t: Dictionary) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var heavy: bool = t["heavy"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.7, 0.35) if int(t["rarity"]) >= 2 else Color(0.55, 0.45, 0.35)
	m.metallic = 0.7
	m.roughness = 0.45
	var mi := MeshInstance3D.new()
	if heavy:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 0.6, 0.6)
		mi.mesh = bm
	else:
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.24
		mi.mesh = sm
	mi.material_override = m
	n.add_child(mi)
	_place_on_bed(t, n)
	return n


func _place_on_bed(t: Dictionary, n: Node3D) -> void:
	var lp: Vector2 = t["lp"]
	var h := 0.3 if t["heavy"] else 0.08
	n.position = to_world(lp, floor_y(lp) + h - float(t["buried"]) * h * 2.2)


## --- Dalış ---
func diver_depth() -> float:
	return maxf(0.0, -(main.player.global_position.y + 1.55))


func eyes_under() -> bool:
	return main.player.global_position.y + 1.62 < O.y - 0.05


func max_oxygen() -> float:
	if not GameState.has_eq("dalis"):
		return 30.0
	return [180.0, 300.0, 420.0, 600.0][GameState.upgrades.get("dalis", 0)]


func max_dive_depth() -> float:
	return SNORKEL_DEPTH if not GameState.has_eq("dalis") else 30.0


func near_lift_point(lp: Vector2) -> bool:
	return lp.distance_to(DOCK) < 7.0 or (boat.visible and lp.distance_to(boat_lp) < 5.0)


## Dalgıcın önündeki yakın eser
func nearest_target(lp: Vector2, y: float, r := 2.2):
	var best = null
	var bd := r
	for t in targets:
		if t["state"] != "bed":
			continue
		var n: Node3D = t["node"]
		var d := n.global_position.distance_to(Vector3(lp.x + O.x, y, lp.y + O.z))
		if d < bd:
			bd = d
			best = t
	return best


## Kumu yelpazeyle açma (gömülü eser)
func fan_sand(t: Dictionary) -> void:
	t["buried"] = maxf(0.0, float(t["buried"]) - 0.34)
	turbidity = minf(1.0, turbidity + 0.35)
	_place_on_bed(t, t["node"])


func take_small(t: Dictionary) -> String:
	if float(t["buried"]) > 0.0:
		fan_sand(t)
		return "Kumu yelpazeyle açıyorsun... (%d%% gömülü)" % int(float(t["buried"]) * 100)
	if t["heavy"]:
		return "Bu ağır: kaldırma balonu bağla."
	if bag.size() >= 4:
		return "Dalış çantası dolu (4). Yüzeye çık."
	t["state"] = "bag"
	t["node"].queue_free()
	t["node"] = null
	bag.append(t)
	return "%s çantaya kondu. Tekneye/iskeleye çıkınca envantere geçer." % t["name"]


func attach_liftbag(t: Dictionary) -> String:
	if float(t["buried"]) > 0.0:
		fan_sand(t)
		return "Önce kumu aç (%d%% gömülü)." % int(float(t["buried"]) * 100)
	if GameState.liftbags <= 0:
		return "Kaldırma balonun yok (mağazadan al)."
	GameState.liftbags -= 1
	t["state"] = "rising"
	return "Balon şişiyor: %s yüzeye yükseliyor." % t["name"]


## Yüzeyde yüzen eseri tekneye/iskeleye al
func load_floating(t: Dictionary) -> String:
	_collect(t)
	return "%s tekneye alındı ve envantere eklendi!" % t["name"]


func _collect(t: Dictionary) -> void:
	t["state"] = "found"
	if t["node"] != null:
		t["node"].queue_free()
		t["node"] = null
	GameState.add_item(t["name"], int(t["value"]), "deniz", int(t["rarity"]))
	var f: Array = GameState.sea.get("found", [])
	f.append(int(t["id"]))
	GameState.sea["found"] = f
	GameState.progress("find_any")
	GameState.add_xp(60 + int(t["rarity"]) * 60)
	main.play_chime()


func deposit_bag() -> int:
	var n := bag.size()
	for t in bag:
		_collect(t)
	bag.clear()
	return n


func lose_bag() -> void:
	for t in bag:
		t["state"] = "bed"
		t["node"] = _target_mesh(t)
	bag.clear()


## El sonarı: menzildeki gerçek hedefler (mesafe + yön)
func hand_sonar(p: Vector3) -> Array:
	var lp := local(p)
	var out := []
	for t in targets:
		if t["state"] != "bed":
			continue
		var d: float = lp.distance_to(t["lp"])
		if d < 18.0:
			var ang := atan2(t["lp"].x - lp.x, -(t["lp"].y - lp.y))
			out.append([d, int(round(fposmod(ang, TAU) / (TAU / 12.0))) % 12, t])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out.slice(0, 3)


## --- Tekne ve multibeam sonar ---
func swath() -> float:
	return clampf(depth_at(boat_lp) * 1.4, 4.0, 18.0)


func sonar_sweep() -> int:
	var n := 0
	var right := Vector2(cos(boat_yaw), -sin(boat_yaw))
	var sw := swath()
	var steps := int(sw * 2.0)
	for i in range(-steps, steps + 1):
		var q := boat_lp + right * (i * 0.5)
		var ix := int(round(q.x + HALF))
		var iz := int(round(q.y + HALF))
		if ix < 0 or iz < 0 or ix > N or iz > N:
			continue
		var k := _idx(ix, iz)
		if revealed[k] == 0:
			revealed[k] = 1
			n += 1
	# kayan (waterfall) yandan taramalı sonar görüntüsü: dönüş gücü taban eğiminden + hedef yansımaları
	sonar_img.blit_rect(sonar_img, Rect2i(0, 0, 120, 63), Vector2i(0, 1))
	for px in 120:
		var off := (px - 60) / 60.0 * sw
		var q := boat_lp + right * off
		var d := depth_at(q)
		var sl := depth_at(q + right * 0.5) - d
		var v := clampf(0.45 - sl * 1.5 - absf(off) / sw * 0.25, 0.05, 1.0)
		for t in targets:
			if t["state"] == "bed" and q.distance_to(t["lp"]) < 0.7:
				v = 1.0 if float(t["buried"]) < 0.6 else 0.7
		sonar_img.set_pixel(px, 0, Color(v * 0.95, v * 0.75, v * 0.35))
	return n


func revealed_ratio() -> float:
	var c := 0
	for b in revealed:
		c += b
	return float(c) / revealed.size()


func sonar_contacts() -> Array:
	var out := []
	for t in targets:
		if t["state"] != "bed":
			continue
		var lp: Vector2 = t["lp"]
		if revealed[_idx(int(round(lp.x + HALF)), int(round(lp.y + HALF)))] == 1 and float(t["buried"]) < 0.9:
			out.append(t)
	return out


func drive_boat(delta: float, inp: Vector2) -> void:
	boat_speed = move_toward(boat_speed, -inp.y * 9.0, delta * 5.0)
	boat_yaw -= inp.x * delta * 1.2 * clampf(absf(boat_speed) / 3.0, 0.3, 1.0)
	var fwd := Vector2(-sin(boat_yaw), -cos(boat_yaw))
	var np := boat_lp + fwd * boat_speed * delta
	if depth_at(np) > 1.0 and absf(np.x) < HALF - 3 and absf(np.y) < HALF - 3:
		boat_lp = np
	else:
		boat_speed = 0.0
	if sonar_on:
		_sonar_t += delta
		if _sonar_t > 0.25:
			_sonar_t = 0.0
			sonar_sweep()


## --- ROV ---
func launch_rov() -> String:
	if not GameState.has_eq("rov"):
		return "Su altı robotun (ROV) yok."
	if not driving:
		return "ROV tekneden indirilir: önce tekneye bin."
	rov_on = true
	rov = Node3D.new()
	add_child(rov)
	rov.global_position = to_world(boat_lp, -1.0)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.4, 0.9)
	body.mesh = bm
	body.material_override = World.mat(Color(0.95, 0.75, 0.1), 0.5)
	rov.add_child(body)
	var l := SpotLight3D.new()
	l.spot_range = 14.0
	l.light_energy = 3.0
	l.spot_angle = 35
	rov.add_child(l)
	rov_cam = Camera3D.new()
	rov_cam.position = Vector3(0, 0.6, 1.8)
	rov_cam.rotation.x = -0.25
	rov.add_child(rov_cam)
	rov_cam.current = true
	return "ROV suya indirildi. Kablo uzunluğu %d m." % int(ROV_TETHER)


func rov_step(delta: float, inp: Vector2, vert: float, yaw_in: float) -> void:
	if rov == null:
		return
	rov_battery = maxf(0.0, rov_battery - delta * 0.6)
	rov.rotation.y -= yaw_in * delta * 1.5
	var b := rov.global_transform.basis
	var v := (b * Vector3(inp.x, 0, inp.y)) * 2.5 + Vector3(0, vert * 1.5, 0)
	var np := rov.global_position + v * delta
	var lp := local(np)
	np.y = clampf(np.y, floor_y(lp) + 0.35, O.y - 0.4)
	if lp.distance_to(boat_lp) <= ROV_TETHER and absf(lp.x) < HALF - 1 and absf(lp.y) < HALF - 1:
		rov.global_position = np
	if rov_battery <= 0.0:
		recall_rov()


func rov_target():
	if rov == null:
		return null
	return nearest_target(local(rov.global_position), rov.global_position.y, 2.0)


func recall_rov() -> void:
	rov_on = false
	if rov != null:
		rov.queue_free()
		rov = null
	if driving:
		main.player.cam.current = false
		_boat_cam.current = true
	else:
		main.player.cam.current = true


var _boat_cam: Camera3D


func board(v: bool) -> void:
	driving = v
	var pl: Player = main.player
	pl.frozen = v
	if v:
		if _boat_cam == null:
			_boat_cam = Camera3D.new()
			_boat_cam.position = Vector3(0, 4.0, 8.0)
			_boat_cam.rotation.x = -0.35
			boat.add_child(_boat_cam)
		_boat_cam.current = true
		pl.visible = false
	else:
		sonar_on = false
		if rov_on:
			recall_rov()
		var fwd := Vector2(cos(boat_yaw), -sin(boat_yaw))
		var lp := boat_lp + fwd * 2.2
		pl.global_position = to_world(lp, 0.3 if depth_at(lp) < 1.2 else -1.3)
		pl.visible = true
		pl.cam.current = true
		GameState.sea["boat"] = [boat_lp.x, boat_lp.y, boat_yaw]


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	turbidity = maxf(0.0, turbidity - delta * 0.08)
	boat.global_position = to_world(boat_lp, 0.05 + sin(_t * 1.3) * 0.06)
	boat.rotation = Vector3(sin(_t * 0.9) * 0.03, boat_yaw, sin(_t * 1.1) * 0.04)
	for f in fish:
		var c: Vector2 = f["c"]
		var ph: float = f["ph"] + _t * 0.25
		for it in f["items"]:
			var a: float = ph + it[1] * 0.15
			var r: float = 3.0 + it[2]
			var p := to_world(c + Vector2(cos(a), sin(a)) * r + Vector2(sin(it[1]) * 0.6, 0), f["y"] + sin(it[1] * 3.0 + _t) * 0.4)
			it[0].global_position = p
			it[0].rotation.y = -a
	for t in targets:
		if t["state"] == "rising" and t["node"] != null:
			var n: Node3D = t["node"]
			n.global_position.y = minf(O.y + 0.1, n.global_position.y + delta * 1.4)
			if n.global_position.y >= O.y + 0.09:
				t["state"] = "floating"
		elif t["state"] == "floating" and t["node"] != null:
			t["node"].global_position.y = O.y + 0.1 + sin(_t * 2.0 + float(t["id"])) * 0.05


## ---------- Bölge denetimi (main tarafından çağrılır) ----------
var oxygen := 30.0
var _blackout := false


func enter(at_dock := true) -> void:
	visible = true
	oxygen = max_oxygen()
	var pl: Player = main.player
	pl.free_zone = true
	pl.global_position = to_world(DOCK + Vector2(1.5, 0), 0.6)
	pl.velocity = Vector3.ZERO
	pl.yaw = -PI / 2


func leave() -> void:
	if driving:
		board(false)
	if rov_on:
		recall_rov()
	lose_bag()
	visible = false
	var pl: Player = main.player
	pl.swimming = false
	pl.free_zone = false
	main.atmo.underwater = -1.0


## Her kare: yüzme durumu, oksijen, derinlik sınırı, çanta teslimi, görsel su altı efekti
func tick(delta: float) -> String:
	var pl: Player = main.player
	var msg := ""
	if driving:
		var inp: Vector2 = main.ui.joystick.value()
		var k := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
		if k != Vector2.ZERO:
			inp = k
		if rov_on:
			rov_step(delta, Vector2(0, inp.y), pl.swim_v, inp.x)
		else:
			drive_boat(delta, inp)
		pl.global_position = to_world(boat_lp, 0.6)
	var lp := local(pl.global_position)
	var bed := depth_at(lp)
	pl.swimming = not driving and bed > 1.3 and pl.global_position.y < O.y - 0.4
	if pl.swimming:
		var md := max_dive_depth()
		if diver_depth() > md:
			pl.global_position.y = -(md + 1.55)
			pl.velocity.y = maxf(pl.velocity.y, 0.0)
			if not GameState.has_eq("dalis"):
				msg = "Dalış takımı olmadan %d m'den derine inemezsin." % int(md)
	if eyes_under() and not driving:
		oxygen -= delta * (1.0 + diver_depth() / 15.0)
		if oxygen <= 0.0 and not _blackout:
			_blackout = true
			lose_bag()
			GameState.energy = maxf(0.0, GameState.energy - 30.0)
			pl.global_position = to_world(DOCK + Vector2(1.5, 0), 0.6)
			pl.velocity = Vector3.ZERO
			msg = "Oksijen bitti! Bayıldın, iskeleye çekildin; çantadaki eserler dibe düştü."
	else:
		oxygen = minf(max_oxygen(), oxygen + delta * 12.0)
		_blackout = false
		if not bag.is_empty() and near_lift_point(lp):
			var n := deposit_bag()
			msg = "%d eser yüzeye çıkarıldı ve envantere eklendi!" % n
	# su altı görünümü: kameranın derinliğine göre
	var cam := get_viewport().get_camera_3d()
	var cd := -1.0
	if cam != null and cam.global_position.y < O.y - 0.02:
		cd = O.y - cam.global_position.y
	main.atmo.underwater = cd
	main.atmo.turbidity = turbidity
	return msg


func interact_kind(pl_pos: Vector3) -> Array:
	var lp := local(pl_pos)
	if driving:
		if rov_on:
			var rt = rov_target()
			if rt != null and rt["heavy"]:
				return ["rov_lift", "ROV: Balon Bağla (%d)" % GameState.liftbags, rt]
			return ["", "", null]
		for t in targets:
			if t["state"] == "floating" and t["node"] != null and local(t["node"].global_position).distance_to(boat_lp) < 5.0:
				return ["load", "Tekneye Al: %s" % t["name"], t]
		return ["unboard", "Tekneden İn", null]
	var t = nearest_target(lp, pl_pos.y + 0.8)
	if t != null:
		if t["heavy"] and float(t["buried"]) <= 0.0:
			return ["lift", "Balon Bağla (%d)" % GameState.liftbags, t]
		return ["take", "Kumu Aç" if float(t["buried"]) > 0.0 else "Çantaya Al", t]
	for f in targets:
		if f["state"] == "floating" and f["node"] != null and pl_pos.distance_to(f["node"].global_position) < 3.0 and near_lift_point(lp):
			return ["load", "Kıyıya Çek: %s" % f["name"], f]
	if boat.visible and lp.distance_to(boat_lp) < 3.5:
		return ["board", "Tekneye Bin", null]
	if lp.distance_to(DOCK) < 4.0 and not eyes_under():
		return ["sea_exit", "Ana Bölgeye Dön", null]
	return ["", "", null]


func do_interact(kind: String, obj) -> String:
	match kind:
		"take": return take_small(obj)
		"lift", "rov_lift": return attach_liftbag(obj)
		"load": return load_floating(obj)
		"board":
			board(true)
			return "Tekneye bindin. Joystick: gaz/dümen. Sonar ile tabanı haritala."
		"unboard":
			board(false)
			return "Tekneden indin."
	return ""
