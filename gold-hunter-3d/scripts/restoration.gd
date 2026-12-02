class_name Restoration
extends RefCounted
## Restorasyon kuralları (kurgusal). Yeni bulunan eşya kirli gelir; altın dışı metaller paslıdır;
## nadir eşyalar kırık (2–3 parça) bulunabilir. Temizlik, pas giderme ve birleştirme kalite puanı üretir;
## kalite değeri en çok %35 (+%15 tam birleştirme) artırır, aşırı kimyasal patinayı bozar (−%10).

const DIRT_COL := Color(0.30, 0.22, 0.14)
const RUST_COL := Color(0.45, 0.22, 0.08)
const SNAP_DEG := 6.0


static func init_condition(item: Dictionary, rng: RandomNumberGenerator) -> void:
	var mat := int(item.get("mat", -1))
	if mat < 0:
		var c := Catalog.find(str(item["name"]))
		mat = int(c.get("mat", clampi(int(item.get("rarity", 0)), 0, 3)))
	var frags := 0
	if int(item.get("rarity", 0)) >= 1 and rng.randf() < 0.35:
		frags = rng.randi_range(1, 2)
	var angles := []
	for i in frags:
		angles.append(rng.randf_range(25.0, 150.0) * (1 if rng.randf() < 0.5 else -1))
	item["cond"] = {"dirt": 1.0, "rust": 0.0 if mat >= 2 else rng.randf_range(0.4, 0.9), "rust0": 0.0,
		"frags": frags, "angles": angles, "placed": [], "over": 0.0, "mat": mat}
	item["cond"]["rust0"] = item["cond"]["rust"]


static func needs(item: Dictionary) -> bool:
	return item.has("cond") and not item.get("restored", false)


static func brush(item: Dictionary, amount: float) -> void:
	var c: Dictionary = item["cond"]
	c["dirt"] = maxf(0.0, float(c["dirt"]) - amount)


## Kimyasal: pas varken pası, pas bittikten sonra patinayı (aşırı uygulama) etkiler
static func chemical(item: Dictionary, dt: float) -> void:
	var c: Dictionary = item["cond"]
	if float(c["rust"]) > 0.0:
		c["rust"] = maxf(0.0, float(c["rust"]) - dt * 0.35)
	elif float(c["rust0"]) > 0.0 or int(c["mat"]) < 2:
		c["over"] = float(c["over"]) + dt


static func try_place(item: Dictionary, i: int, angle: float) -> bool:
	var c: Dictionary = item["cond"]
	if i < 0 or i >= int(c["frags"]) or c["placed"].has(i):
		return false
	if absf(angle - float(c["angles"][i])) > SNAP_DEG:
		return false
	c["placed"].append(i)
	return true


static func quality(item: Dictionary) -> float:
	var c: Dictionary = item["cond"]
	var q := (1.0 - float(c["dirt"])) * (1.0 - float(c["rust"]))
	if int(c["frags"]) > 0:
		q *= 0.5 + 0.5 * float(c["placed"].size()) / int(c["frags"])
	return clampf(q, 0.0, 1.0)


static func new_value(item: Dictionary) -> int:
	var c: Dictionary = item["cond"]
	var mul := 1.0 + 0.35 * quality(item)
	if int(c["frags"]) > 0 and c["placed"].size() == int(c["frags"]):
		mul += 0.15
	if float(c["over"]) > 0.6:
		mul -= 0.10
	return int(round(int(item["value"]) * mul))


static func report(item: Dictionary) -> String:
	var c: Dictionary = item["cond"]
	var cat := Catalog.find(str(item["name"]))
	var s := "UZMAN RAPORU — %s\n" % item["name"]
	if not cat.is_empty():
		s += "Uygarlık: %s · Malzeme: %s · Tür: %s\n" % [Catalog.CULTURES[cat["culture"]], Catalog.MATERIALS[cat["mat"]][0], Catalog.OBJECTS[cat["obj"]][0]]
	s += "Yüzey temizliği: %%%d · Pas kalıntısı: %%%d" % [int((1.0 - float(c["dirt"])) * 100), int(float(c["rust"]) * 100)]
	if int(c["frags"]) > 0:
		s += " · Birleştirme: %d/%d parça" % [c["placed"].size(), c["frags"]]
	if float(c["over"]) > 0.6:
		s += "\nUYARI: Aşırı kimyasal uygulama patinaya zarar vermiş (−%10)."
	s += "\nKalite puanı: %d/100" % int(quality(item) * 100)
	s += "\nTahmini değer: %d → %d Akçe" % [int(item["value"]), new_value(item)]
	return s


static func finalize(item: Dictionary) -> int:
	var v := new_value(item)
	item["value"] = v
	item["restored"] = true
	item["report"] = report(item)
	return v


## Modelin görünümünü duruma göre boyar (kir/pas) ve kırık parçaları kaydırır
static func apply_look(model: Node3D, item: Dictionary) -> void:
	if model == null or not item.has("cond"):
		return
	var c: Dictionary = item["cond"]
	var kids := model.get_children()
	for k in kids:
		if not (k is MeshInstance3D) or k.material_override == null:
			continue
		var m: StandardMaterial3D = k.material_override
		if not k.has_meta("orig"):
			m = m.duplicate()
			k.material_override = m
			k.set_meta("orig", [m.albedo_color, m.roughness, m.metallic])
		var o: Array = k.get_meta("orig")
		var col: Color = o[0]
		col = col.lerp(RUST_COL, float(c["rust"]) * 0.8).lerp(DIRT_COL, float(c["dirt"]) * 0.85)
		m.albedo_color = col
		m.roughness = lerpf(o[1], 1.0, maxf(float(c["dirt"]), float(c["rust"])))
		m.metallic = lerpf(o[2], 0.1, float(c["dirt"]))
	# kırık parçalar: son çocuk düğümler kopuk durur (yerinden ve açıyla kaymış)
	var meshes := kids.filter(func(k): return k is MeshInstance3D)
	var nf := mini(int(c["frags"]), meshes.size() - 1)
	for i in nf:
		var piece: MeshInstance3D = meshes[meshes.size() - 1 - i]
		if not piece.has_meta("home"):
			piece.set_meta("home", [piece.position, piece.rotation])
		var h: Array = piece.get_meta("home")
		if c["placed"].has(i):
			piece.position = h[0]
			piece.rotation = h[1]
		else:
			piece.position = h[0] + Vector3(0.55 + i * 0.3, 0.35, 0.2)
			piece.rotation = h[1] + Vector3(0, deg_to_rad(float(c["angles"][i])), 0.4)
