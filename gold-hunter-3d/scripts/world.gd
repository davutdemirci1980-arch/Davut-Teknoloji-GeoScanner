class_name World
extends Node3D
## Açık dünya orman haritası: prosedürel arazi (dokulu), akarsu, mağara, kayalıklar,
## terk edilmiş yapılar, rüzgârla sallanan bitki örtüsü (LOD'lu), gömülü hedefler,
## mineral kaynaklı sahte sinyaller, katmanlı dinamik kazı ve gradyometre hacim verisi.

const N := 128
const VN := N + 1
const HALF := N / 2
const CH := 16
const NC := N / CH
const WORLD_SEED := 20261202

const RUIN_CENTER := Vector2(16.0, 12.0)
const SPAWN := Vector2(-6.0, -4.0)
const CAVE := Vector2(-36.0, 30.0)
const HUT := Vector2(-18.0, 22.0)
const VILLAGE := Vector2(34.0, 34.0)      # terk edilmiş köy
const TEMPLE := Vector2(-34.0, -42.0)     # antik tapınak
const DESERT := Vector2(38.0, -38.0)      # çöl bölgesi merkezi
const DESERT_R := 20.0
const ROOM_FLOOR_DEPTH := 5.7   # yeraltı kompleksinin zemin derinliği

## Metal sınıfları: demir, aluminyum, bakir, gumus, altin, karisik
const TYPES := {
	"civi":   {"name": "Paslı Çivi",            "vdi": 12, "mass": 0.55, "value": 2,   "dmin": 0.1, "dmax": 0.5,  "metal": "demir"},
	"teneke": {"name": "Eski Teneke Kutu",      "vdi": 31, "mass": 0.95, "value": 5,   "dmin": 0.1, "dmax": 0.6,  "metal": "aluminyum"},
	"sikke":  {"name": "Bronz Sikke",           "vdi": 57, "mass": 0.62, "value": 60,  "dmin": 0.2, "dmax": 0.9,  "metal": "bakir"},
	"gumus":  {"name": "Gümüş Sikke",           "vdi": 79, "mass": 0.62, "value": 140, "dmin": 0.3, "dmax": 1.0,  "metal": "gumus"},
	"yuzuk":  {"name": "Altın Yüzük",           "vdi": 66, "mass": 0.55, "value": 220, "dmin": 0.2, "dmax": 1.0,  "metal": "altin"},
	"kulce":  {"name": "Altın Külçe",           "vdi": 71, "mass": 1.25, "value": 700, "dmin": 0.6, "dmax": 1.15, "metal": "altin"},
	"muhur":  {"name": "Antik Mühür",           "vdi": 55, "mass": 0.7,  "value": 450, "dmin": 0.5, "dmax": 1.3,  "metal": "bakir"},
	"fibula": {"name": "Bronz Fibula",          "vdi": 60, "mass": 0.6,  "value": 380, "dmin": 0.4, "dmax": 1.1,  "metal": "bakir"},
	"muska":  {"name": "Gümüş Muska",           "vdi": 81, "mass": 0.6,  "value": 520, "dmin": 0.5, "dmax": 1.3,  "metal": "gumus"},
	"sandik": {"name": "Gömülü Hazine Sandığı", "vdi": 52, "mass": 2.1,  "value": 0,   "dmin": 1.4, "dmax": 1.85, "metal": "karisik"},
	"magara": {"name": "Mağara Sandığı",        "vdi": 50, "mass": 1.8,  "value": 0,   "dmin": 0.7, "dmax": 0.7,  "metal": "karisik"},
	"eser":   {"name": "Antik Eser",            "vdi": 63, "mass": 0.8,  "value": 0,   "dmin": 0.4, "dmax": 1.3,  "metal": "altin"},
	"efsane": {"name": "Efsanevi Hazine",       "vdi": 70, "mass": 1.6,  "value": 0,   "dmin": 1.2, "dmax": 1.2,  "metal": "altin"},
	"oda":    {"name": "Yeraltı Odası Kapağı",  "vdi": 40, "mass": 2.3,  "value": 0,   "dmin": 2.5, "dmax": 2.5,  "metal": "demir"},
}
const METAL_NAMES := {"demir": "Demir", "aluminyum": "Alüminyum", "bakir": "Bakır/Bronz",
	"gumus": "Gümüş", "altin": "Altın", "karisik": "Karışık metal", "mineral": "Mineral (sahte)"}
const LAYERS := [
	{"name": "Toprak", "until": 0.7, "hard": 1.0, "color": Color(0.33, 0.22, 0.13)},
	{"name": "Taşlı katman", "until": 1.6, "hard": 2.0, "color": Color(0.36, 0.31, 0.25)},
	{"name": "Ana kaya", "until": 99.0, "hard": 3.5, "color": Color(0.42, 0.41, 0.39)},
	{"name": "Kum", "until": 1.2, "hard": 0.6, "color": Color(0.74, 0.62, 0.40)},
	{"name": "Çakıl", "until": 1.4, "hard": 1.6, "color": Color(0.50, 0.47, 0.42)},
]
const SPOIL_BULK := 1.25          # kazılan toprak kabarır: yığın hacmi = çukur hacmi × 1.25
const MUD_COLOR := Color(0.20, 0.15, 0.10)

var heights := PackedFloat32Array()
var base_heights := PackedFloat32Array()
var targets: Array = []
var minerals: Array = []
var voids: Array = []        # [{aabb: AABB, name, room}]
var chunk_meshes: Array = []
var water_mesh: MeshInstance3D
var sea = null              # Sea (deniz bölgesi)
var last_removed := 0.0       # son kazı darbesinde çıkan hacim (m³)
var terrain_mat: StandardMaterial3D
var foliage_mat: ShaderMaterial
var water_mat: ShaderMaterial
var height_shape: HeightMapShape3D
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var mineral := FastNoiseLite.new()
var entrance_node: Node3D
var chamber_target = null
var tree_lod: Array = []     # [[near_mmi, far_mmi, trunk_mmi]]
var view_distance := 90.0
var map_image: Image
var lake_center := Vector2(1000, 1000)
var lake_r := 0.0
var lake_y := 0.0
var season_snow := 0.0          # yaşayan dünya: kış örtüsü (0..1)
var season_autumn := 0.0        # sonbahar kızıllığı (0..1)
var season_dry := 0.0           # yaz kuruluğu (0..1)
var cave_end_wall: MeshInstance3D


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
	_build_voids()
	_find_lake()
	_place_targets()
	_build_trees()
	_build_rocks()
	_build_ruins()
	_build_hut()
	_build_cave()
	_build_river()
	_build_biomes()
	_build_map_image()
	rebuild_water()
	_build_harbor()
	if GameState.chamber_open and chamber_target != null:
		build_entrance()


# --- Arazi üretimi ---
static func river_z(x: float) -> float:
	return -26.0 + sin(x * 0.06) * 9.0 + sin(x * 0.13 + 1.0) * 3.0

static func river_dist(x: float, z: float) -> float:
	return absf(z - river_z(x)) * 0.92

func _raw_height(x: float, z: float) -> float:
	return noise.get_noise_2d(x, z) * 7.0 + detail.get_noise_2d(x, z) * 0.35

func _gen_height(x: float, z: float) -> float:
	var h := _raw_height(x, z)
	for c in [RUIN_CENTER, CAVE, HUT]:
		var rd := Vector2(x, z).distance_to(c)
		if rd < 12.0:
			h = lerpf(_raw_height(c.x, c.y), h, smoothstep(7.0, 12.0, rd))
	var rdist := river_dist(x, z)
	if rdist < 9.0:
		var bank := _raw_height(x, river_z(x)) - 0.6
		h = lerpf(minf(h, bank) - 2.0 * (1.0 - smoothstep(0.0, 3.0, rdist)), h, smoothstep(2.5, 9.0, rdist))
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

## Konuma bağlı katman: çölde üstte kum, akarsu yakınında çakıl bandı, altta hep ana kaya
func layer_index_at(x: float, z: float, depth: float) -> int:
	var li := layer_index(depth)
	if li == 2:
		return 2
	if Vector2(x, z).distance_to(DESERT) < DESERT_R and depth < 1.2:
		return 3
	if river_dist(x, z) < 9.0 and depth >= 0.5:
		return 4
	return li


## Yeraltı su tablası derinliği (m): akarsu/göl yakınında sığ, çölde çok derin
func water_table(x: float, z: float) -> float:
	var wt := 2.3
	wt = minf(wt, lerpf(0.9, 2.3, clampf((river_dist(x, z) - 3.5) / 12.0, 0.0, 1.0)))
	if lake_r > 0.0:
		wt = minf(wt, lerpf(1.0, 2.3, clampf((Vector2(x, z).distance_to(lake_center) - lake_r) / 10.0, 0.0, 1.0)))
	if Vector2(x, z).distance_to(DESERT) < DESERT_R:
		wt = 5.0
	return wt


func in_groundwater(x: float, z: float) -> bool:
	return hole_depth_at(x, z) > water_table(x, z) + 0.03


## Çukurun toplam hacmi (m³, 1 m ızgara): merkez etrafında taban altındaki kısım
func hole_volume(x: float, z: float, r := 5.0) -> float:
	var v := 0.0
	var gx := x + HALF
	var gz := z + HALF
	for iz in range(int(gz - r), int(gz + r) + 1):
		for ix in range(int(gx - r), int(gx + r) + 1):
			if ix < 0 or iz < 0 or ix > N or iz > N:
				continue
			v += maxf(0.0, base_heights[_idx(ix, iz)] - heights[_idx(ix, iz)])
	return v


## Su tablasının altına inen hücrelere su yüzeyi (tek mesh, kayıttan da yeniden kurulur)
func rebuild_water() -> void:
	if water_mesh == null:
		water_mesh = MeshInstance3D.new()
		water_mesh.name = "Groundwater"
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.2, 0.12, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.08
		mat.metallic_specular = 0.9
		water_mesh.material_override = mat
		add_child(water_mesh)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for iz in range(1, N):
		for ix in range(1, N):
			var i := _idx(ix, iz)
			if base_heights[i] - heights[i] < 0.85:
				continue
			var x := float(ix - HALF)
			var z := float(iz - HALF)
			var wt := water_table(x, z)
			var wy := base_heights[i] - wt
			if heights[i] >= wy:
				continue
			var e := 0.6
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(x - e, wy, z - e))
			st.add_vertex(Vector3(x + e, wy, z - e))
			st.add_vertex(Vector3(x + e, wy, z + e))
			st.add_vertex(Vector3(x - e, wy, z - e))
			st.add_vertex(Vector3(x + e, wy, z + e))
			st.add_vertex(Vector3(x - e, wy, z + e))
			n += 1
	water_mesh.mesh = st.commit() if n > 0 else null


static func layer_index(depth: float) -> int:
	for i in LAYERS.size():
		if depth < LAYERS[i]["until"]:
			return i
	return LAYERS.size() - 1


# --- Malzemeler ---
func _make_materials() -> void:
	terrain_mat = StandardMaterial3D.new()
	terrain_mat.vertex_color_use_as_albedo = true
	terrain_mat.roughness = 0.95
	var nn := FastNoiseLite.new()
	nn.frequency = 0.08
	nn.fractal_octaves = 5
	var nt := NoiseTexture2D.new()
	nt.noise = nn
	nt.seamless = true
	nt.width = 512
	nt.height = 512
	var g := Gradient.new()
	g.set_color(0, Color(0.6, 0.6, 0.6))
	g.set_color(1, Color(1.1, 1.1, 1.1))
	nt.color_ramp = g
	terrain_mat.albedo_texture = nt
	var nm := NoiseTexture2D.new()
	nm.noise = nn
	nm.seamless = true
	nm.width = 512
	nm.height = 512
	nm.as_normal_map = true
	nm.bump_strength = 6.0
	terrain_mat.normal_enabled = true
	terrain_mat.normal_texture = nm
	terrain_mat.normal_scale = 0.8
	terrain_mat.detail_enabled = true
	var dn := FastNoiseLite.new()
	dn.frequency = 0.4
	var dt := NoiseTexture2D.new()
	dt.noise = dn
	dt.seamless = true
	dt.width = 256
	dt.height = 256
	var dg := Gradient.new()
	dg.set_color(0, Color(0.75, 0.75, 0.75))
	dg.set_color(1, Color(1, 1, 1))
	dt.color_ramp = dg
	terrain_mat.detail_albedo = dt
	terrain_mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	terrain_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float wind = 1.0;
uniform float base_y = -1.6;
uniform vec4 season_col = vec4(0.0);
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = max(VERTEX.y - base_y, 0.0);
	float t = TIME * (1.2 + wind * 0.8);
	float s = (sin(t + wp.x * 0.35 + wp.z * 0.22) + 0.4 * sin(t * 2.3 + wp.z * 0.5)) * 0.035 * h * wind;
	VERTEX.x += s;
	VERTEX.z += s * 0.6;
}
void fragment() {
	ALBEDO = mix(COLOR.rgb, season_col.rgb, season_col.a * (0.6 + 0.4 * COLOR.g));
	ROUGHNESS = 0.85;
}
"""
	foliage_mat = ShaderMaterial.new()
	foliage_mat.shader = sh


func set_wind(w: float) -> void:
	foliage_mat.set_shader_parameter("wind", w)


func set_view_distance(d: float) -> void:
	view_distance = d
	for l in tree_lod:
		l[0].visibility_range_end = minf(40.0, d)
		l[1].visibility_range_begin = 40.0
		l[1].visibility_range_end = d
		l[2].visibility_range_end = d


static func mat(c: Color, rough := 0.9, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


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
	var nm := NoiseTexture2D.new()
	nm.noise = nn
	nm.seamless = true
	nm.as_normal_map = true
	nm.bump_strength = 8.0
	m.normal_enabled = true
	m.normal_texture = nm
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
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
	for c in [RUIN_CENTER, HUT]:
		var rd := Vector2(x, z).distance_to(c)
		if rd < 9.0:
			grass = grass.lerp(Color(0.42, 0.38, 0.26), (1.0 - rd / 9.0) * 0.7)
	var rdist := river_dist(x, z)
	if rdist < 4.5:
		grass = grass.lerp(Color(0.30, 0.27, 0.20), 1.0 - rdist / 4.5)
	var slope := 1.0 - n.y
	if slope > 0.25:
		grass = grass.lerp(Color(0.38, 0.36, 0.33), clampf((slope - 0.25) * 4.0, 0.0, 1.0))
	var dd := Vector2(x, z).distance_to(DESERT)
	if dd < DESERT_R:
		var sand := Color(0.76, 0.64, 0.42).lerp(Color(0.68, 0.55, 0.36), v)
		grass = grass.lerp(sand, clampf((DESERT_R - dd) / 6.0, 0.0, 1.0))
	if Vector2(x, z).distance_to(lake_center) < lake_r + 2.0:
		grass = grass.lerp(Color(0.32, 0.3, 0.22), 0.6)
	if season_autumn > 0.0:
		grass = grass.lerp(Color(0.52, 0.36, 0.14).lerp(Color(0.45, 0.24, 0.10), v), season_autumn * 0.6)
	if season_dry > 0.0:
		grass = grass.lerp(Color(0.48, 0.44, 0.22), season_dry * 0.45)
	var dug := base_heights[_idx(ix, iz)] - heights[_idx(ix, iz)]
	if season_snow > 0.0 and dug <= 0.02 and dd >= DESERT_R - 4.0:
		grass = grass.lerp(Color(0.92, 0.94, 0.97), season_snow * clampf(n.y * 1.6 - 0.6, 0.0, 1.0) * (0.75 + 0.25 * v))
	if dug > 0.02:
		var dirt: Color = LAYERS[layer_index_at(x, z, dug)]["color"]
		if dug > water_table(x, z) - 0.25:
			dirt = MUD_COLOR      # su tablasına yakın: ıslak çamur
		grass = grass.lerp(dirt, clampf(dug * 6.0, 0.0, 1.0))
	elif dug < -0.03:
		grass = grass.lerp(LAYERS[0]["color"].lightened(0.08), clampf(-dug * 5.0, 0.0, 0.9))   # kazı yığını
	return grass


## Tüm arazi parçalarını yeniden boyar (mevsim değişimi, deprem)
func rebuild_all_chunks() -> void:
	for cz in NC:
		for cx in NC:
			_rebuild_chunk(cx, cz)
	height_shape.map_data = heights


## Dışarıdan arazi değişikliği (heyelan): kirli parçaları yeniler
func apply_height_edit(dirty: Dictionary) -> void:
	for k in dirty.keys():
		_rebuild_chunk(k.x, k.y)
	height_shape.map_data = heights
	rebuild_water()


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
	st.generate_tangents()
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
## Dönüş: "ok", "max", "edge", "water"
func dig(p: Vector3, step: float, maxd: float, rad_mul := 1.0) -> String:
	if absf(p.x) > 48 or absf(p.z) > 48:
		return "edge"
	if river_dist(p.x, p.z) < 3.5:
		return "water"
	var cur := hole_depth_at(p.x, p.z)
	var target_depth := minf(cur + step, maxd)
	if target_depth - cur < 0.02:
		return "max"
	var rad := (1.0 + target_depth * 0.75) * rad_mul
	var removed := 0.0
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
				removed += heights[i] - nh
				heights[i] = nh
				for ddz in [-1, 0, 1]:
					for ddx in [-1, 0, 1]:
						dirty[Vector2i(clampi((ix + ddx) / CH, 0, NC - 1), clampi((iz + ddz) / CH, 0, NC - 1))] = true
	last_removed = removed
	_deposit_spoil(gx, gz, rad, removed * SPOIL_BULK, dirty)
	for k in dirty.keys():
		_rebuild_chunk(k.x, k.y)
	height_shape.map_data = heights
	if target_depth > 0.8:
		rebuild_water()
	return "ok"


## Çıkan toprak çukurun kenarına (rad..rad+1.8 halkası) yığılır; hacim korunur (kabarma payıyla).
## Kazılmış hücrelere ve akarsuya dökülmez; hücre başına en fazla 0.7 m.
func _deposit_spoil(gx: float, gz: float, rad: float, vol: float, dirty: Dictionary) -> void:
	if vol <= 0.0:
		return
	var cells := []
	var wsum := 0.0
	var r2 := rad + 1.8
	for iz in range(int(gz - r2) - 1, int(gz + r2) + 2):
		for ix in range(int(gx - r2) - 1, int(gx + r2) + 2):
			if ix < 1 or iz < 1 or ix > N - 1 or iz > N - 1:
				continue
			var d := Vector2(ix - gx, iz - gz).length()
			if d < rad or d > r2:
				continue
			var i := _idx(ix, iz)
			if heights[i] < base_heights[i] - 0.02 or river_dist(ix - HALF, iz - HALF) < 3.5:
				continue
			var w := 1.0 - (d - rad) / 1.8
			cells.append([i, w, ix, iz])
			wsum += w
	if wsum <= 0.0:
		return
	for c in cells:
		var i: int = c[0]
		var add := minf(vol * c[1] / wsum, 0.7 - (heights[i] - base_heights[i]))
		if add <= 0.0:
			continue
		heights[i] += add
		dirty[Vector2i(clampi(c[2] / CH, 0, NC - 1), clampi(c[3] / CH, 0, NC - 1))] = true


## Yığın hacmi (zemin üstü kısım)
func spoil_volume(x: float, z: float, r := 7.0) -> float:
	var v := 0.0
	var gx := x + HALF
	var gz := z + HALF
	for iz in range(int(gz - r), int(gz + r) + 1):
		for ix in range(int(gx - r), int(gx + r) + 1):
			if ix < 0 or iz < 0 or ix > N or iz > N:
				continue
			v += maxf(0.0, heights[_idx(ix, iz)] - base_heights[_idx(ix, iz)])
	return v


func check_found(p: Vector3):
	for t in targets:
		if t["found"]:
			continue
		var hd := Vector2(t["x"] - p.x, t["z"] - p.z).length()
		if hd <= 1.05 and hole_depth_at(t["x"], t["z"]) >= t["depth"] - 0.2:
			return t
	for m in minerals:
		if not m["found"] and Vector2(m["x"] - p.x, m["z"] - p.z).length() <= 1.0 and hole_depth_at(m["x"], m["z"]) >= m["depth"]:
			return m
	# Çukur yeraltı kompleksine ulaştıysa: tavan çöker, oda bulunur
	if not chamber_target["found"]:
		var bottom := Vector3(p.x, height_at(p.x, p.z) - 0.2, p.z)
		for v in voids:
			if v["room"] and v["aabb"].has_point(bottom):
				return chamber_target
	return null


# --- Yeraltı boşlukları (gradyometre bunları görür) ---
func room_floor_y() -> float:
	return base_height_at(RUIN_CENTER.x, RUIN_CENTER.y) - ROOM_FLOOR_DEPTH

func _build_voids() -> void:
	var fy := room_floor_y()
	for v in Underground.VOID_LAYOUT:
		var a: AABB = v["aabb"]
		voids.append({"aabb": AABB(Vector3(RUIN_CENTER.x + a.position.x, fy + a.position.y, RUIN_CENTER.y + a.position.z), a.size),
			"name": v["name"], "room": true})
	var wx := RUIN_CENTER.x - 8.0
	var wz := RUIN_CENTER.y - 5.0
	var wh := base_height_at(wx, wz)
	voids.append({"aabb": AABB(Vector3(wx - 0.6, wh - 4.5, wz - 0.6), Vector3(1.2, 4.4, 1.2)), "name": "Kuyu şaftı", "room": false})
	var kx := 24.0
	var kz := -8.0
	var kh := base_height_at(kx, kz)
	voids.append({"aabb": AABB(Vector3(kx - 1.5, kh - 4.0, kz - 1.0), Vector3(3.0, 1.6, 2.0)), "name": "Doğal boşluk", "room": false})


# --- Hedefler ---
func _place_targets() -> void:
	var rng := RandomNumberGenerator.new()
	# Eski kayıtlar sabit tohumu korur (bulunan id'ler geçerli kalsın); yeni oyunlar rastgele
	rng.seed = WORLD_SEED + 77 if GameState.world_seed == 0 else GameState.world_seed
	var bag := []
	for k in [["civi", 12], ["teneke", 8], ["sikke", 12], ["gumus", 6], ["yuzuk", 5], ["kulce", 3], ["sandik", 4],
			["muhur", 1], ["fibula", 1], ["muska", 1]]:
		for i in k[1]:
			bag.append(k[0])
	var id := 0
	for tname in bag:
		var pos := Vector2.ZERO
		for attempt in 60:
			pos = Vector2(rng.randf_range(-44, 44), rng.randf_range(-44, 44))
			var ok := pos.distance_to(SPAWN) > 3.0 and river_dist(pos.x, pos.y) > 6.0 \
				and pos.distance_to(RUIN_CENTER) > 6.0 and pos.distance_to(CAVE) > 7.0
			for t in targets:
				if pos.distance_to(Vector2(t["x"], t["z"])) < 3.2:
					ok = false
					break
			if ok:
				break
		var td: Dictionary = TYPES[tname]
		targets.append({"id": id, "type": tname, "name": td["name"], "x": pos.x, "z": pos.y,
			"depth": rng.randf_range(td["dmin"], td["dmax"]), "found": GameState.found_ids.has(id)})
		id += 1
	chamber_target = {"id": 999, "type": "oda", "name": TYPES["oda"]["name"],
		"x": RUIN_CENTER.x + 1.0, "z": RUIN_CENTER.y + 0.5, "depth": 2.5, "found": GameState.found_ids.has(999)}
	targets.append(chamber_target)
	var cave_end := CAVE + Vector2(-6.0, 0.5)
	targets.append({"id": 998, "type": "magara", "name": TYPES["magara"]["name"], "x": cave_end.x, "z": cave_end.y,
		"depth": 0.7, "found": GameState.found_ids.has(998)})
	for i in 16:
		var p := Vector2(rng.randf_range(-44, 44), rng.randf_range(-44, 44))
		minerals.append({"id": 2000 + i, "type": "mineral", "name": "Mineralli toprak", "x": p.x, "z": p.y,
			"depth": rng.randf_range(0.15, 0.35), "strength": rng.randf_range(0.45, 0.85),
			"found": GameState.found_ids.has(2000 + i)})
	# Faz 3: kurgusal uygarlık eserleri (ayrı tohum: eski kayıtların hedefleri değişmez)
	var r2 := RandomNumberGenerator.new()
	r2.seed = (WORLD_SEED if GameState.world_seed == 0 else GameState.world_seed) + 3301
	for i in 24:
		var pos := _free_spot(r2)
		var td: Dictionary = TYPES["eser"]
		targets.append({"id": 3000 + i, "type": "eser", "name": td["name"], "x": pos.x, "z": pos.y,
			"depth": r2.randf_range(td["dmin"], td["dmax"]), "found": GameState.found_ids.has(3000 + i)})
	# Efsanevi hazine: tapınak ya da köy çevresinde, harita alınınca işaretlenir
	var lc: Vector2 = [TEMPLE, VILLAGE][r2.randi() % 2] + Vector2(r2.randf_range(-6, 6), r2.randf_range(-6, 6))
	targets.append({"id": 997, "type": "efsane", "name": TYPES["efsane"]["name"], "x": lc.x, "z": lc.y,
		"depth": 1.2, "found": GameState.found_ids.has(997)})
	for t in targets:
		if GameState.rival_taken.has(int(t["id"])):
			t["found"] = true


func _free_spot(rng: RandomNumberGenerator) -> Vector2:
	var pos := Vector2.ZERO
	for attempt in 80:
		pos = Vector2(rng.randf_range(-46, 46), rng.randf_range(-46, 46))
		var ok := pos.distance_to(SPAWN) > 4.0 and river_dist(pos.x, pos.y) > 6.0 \
			and pos.distance_to(RUIN_CENTER) > 6.0 and pos.distance_to(CAVE) > 7.0 and pos.distance_to(lake_center) > lake_r + 2.0
		for t in targets + minerals:
			if pos.distance_to(Vector2(t["x"], t["z"])) < 3.0:
				ok = false
				break
		if ok:
			break
	return pos


func target_pos(t: Dictionary) -> Vector3:
	return Vector3(t["x"], base_height_at(t["x"], t["z"]) - t["depth"], t["z"])


## Dedektör bobini sinyali. Dönüş: {"s": 0..1, "t": hedef/mineral veya null}
func signal_at(p: Vector3, rng_range: float, mineral_rej := 0.3) -> Dictionary:
	var best := 0.0
	var bt = null
	for t in targets:
		if t["found"] or absf(t["x"] - p.x) > 6.0 or absf(t["z"] - p.z) > 6.0:
			continue
		var d := p.distance_to(target_pos(t))
		var r: float = rng_range * TYPES[t["type"]]["mass"]
		var s := 1.0 / (1.0 + pow(d / r, 4.0))
		if s > best:
			best = s
			bt = t
	for m in minerals:
		if m["found"] or absf(m["x"] - p.x) > 3.0 or absf(m["z"] - p.z) > 3.0:
			continue
		var d := p.distance_to(target_pos(m))
		var s: float = m["strength"] * (1.0 - mineral_rej) / (1.0 + pow(d / 0.9, 4.0))
		if s > best:
			best = s
			bt = m
	best += maxf(0.0, mineral.get_noise_2d(p.x, p.z)) * 0.05 * (1.0 - mineral_rej)
	return {"s": clampf(best, 0.0, 1.0), "t": bt}


## Gradyometre hacim değeri: metal → pozitif, boşluk → negatif (−1..1)
func volume_value(p: Vector3) -> float:
	var metal := 0.0
	for t in targets:
		if t["found"] or absf(t["x"] - p.x) > 4.0 or absf(t["z"] - p.z) > 4.0:
			continue
		var d := p.distance_to(target_pos(t))
		var r: float = 0.35 + 0.3 * TYPES[t["type"]]["mass"]
		metal = maxf(metal, 1.0 / (1.0 + pow(d / r, 3.0)))
	var vd := 0.0
	for v in voids:
		var a: AABB = v["aabb"]
		var q := p.clamp(a.position, a.end)
		vd = maxf(vd, exp(-p.distance_to(q) * 2.2))
	var mn := maxf(0.0, mineral.get_noise_3d(p.x, p.y * 2.0, p.z)) * 0.12
	# Mineralli toprak: sığ, geniş ve yumuşak (metal kadar keskin değil) pozitif anomali
	for m in minerals:
		if m["found"] or absf(m["x"] - p.x) > 4.0 or absf(m["z"] - p.z) > 4.0:
			continue
		var dh := Vector2(m["x"] - p.x, m["z"] - p.z).length()
		var dz := maxf(0.0, (base_height_at(m["x"], m["z"]) - p.y) - 0.3)
		mn += float(m["strength"]) * 0.45 * exp(-pow(dh / 1.6, 2.0)) * exp(-dz * 1.6)
	return clampf(metal - vd * 0.9 + mn, -1.0, 1.0)


# --- Bitki örtüsü (bölgesel LOD + rüzgâr) ---
func _clear_of_features(p: Vector2) -> bool:
	if p.distance_to(VILLAGE) < 10.0 or p.distance_to(TEMPLE) < 8.0 or p.distance_to(lake_center) < lake_r + 1.5 \
			or p.distance_to(DESERT) < DESERT_R - 2.0:
		return false
	return p.distance_to(RUIN_CENTER) > 11.0 and p.distance_to(SPAWN) > 4.0 and p.distance_to(CAVE) > 11.0 \
		and p.distance_to(HUT) > 8.0 and river_dist(p.x, p.y) > 4.0


func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WORLD_SEED + 5
	var trees := []
	var guard := 0
	while trees.size() < 220 and guard < 5000:
		guard += 1
		var p := Vector2(rng.randf_range(-58, 58), rng.randf_range(-58, 58))
		if _clear_of_features(p):
			trees.append([p, rng.randf_range(0.8, 1.35), rng.randf(), rng.randf() * TAU])
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 5.0
	trunk_mesh.radial_segments = 7
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.9
	cone.height = 3.2
	cone.radial_segments = 9
	cone.rings = 2
	var far_cone := CylinderMesh.new()
	far_cone.top_radius = 0.0
	far_cone.bottom_radius = 2.0
	far_cone.height = 6.0
	far_cone.radial_segments = 5
	far_cone.rings = 1
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.30, 0.21, 0.14)
	bark.roughness = 0.95
	var regions := {}
	for t in trees:
		var key := Vector2i(clampi(int((t[0].x + 64.0) / 32.0), 0, 3), clampi(int((t[0].y + 64.0) / 32.0), 0, 3))
		if not regions.has(key):
			regions[key] = []
		regions[key].append(t)
	var body := StaticBody3D.new()
	add_child(body)
	for key in regions.keys():
		var list: Array = regions[key]
		var tm := _multimesh(trunk_mesh, list.size(), bark)
		var near := _multimesh(cone, list.size() * 3, foliage_mat)
		var far := _multimesh(far_cone, list.size(), foliage_mat)
		for i in list.size():
			var p: Vector2 = list[i][0]
			var sc: float = list[i][1]
			var y := height_at(p.x, p.y)
			var b := Basis().rotated(Vector3.UP, list[i][3]).scaled(Vector3(sc, sc, sc))
			tm.multimesh.set_instance_transform(i, Transform3D(b, Vector3(p.x, y + 2.4 * sc, p.y)))
			var green := Color(0.10, 0.25, 0.10).lerp(Color(0.18, 0.33, 0.12), list[i][2])
			for k in 3:
				var ks := sc * (1.0 - k * 0.22)
				var fb := Basis().rotated(Vector3.UP, list[i][3] + k).scaled(Vector3(ks, ks, ks))
				near.multimesh.set_instance_transform(i * 3 + k, Transform3D(fb, Vector3(p.x, y + (3.0 + k * 1.5) * sc, p.y)))
				near.multimesh.set_instance_color(i * 3 + k, green.lightened(k * 0.06))
			far.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(sc, sc, sc)), Vector3(p.x, y + 4.6 * sc, p.y)))
			far.multimesh.set_instance_color(i, green.lightened(0.04))
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.3 * sc
			cyl.height = 4.0
			cs.shape = cyl
			cs.position = Vector3(p.x, y + 2.0, p.y)
			body.add_child(cs)
		near.visibility_range_end_margin = 4.0
		far.visibility_range_begin_margin = 4.0
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tree_lod.append([near, far, tm])
	set_view_distance(view_distance)
	var bush := SphereMesh.new()
	bush.radius = 0.6
	bush.height = 0.9
	bush.radial_segments = 8
	bush.rings = 4
	var bm := _multimesh(bush, 180, foliage_mat)
	bm.visibility_range_end = 60.0
	bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 180:
		var p := Vector2(rng.randf_range(-56, 56), rng.randf_range(-56, 56))
		var s := rng.randf_range(0.6, 1.4)
		bm.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s * 0.8, s)), Vector3(p.x, height_at(p.x, p.y) + 0.2, p.y)))
		bm.multimesh.set_instance_color(i, Color(0.16, 0.30, 0.10).lerp(Color(0.25, 0.36, 0.12), rng.randf()))
	var blade := PrismMesh.new()
	blade.size = Vector3(0.12, 0.5, 0.02)
	var gm := _multimesh(blade, 2500, foliage_mat)
	gm.visibility_range_end = 30.0
	gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 2500:
		var p := Vector2(rng.randf_range(-50, 50), rng.randf_range(-50, 50))
		if river_dist(p.x, p.y) < 3.0:
			p.y += 8.0
		var s := rng.randf_range(0.6, 1.4)
		var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		gm.multimesh.set_instance_transform(i, Transform3D(b, Vector3(p.x, height_at(p.x, p.y) + 0.2 * s, p.y)))
		gm.multimesh.set_instance_color(i, Color(0.22, 0.38, 0.12).lerp(Color(0.38, 0.45, 0.16), rng.randf()))


func _multimesh(m: Mesh, count: int, material: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = m
	mm.instance_count = count
	for i in count:
		mm.set_instance_color(i, Color.WHITE)
	if material is StandardMaterial3D:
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
	var rmat := stone_mat(Color(0.45, 0.44, 0.42))
	rmat.uv1_scale = Vector3(0.3, 0.3, 0.3)
	var body := StaticBody3D.new()
	add_child(body)
	var i := 0
	var guard := 0
	while i < 55 and guard < 2000:
		guard += 1
		var p := Vector2(rng.randf_range(-56, 56), rng.randf_range(-56, 56))
		if not _clear_of_features(p):
			continue
		i += 1
		_rock(body, rock, rmat, p, Vector3(rng.randf_range(0.5, 2.2), rng.randf_range(0.4, 1.3), rng.randf_range(0.5, 2.0)), rng.randf() * TAU)
	# Kayalık sırtı (kuzeydoğu)
	for k in 14:
		var p := Vector2(34.0 + k * 1.6, -40.0 + sin(k * 0.7) * 3.0)
		_rock(body, rock, rmat, p, Vector3(rng.randf_range(2.0, 3.5), rng.randf_range(2.0, 4.0), rng.randf_range(2.0, 3.0)), rng.randf() * TAU)


func _rock(body: StaticBody3D, rock: Mesh, rmat: Material, p: Vector2, s: Vector3, rot: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = rock
	mi.material_override = rmat
	mi.transform = Transform3D(Basis().rotated(Vector3.UP, rot).scaled(s), Vector3(p.x, height_at(p.x, p.y) + s.y * 0.15, p.y))
	mi.visibility_range_end = 110.0
	add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = minf(s.x, s.z) * 0.45
	cs.shape = sh
	cs.position = mi.position
	body.add_child(cs)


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


func add_occluder(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var oi := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = size
	oi.occluder = bo
	oi.position = pos
	parent.add_child(oi)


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
	for side in 4:
		for k in 9:
			var t := -hw + k * 1.0 + 0.5
			if side == 0 and (k == 4 or k == 5):
				continue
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
	var beam := add_box(root, c + Vector3(-1.5, 0.25, 1.0), Vector3(5.0, 0.3, 0.3), wood, true, 0.5)
	beam.rotation.z = 0.12
	add_box(root, c + Vector3(2.0, 0.15, -2.0), Vector3(3.5, 0.25, 0.25), wood, true, -0.9)
	for i in 10:
		var p := Vector3(rng.randf_range(-6, 6), 0.15, rng.randf_range(-6, 6))
		var s := rng.randf_range(0.25, 0.6)
		add_box(root, c + p, Vector3(s, s * 0.7, s * 1.2), stone2, false, rng.randf() * TAU)
	var well := Node3D.new()
	well.position = Vector3(RUIN_CENTER.x - 8.0, height_at(RUIN_CENTER.x - 8.0, RUIN_CENTER.y - 5.0), RUIN_CENTER.y - 5.0)
	root.add_child(well)
	for i in 10:
		var a := TAU * i / 10.0
		add_box(well, Vector3(cos(a) * 1.0, 0.45, sin(a) * 1.0), Vector3(0.6, 0.9, 0.35), stone, true, -a)
	add_box(well, Vector3(-1.1, 1.3, 0), Vector3(0.15, 2.6, 0.15), wood, false)
	add_box(well, Vector3(1.1, 1.3, 0), Vector3(0.15, 2.6, 0.15), wood, false)
	add_box(well, Vector3(0, 2.5, 0), Vector3(2.4, 0.15, 0.15), wood, false)
	add_box(well, Vector3(0, 0.05, 0), Vector3(1.4, 0.05, 1.4), mat(Color(0.02, 0.02, 0.03)), false, 0.3)


func _build_hut() -> void:
	var root := Node3D.new()
	root.name = "Hut"
	add_child(root)
	root.position = Vector3(HUT.x, height_at(HUT.x, HUT.y), HUT.y)
	root.rotation.y = 0.4
	var wood := mat(Color(0.32, 0.23, 0.15), 0.92)
	var dark := mat(Color(0.2, 0.15, 0.1), 0.95)
	for i in 8:
		if i == 3 or i == 4:
			continue
		add_box(root, Vector3(-2.0 + i * 0.55, 1.1, -2.0), Vector3(0.5, 2.2, 0.12), wood)
		if i != 6:
			add_box(root, Vector3(-2.0 + i * 0.55, 1.0, 2.0), Vector3(0.5, 2.0, 0.12), wood)
	add_box(root, Vector3(-2.2, 1.1, 0), Vector3(0.12, 2.2, 4.0), dark)
	add_box(root, Vector3(2.2, 0.7, 0), Vector3(0.12, 1.4, 4.0), dark)
	var roof := add_box(root, Vector3(-0.6, 1.6, 0), Vector3(3.4, 0.1, 4.6), wood, true)
	roof.rotation.z = 0.45
	var cart := Node3D.new()
	cart.position = Vector3(4.0, 0, 2.5)
	cart.rotation.y = 1.0
	root.add_child(cart)
	add_box(cart, Vector3(0, 0.7, 0), Vector3(2.2, 0.15, 1.2), wood)
	add_box(cart, Vector3(0, 0.95, 0.6), Vector3(2.2, 0.4, 0.08), wood, false)
	add_box(cart, Vector3(0, 0.95, -0.6), Vector3(2.2, 0.4, 0.08), wood, false)
	for sx in [-0.7, 0.7]:
		var w := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.45
		cm.bottom_radius = 0.45
		cm.height = 0.08
		w.mesh = cm
		w.material_override = dark
		w.position = Vector3(sx, 0.45, 0.68)
		w.rotation.x = PI / 2
		cart.add_child(w)
	var stone := stone_mat(Color(0.38, 0.36, 0.33))
	var rng := RandomNumberGenerator.new()
	rng.seed = WORLD_SEED + 21
	for i in 12:
		add_box(root, Vector3(-6.0 + i * 1.0, 0.35, 5.5), Vector3(0.9, 0.7, 0.5), stone, true, rng.randf_range(-0.1, 0.1))


func _build_cave() -> void:
	var root := Node3D.new()
	root.name = "Cave"
	add_child(root)
	root.position = Vector3(CAVE.x, height_at(CAVE.x, CAVE.y), CAVE.y)
	var rock := stone_mat(Color(0.33, 0.31, 0.29))
	rock.uv1_scale = Vector3(0.35, 0.35, 0.35)
	var rng := RandomNumberGenerator.new()
	rng.seed = WORLD_SEED + 31
	# Koridor -x yönünde: genişlik ~3.4, yükseklik ~3, uzunluk 9
	for i in 9:
		var x := -i * 1.0 - 0.5
		var hy := rng.randf_range(2.8, 3.3)
		add_box(root, Vector3(x, hy * 0.5, -2.2 - rng.randf() * 0.3), Vector3(1.1, hy, 1.4), rock)
		add_box(root, Vector3(x, hy * 0.5, 2.2 + rng.randf() * 0.3), Vector3(1.1, hy, 1.4), rock)
		add_box(root, Vector3(x, hy + 0.5, 0), Vector3(1.15, 1.0, 5.8), rock)
		if i > 1 and rng.randf() < 0.6:
			var st := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.18
			cm.bottom_radius = 0.0
			cm.height = rng.randf_range(0.4, 1.0)
			st.mesh = cm
			st.material_override = rock
			st.position = Vector3(x, hy - cm.height * 0.5, rng.randf_range(-1.0, 1.0))
			root.add_child(st)
	cave_end_wall = add_box(root, Vector3(-9.5, 1.6, 0), Vector3(1.2, 3.6, 5.8), rock)
	add_box(root, Vector3(0.3, 3.8, 0), Vector3(1.6, 1.6, 6.4), rock)
	add_occluder(root, Vector3(-4.5, 3.6, 0), Vector3(9.0, 0.5, 5.0))
	var cr := StandardMaterial3D.new()
	cr.albedo_color = Color(0.4, 0.8, 1.0)
	cr.emission_enabled = true
	cr.emission = Color(0.2, 0.6, 1.0)
	cr.emission_energy_multiplier = 2.0
	cr.roughness = 0.1
	for p in [Vector3(-5, 0.3, -1.3), Vector3(-7, 0.4, 1.2), Vector3(-8.5, 0.3, -0.9)]:
		var m := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.25, 0.7, 0.25)
		m.mesh = pm
		m.material_override = cr
		m.position = p
		m.rotation.z = rng.randf_range(-0.4, 0.4)
		root.add_child(m)
		var l := OmniLight3D.new()
		l.light_color = Color(0.4, 0.7, 1.0)
		l.light_energy = 0.9
		l.omni_range = 3.5
		l.position = p + Vector3(0, 0.5, 0)
		root.add_child(l)


func _build_river() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for x in range(-64, 65):
		var cz := river_z(x)
		var wy := base_height_at(x, cz) + 0.75
		for side in [-3.6, 3.6]:
			st.set_uv(Vector2(x * 0.5, (side + 3.6) / 7.2))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(x, wy, cz + side))
		count += 1
	for i in count - 1:
		var a := i * 2
		st.add_index(a)
		st.add_index(a + 2)
		st.add_index(a + 1)
		st.add_index(a + 1)
		st.add_index(a + 2)
		st.add_index(a + 3)
	var mi := MeshInstance3D.new()
	mi.name = "River"
	mi.mesh = st.commit()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float flow = 0.35;
void fragment() {
	vec2 uv1 = UV * vec2(0.7, 1.0) + vec2(TIME * flow, 0.0);
	vec2 uv2 = UV * vec2(1.1, 1.6) + vec2(TIME * flow * 0.6, TIME * 0.03);
	float n1 = texture(noise_tex, uv1).r;
	float n2 = texture(noise_tex, uv2).r;
	float n = n1 * n2;
	ALBEDO = mix(vec3(0.03, 0.13, 0.16), vec3(0.22, 0.36, 0.40), n);
	ROUGHNESS = 0.06;
	METALLIC = 0.15;
	SPECULAR = 0.7;
	NORMAL_MAP = normalize(vec3(n1 - 0.5, n2 - 0.5, 1.6)) * 0.5 + 0.5;
	float edge = smoothstep(0.0, 0.12, UV.y) * smoothstep(1.0, 0.88, UV.y);
	ALPHA = 0.82 * edge + 0.05;
}
"""
	water_mat = ShaderMaterial.new()
	water_mat.shader = sh
	var nt := NoiseTexture2D.new()
	var nn := FastNoiseLite.new()
	nn.frequency = 0.05
	nt.noise = nn
	nt.seamless = true
	water_mat.set_shader_parameter("noise_tex", nt)
	mi.material_override = water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Kütük köprü
	var bx := 4.0
	var bz := river_z(bx)
	var by := maxf(base_height_at(bx, bz - 5.5), base_height_at(bx, bz + 5.5))
	add_box(self, Vector3(bx, by + 0.1, bz), Vector3(1.6, 0.2, 11.0), mat(Color(0.3, 0.21, 0.13)))


## Mini harita için üstten görünüş görüntüsü (128x128)
# --- Faz 3 biyomları: göl, çöl, terk edilmiş köy, antik tapınak ---
## Doğal bir çukuru göl yapar (arazi değiştirilmez: eski kayıtların kazı haritası korunur)
func _find_lake() -> void:
	var best := 1e9
	for iz in range(12, N - 12, 2):
		for ix in range(12, N - 12, 2):
			var x := float(ix - HALF)
			var z := float(iz - HALF)
			var p := Vector2(x, z)
			if river_dist(x, z) < 14.0 or p.distance_to(SPAWN) < 14.0 or p.distance_to(RUIN_CENTER) < 16.0 \
					or p.distance_to(CAVE) < 14.0 or p.distance_to(HUT) < 12.0 or p.distance_to(VILLAGE) < 16.0 \
					or p.distance_to(TEMPLE) < 14.0 or p.distance_to(DESERT) < DESERT_R + 4.0 or absf(x) > 46 or absf(z) > 46:
				continue
			var h := base_heights[_idx(ix, iz)]
			# çevresine göre en çukur nokta
			var rim := 0.0
			for a in 8:
				var q := p + Vector2(cos(a * TAU / 8.0), sin(a * TAU / 8.0)) * 7.0
				rim += base_height_at(q.x, q.y)
			var score := h - rim / 8.0
			if score < best:
				best = score
				lake_center = p
	var hc := base_height_at(lake_center.x, lake_center.y)
	lake_r = 3.0
	for r in range(3, 9):
		var mn := 1e9
		for a in 12:
			var q := lake_center + Vector2(cos(a * TAU / 12.0), sin(a * TAU / 12.0)) * r
			mn = minf(mn, base_height_at(q.x, q.y))
		if mn < hc + 0.9:
			break
		lake_r = r
	lake_y = hc + 0.55


## Liman tabelası: göl kıyısında, deniz bölgesine geçiş
func harbor_pos() -> Vector3:
	var p := lake_center + Vector2(lake_r + 2.5, 0.0)
	return Vector3(p.x, base_height_at(p.x, p.y), p.y)


func in_lake(x: float, z: float) -> bool:
	return Vector2(x, z).distance_to(lake_center) < lake_r - 0.5


func _build_biomes() -> void:
	# Göl yüzeyi (nehirle aynı su materyali: yansıma + akış)
	var lm := MeshInstance3D.new()
	lm.name = "Lake"
	var cm := CylinderMesh.new()
	cm.top_radius = lake_r + 0.6
	cm.bottom_radius = lake_r + 0.6
	cm.height = 0.02
	cm.radial_segments = 32
	lm.mesh = cm
	lm.material_override = water_mat
	lm.position = Vector3(lake_center.x, lake_y, lake_center.y)
	add_child(lm)
	var rng := RandomNumberGenerator.new()
	rng.seed = WORLD_SEED + 909
	# Çöl: kaktüsler ve kum taşları
	var desert := Node3D.new()
	desert.name = "Desert"
	add_child(desert)
	var cactus_m := mat(Color(0.25, 0.45, 0.2), 0.8)
	var sand_rock := mat(Color(0.7, 0.55, 0.38), 0.95)
	for i in 26:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * (DESERT_R - 3.0)
		var p := DESERT + Vector2(cos(a), sin(a)) * r
		if absf(p.x) > 58 or absf(p.y) > 58:
			continue
		var y := base_height_at(p.x, p.y)
		if i % 3 == 0:
			add_box(desert, Vector3(p.x, y + 0.4, p.y), Vector3(1.4, 0.9, 1.1), sand_rock, true, rng.randf() * PI)
			continue
		var c := Node3D.new()
		c.position = Vector3(p.x, y, p.y)
		desert.add_child(c)
		var h := rng.randf_range(1.6, 3.0)
		var trunk := CapsuleMesh.new()
		trunk.radius = 0.22
		trunk.height = h
		var tm := MeshInstance3D.new()
		tm.mesh = trunk
		tm.material_override = cactus_m
		tm.position.y = h * 0.5
		c.add_child(tm)
		for side in [-1, 1]:
			if rng.randf() < 0.7:
				var arm := CapsuleMesh.new()
				arm.radius = 0.15
				arm.height = 0.9
				var am := MeshInstance3D.new()
				am.mesh = arm
				am.material_override = cactus_m
				am.position = Vector3(side * 0.42, h * 0.6, 0)
				c.add_child(am)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.3
		sh.height = h
		cs.shape = sh
		cs.position.y = h * 0.5
		body.add_child(cs)
		c.add_child(body)
	# Terk edilmiş köy: yıkık evler, çatısız duvarlar, kuyu
	var village := Node3D.new()
	village.name = "Village"
	add_child(village)
	var wall := stone_mat(Color(0.55, 0.5, 0.44))
	var wood := mat(Color(0.32, 0.22, 0.13), 0.9)
	var houses := [Vector2(-5, -4), Vector2(4, -5), Vector2(-4, 5), Vector2(5, 4)]
	for hi in houses.size():
		var hc: Vector2 = VILLAGE + houses[hi]
		var y := base_height_at(hc.x, hc.y)
		var house := Node3D.new()
		house.position = Vector3(hc.x, y, hc.y)
		house.rotation.y = rng.randf_range(-0.3, 0.3)
		village.add_child(house)
		var hw := rng.randf_range(1.6, 2.6)
		add_box(house, Vector3(0, hw * 0.5, -2.0), Vector3(4.2, hw, 0.3), wall)
		add_box(house, Vector3(-2.0, hw * 0.4, 0), Vector3(0.3, hw * 0.8, 4.0), wall)
		add_box(house, Vector3(2.0, hw * 0.3, 0.6), Vector3(0.3, hw * 0.6, 2.8), wall)
		add_box(house, Vector3(-1.0, hw * 0.25, 2.0), Vector3(2.0, hw * 0.5, 0.3), wall)
		add_box(house, Vector3(0.5, hw + 0.05, -1.0), Vector3(3.6, 0.12, 0.2), wood, false, 0.3)
		if hi == 0:
			add_occluder(house, Vector3(0, hw * 0.5, -2.0), Vector3(4.0, hw, 0.3))
	add_box(village, Vector3(VILLAGE.x, base_height_at(VILLAGE.x, VILLAGE.y) + 0.4, VILLAGE.y), Vector3(1.6, 0.8, 1.6), wall)
	var sign_l := Label3D.new()
	sign_l.text = "Terk Edilmiş Köy"
	sign_l.font_size = 48
	sign_l.pixel_size = 0.006
	sign_l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_l.outline_size = 8
	sign_l.position = Vector3(VILLAGE.x, base_height_at(VILLAGE.x, VILLAGE.y) + 2.6, VILLAGE.y)
	sign_l.visibility_range_end = 30.0
	village.add_child(sign_l)
	# Antik tapınak: basamaklı kaide, sütunlar, alınlık
	var temple := Node3D.new()
	temple.name = "Temple"
	var ty := base_height_at(TEMPLE.x, TEMPLE.y)
	temple.position = Vector3(TEMPLE.x, ty, TEMPLE.y)
	add_child(temple)
	var marble := stone_mat(Color(0.78, 0.75, 0.68))
	for i in 3:
		add_box(temple, Vector3(0, 0.15 + i * 0.3, 0), Vector3(9.0 - i * 0.8, 0.3, 7.0 - i * 0.8), marble)
	for i in 5:
		for side in [-1, 1]:
			var col_h := 3.4 if (i + (1 if side > 0 else 0)) % 3 != 0 else rng.randf_range(1.0, 2.0)   # bazıları yıkık
			var col := MeshInstance3D.new()
			var cy := CylinderMesh.new()
			cy.top_radius = 0.28
			cy.bottom_radius = 0.33
			cy.height = col_h
			cy.radial_segments = 10
			col.mesh = cy
			col.material_override = marble
			col.position = Vector3(-3.2 + i * 1.6, 0.9 + col_h * 0.5, side * 2.3)
			temple.add_child(col)
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new()
			sh.radius = 0.33
			sh.height = col_h
			cs.shape = sh
			body.add_child(cs)
			col.add_child(body)
	add_box(temple, Vector3(-1.6, 4.5, 0), Vector3(5.2, 0.45, 5.4), marble, false)
	var tl := Label3D.new()
	tl.text = "Antik Tapınak"
	tl.font_size = 48
	tl.pixel_size = 0.006
	tl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tl.outline_size = 8
	tl.position = Vector3(0, 5.6, 0)
	tl.visibility_range_end = 35.0
	temple.add_child(tl)


func _build_map_image() -> void:
	map_image = Image.create(N, N, false, Image.FORMAT_RGB8)
	for iz in N:
		for ix in N:
			var x := float(ix - HALF)
			var z := float(iz - HALF)
			var h := base_heights[_idx(ix, iz)]
			var c := Color(0.2, 0.33, 0.14).lerp(Color(0.5, 0.5, 0.42), clampf((h + 4.0) / 16.0, 0.0, 1.0))
			if river_dist(x, z) < 3.2:
				c = Color(0.15, 0.35, 0.55)
			if Vector2(x, z).distance_to(RUIN_CENTER) < 5.0 or Vector2(x, z).distance_to(HUT) < 3.0:
				c = Color(0.55, 0.5, 0.42)
			if Vector2(x, z).distance_to(CAVE + Vector2(-4, 0)) < 4.0:
				c = Color(0.3, 0.3, 0.32)
			if Vector2(x, z).distance_to(DESERT) < DESERT_R:
				c = c.lerp(Color(0.8, 0.68, 0.45), 0.7)
			if Vector2(x, z).distance_to(lake_center) < lake_r:
				c = Color(0.15, 0.38, 0.6)
			if Vector2(x, z).distance_to(VILLAGE) < 7.0 or Vector2(x, z).distance_to(TEMPLE) < 5.0:
				c = Color(0.6, 0.52, 0.4)
			map_image.set_pixel(ix, iz, c)


func build_entrance() -> void:
	if entrance_node != null:
		return
	var t: Dictionary = chamber_target
	entrance_node = Node3D.new()
	entrance_node.name = "Entrance"
	entrance_node.position = Vector3(t["x"], height_at(t["x"], t["z"]), t["z"])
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


func _build_harbor() -> void:
	var h := harbor_pos()
	var wood := mat(Color(0.42, 0.3, 0.18), 0.85)
	add_box(self, h + Vector3(0, 1.0, 0), Vector3(0.18, 2.0, 0.18), wood, true)
	add_box(self, h + Vector3(0, 2.0, 0), Vector3(1.6, 0.7, 0.1), mat(Color(0.1, 0.3, 0.6), 0.6), false)
	add_box(self, h + Vector3(0, 2.0, 0.06), Vector3(1.2, 0.12, 0.02), mat(Color(0.95, 0.95, 0.9), 0.6), false)
