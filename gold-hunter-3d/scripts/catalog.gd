class_name Catalog
extends RefCounted
## Kurgusal hazine kataloğu: 6 kurgusal uygarlık × 8 eşya türü × 4 malzeme = 192 koleksiyon eşyası
## + eski (Faz 1-2) koleksiyon eşyaları. Malzeme nadirliği belirler: Normal / Nadir / Epik / Efsanevi.

const CULTURES := ["Kayıp Vadi", "Bakır Krallığı", "Gölge Tapınağı", "Rüzgâr Göçebeleri", "Kızıl Kale", "Yıldız Rahipleri"]
const OBJECTS := [["Sikkesi", 40], ["Yüzüğü", 70], ["Bileziği", 90], ["Kolyesi", 120],
	["Mührü", 110], ["Kadehi", 160], ["Heykelciği", 220], ["Tacı", 320]]
const MATERIALS := [["Bronz", 1.0, 0], ["Gümüş", 2.2, 1], ["Altın", 4.5, 2], ["Mücevherli", 9.0, 3]]
const RARITY := ["Normal", "Nadir", "Epik", "Efsanevi"]
const RARITY_COLORS := [Color(0.85, 0.85, 0.85), Color(0.35, 0.65, 1.0), Color(0.75, 0.4, 1.0), Color(1.0, 0.65, 0.15)]
## Uygarlık seti ödülleri: 8 farklı eşya türü → küçük ödül; 32 eşyanın tamamı → büyük ödül
const SET_SMALL := {"money": 1500, "xp": 400}
const SET_FULL := {"money": 12000, "xp": 3000}

static var _all: Array = []


static func all_items() -> Array:
	if _all.is_empty():
		for ci in CULTURES.size():
			for oi in OBJECTS.size():
				for mi in MATERIALS.size():
					_all.append(make(ci, oi, mi))
	return _all


static func make(ci: int, oi: int, mi: int) -> Dictionary:
	var m: Array = MATERIALS[mi]
	var o: Array = OBJECTS[oi]
	return {"name": "%s %s %s" % [CULTURES[ci], m[0], o[0]], "value": int(o[1] * m[1]), "rarity": m[2],
		"culture": ci, "obj": oi, "mat": mi}


static func find(item_name: String) -> Dictionary:
	for it in all_items():
		if it["name"] == item_name:
			return it
	return {}


## Değere göre nadirlik (eski kayıtlardaki eşyalar için)
static func rarity_for_value(v: int) -> int:
	if v >= 1500: return 3
	if v >= 500: return 2
	if v >= 150: return 1
	return 0


static func rarity_of(item: Dictionary) -> int:
	if item.has("rarity"):
		return int(item["rarity"])
	var c := find(str(item.get("name", "")))
	return int(c["rarity"]) if not c.is_empty() else rarity_for_value(int(item.get("value", 0)))


## Nadirlik zarı: luck 0..1 (cihaz/beceri/sandık türü). Efsanevi çok nadir.
static func roll(rng: RandomNumberGenerator, luck := 0.0, min_rarity := 0) -> Dictionary:
	var r := rng.randf() * (1.0 - luck * 0.5)
	var rar := 0
	if r < 0.02: rar = 3
	elif r < 0.12: rar = 2
	elif r < 0.38: rar = 1
	rar = maxi(rar, min_rarity)
	var ci := rng.randi() % CULTURES.size()
	var oi := rng.randi() % OBJECTS.size()
	return make(ci, oi, rar)


static func culture_progress(collection: Array, ci: int) -> Dictionary:
	var objs := {}
	var total := 0
	for it in all_items():
		if it["culture"] == ci and collection.has(it["name"]):
			objs[it["obj"]] = true
			total += 1
	return {"objects": objs.size(), "total": total}


## 3D inceleme / sinematik için prosedürel model
static func build_mesh(item: Dictionary) -> Node3D:
	var root := Node3D.new()
	var mi := int(item.get("mat", 2))
	var oi := int(item.get("obj", 0))
	var base_col: Color = [Color(0.8, 0.5, 0.25), Color(0.88, 0.88, 0.93), Color(1.0, 0.78, 0.28), Color(1.0, 0.8, 0.3)][mi]
	var metal := StandardMaterial3D.new()
	metal.albedo_color = base_col
	metal.metallic = 1.0
	metal.roughness = [0.45, 0.22, 0.12, 0.1][mi]
	metal.metallic_specular = 0.9
	var gem := StandardMaterial3D.new()
	gem.albedo_color = [Color(0.9, 0.1, 0.2), Color(0.1, 0.8, 0.35), Color(0.2, 0.4, 1.0)][oi % 3]
	gem.metallic = 0.3
	gem.roughness = 0.05
	gem.emission_enabled = true
	gem.emission = gem.albedo_color * 0.35
	var add := func(m: Mesh, mat: Material, p := Vector3.ZERO, r := Vector3.ZERO, s := Vector3.ONE) -> void:
		var n := MeshInstance3D.new()
		n.mesh = m
		n.material_override = mat
		n.position = p
		n.rotation = r
		n.scale = s
		root.add_child(n)
	match oi:
		0:  # sikke
			var c := CylinderMesh.new(); c.top_radius = 0.5; c.bottom_radius = 0.5; c.height = 0.08; c.radial_segments = 32
			add.call(c, metal, Vector3.ZERO, Vector3(PI / 2, 0, 0))
			var c2 := CylinderMesh.new(); c2.top_radius = 0.3; c2.bottom_radius = 0.3; c2.height = 0.1; c2.radial_segments = 6
			add.call(c2, metal, Vector3(0, 0, 0.01), Vector3(PI / 2, 0, 0))
		1, 2:  # yüzük, bilezik
			var t := TorusMesh.new(); t.inner_radius = 0.35 if oi == 1 else 0.45; t.outer_radius = 0.45 if oi == 1 else 0.6
			add.call(t, metal, Vector3.ZERO, Vector3(PI / 2, 0, 0))
			if mi == 3 or oi == 1:
				var g := SphereMesh.new(); g.radius = 0.12; g.height = 0.24
				add.call(g, gem, Vector3(0, 0.45 if oi == 1 else 0.6, 0))
		3:  # kolye
			var t := TorusMesh.new(); t.inner_radius = 0.55; t.outer_radius = 0.6
			add.call(t, metal, Vector3(0, 0.2, 0), Vector3(PI / 2, 0, 0), Vector3(1, 1, 0.5))
			var p := PrismMesh.new(); p.size = Vector3(0.35, 0.4, 0.08)
			add.call(p, metal, Vector3(0, -0.45, 0), Vector3(0, 0, PI))
			var g := SphereMesh.new(); g.radius = 0.1; g.height = 0.2
			add.call(g, gem, Vector3(0, -0.4, 0.05))
		4:  # mühür
			var c := CylinderMesh.new(); c.top_radius = 0.15; c.bottom_radius = 0.35; c.height = 0.6
			add.call(c, metal)
			var s := SphereMesh.new(); s.radius = 0.18; s.height = 0.36
			add.call(s, metal, Vector3(0, 0.38, 0))
		5:  # kadeh
			var c := CylinderMesh.new(); c.top_radius = 0.38; c.bottom_radius = 0.12; c.height = 0.5
			add.call(c, metal, Vector3(0, 0.3, 0))
			var st := CylinderMesh.new(); st.top_radius = 0.05; st.bottom_radius = 0.05; st.height = 0.4
			add.call(st, metal, Vector3(0, -0.15, 0))
			var b := CylinderMesh.new(); b.top_radius = 0.25; b.bottom_radius = 0.3; b.height = 0.06
			add.call(b, metal, Vector3(0, -0.36, 0))
		6:  # heykelcik
			var body := CapsuleMesh.new(); body.radius = 0.2; body.height = 0.8
			add.call(body, metal, Vector3(0, -0.1, 0))
			var h := SphereMesh.new(); h.radius = 0.16; h.height = 0.32
			add.call(h, metal, Vector3(0, 0.45, 0))
			var b := BoxMesh.new(); b.size = Vector3(0.6, 0.12, 0.6)
			add.call(b, metal, Vector3(0, -0.55, 0))
		_:  # taç
			var c := CylinderMesh.new(); c.top_radius = 0.5; c.bottom_radius = 0.45; c.height = 0.3; c.radial_segments = 24
			add.call(c, metal)
			for i in 6:
				var a := TAU * i / 6.0
				var p := PrismMesh.new(); p.size = Vector3(0.18, 0.3, 0.06)
				add.call(p, metal, Vector3(cos(a) * 0.48, 0.28, sin(a) * 0.48), Vector3(0, -a + PI / 2, 0))
				var g := SphereMesh.new(); g.radius = 0.06; g.height = 0.12
				add.call(g, gem, Vector3(cos(a) * 0.5, 0.05, sin(a) * 0.5))
	return root
