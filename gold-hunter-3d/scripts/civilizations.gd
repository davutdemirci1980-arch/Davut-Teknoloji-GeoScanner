class_name Civilizations
extends Node3D
## Kayıp uygarlıklar (Faz 5, tamamen kurgusal): her uygarlığın kendine özgü mimarisi (yeraltı sarayı,
## basamaklı piramit, altın tapınak, dağ şehri, çok katlı kompleks, yıldız rasathanesi), şifreli
## tableti, mekanik halka bulmacası, mühürlü hazine odası, kendi müziği, kendi eşyası ve birbirine
## bağlanan hikâyesi. Her mühür bir sonraki uygarlığın kapısını açar. Durum GameState.civ'de saklanır.

const ARCH := ["Yeraltı Sarayı", "Basamaklı Piramit", "Altın Tapınak", "Dağ Şehri", "Çok Katlı Kompleks", "Yıldız Rasathanesi"]
const COLORS := [Color(0.55, 0.5, 0.42), Color(0.72, 0.42, 0.22), Color(0.35, 0.3, 0.38), Color(0.62, 0.58, 0.5), Color(0.6, 0.22, 0.16), Color(0.3, 0.33, 0.48)]
const WORDS := [["VADI", "KAPI", "TOPRAK", "SARAY"], ["BAKIR", "KRAL", "TAHT", "OCAK"], ["GOLGE", "SESSIZ", "ALTAR", "MUM"],
	["RUZGAR", "ZIRVE", "KARTAL", "YOL"], ["KALE", "KIZIL", "SUR", "KULE"], ["YILDIZ", "GOK", "ZAMAN", "KAPI"]]
const RINGS := ["Güneş", "Ay", "Yıldız", "Dağ", "Su", "Ateş"]
const RELICS := ["Toprak Mührü", "Bakır Mühür", "Gölge Mührü", "Rüzgâr Mührü", "Kızıl Mühür", "Yıldız Mührü"]
const STORY := [
	"Vadi halkı sarayını yerin altına gömdü; kapısını açan mühür, bakır ustalarının yolunu gösteriyor.",
	"Bakır kralları piramitlerini Vadi mührüyle kilitledi. Tablet, ışığın bile girmediği bir tapınaktan söz ediyor.",
	"Gölge rahipleri altın tapınaklarını sessizliğe adadı; rüzgârla gelen göçebeler bu sırrı dağlara taşıdı.",
	"Göçebeler zirvede bir şehir kurdu. Kartal yolu, kızıl surlu bir kaleye iniyor.",
	"Kızıl Kale katlarca derine iner; en alt kattaki harita yıldızları okuyan rahipleri işaret ediyor.",
	"Yıldız rahipleri beş mührü bekledi. Altı mühür birleşince Yıldız Kapısı açılır: kayıp uygarlıkların ortak hazinesi.",
]
const FINAL_REWARD := {"money": 20000, "xp": 5000}

var main
var world: World
var sites: Array = []          # {pos(Vector3), root, tablet, mech, vault, door, rings[], music}
var _t := 0.0


static func s() -> Dictionary:
	if GameState.civ.is_empty():
		GameState.civ = {"found": {}, "tab": {}, "mech": {}, "vault": {}, "final": false}
	return GameState.civ

static func flag(k: String, i: int) -> bool:
	return bool(s()[k].get(str(i), false))

static func rings_of(i: int) -> Array:
	var r: Array = s()["mech"].get(str(i), [0, 0, 0])
	return [int(r[0]), int(r[1]), int(r[2])]

static func answer(i: int) -> String:
	return WORDS[i][(GameState.world_seed + i) % WORDS[i].size()]

static func shift(i: int) -> int:
	return 3 + i * 2

static func encode(w: String, k: int) -> String:
	var o := ""
	for ch in w:
		var c := ch.unicode_at(0)
		o += String.chr(65 + (c - 65 + k) % 26) if c >= 65 and c <= 90 else ch
	return o

## Halka hedefi tabletteki sözcükten türetilir (tablet çözülmeden bilinmez)
static func target(i: int) -> Array:
	var w := answer(i)
	var t := []
	for k in 3:
		t.append((w.unicode_at(k % w.length()) + k * 7 + i) % RINGS.size())
	return t

static func unlocked(i: int) -> bool:
	return i == 0 or flag("vault", i - 1)

static func opened_count() -> int:
	var n := 0
	for i in Catalog.CULTURES.size():
		if flag("vault", i):
			n += 1
	return n


func setup(m) -> void:
	main = m
	world = m.world
	s()
	for i in Catalog.CULTURES.size():
		var p := _spot(i)
		_build(i, Vector3(p.x, world.height_at(p.x, p.y), p.y))


## Uygarlık alanı: nehirden, gölden, kamp/köy/merkez ve diğer alanlardan uzak sabit konum
func _spot(i: int) -> Vector2:
	var ang := TAU * i / 6.0 + 0.4
	var avoid := [World.RUIN_CENTER, World.SPAWN, World.HUT, World.CAVE, Vehicles.HQ_POS, Machines.PARK]
	var hp: Vector3 = world.harbor_pos()
	avoid.append(Vector2(hp.x, hp.z))
	for k in 60:
		var r := 46.0 - (k % 6) * 3.0
		var a := ang + int(k / 6) * 0.09 * (1 if k % 2 == 0 else -1)
		var p := Vector2(cos(a), sin(a)) * r
		var ok := World.river_dist(p.x, p.y) > 9.0 and not world.in_lake(p.x, p.y) and not world.in_lake(p.x + 6, p.y) and not world.in_lake(p.x - 6, p.y)
		for c in avoid:
			if p.distance_to(c) < 14.0:
				ok = false
		for st in sites:
			if p.distance_to(Vector2(st["pos"].x, st["pos"].z)) < 18.0:
				ok = false
		if ok:
			return p
	return Vector2(cos(ang), sin(ang)) * 40.0


func _build(i: int, c: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Civ%d" % i
	root.position = c
	add_child(root)
	var stone := World.mat(COLORS[i], 0.85, 0.0)
	var dark := World.mat(COLORS[i].darkened(0.45), 0.9, 0.0)
	var gold := World.mat(Color(1.0, 0.76, 0.28), 0.22, 1.0)
	var bz := -4.0   # yapı arkada, bulmacalar önde (+z)
	match i:
		0:  # yeraltı sarayı: avlu duvarları, aşağı inen merdiven, gömülü kubbe
			for sx in [-1, 1]:
				world.add_box(root, Vector3(sx * 5.0, 0.5, bz), Vector3(0.6, 3.0, 8.0), stone)
			world.add_box(root, Vector3(0, 0.5, bz - 4.0), Vector3(10.6, 3.0, 0.6), stone)
			for k in 5:
				world.add_box(root, Vector3(0, 0.2 - k * 0.35, bz + 2.0 - k * 0.8), Vector3(3.0, 0.3, 0.8), dark, false)
			world.add_box(root, Vector3(0, -1.2, bz - 1.5), Vector3(4.0, 2.4, 2.0), World.mat(Color(0.04, 0.04, 0.05)), false)
			var dome := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 2.6
			sm.height = 2.6
			sm.is_hemisphere = true
			dome.mesh = sm
			dome.material_override = stone
			dome.position = Vector3(0, 0.0, bz - 1.5)
			root.add_child(dome)
		1:  # basamaklı piramit
			for k in 6:
				var w := 9.0 - k * 1.4
				world.add_box(root, Vector3(0, -0.5 + k * 1.0, bz - 1.0), Vector3(w, 1.0 + (2.0 if k == 0 else 0.0), w), stone)
			for k in 6:
				world.add_box(root, Vector3(0, -0.2 + k * 1.0, bz + 3.2 - k * 0.7), Vector3(1.6, 0.4, 0.8), dark, false)
			world.add_box(root, Vector3(0, 6.0, bz - 1.0), Vector3(1.0, 0.6, 1.0), gold, false)
		2:  # altın tapınak
			world.add_box(root, Vector3(0, -0.4, bz), Vector3(9.0, 1.6, 7.0), stone)
			for cx in [-3.6, -1.2, 1.2, 3.6]:
				for cz in [-2.8, 2.8]:
					var col := MeshInstance3D.new()
					var cm := CylinderMesh.new()
					cm.top_radius = 0.32
					cm.bottom_radius = 0.38
					cm.height = 3.4
					col.mesh = cm
					col.material_override = gold
					col.position = Vector3(cx, 2.1, bz + cz)
					root.add_child(col)
			world.add_box(root, Vector3(0, 4.0, bz), Vector3(9.4, 0.5, 7.4), gold, false)
			var roof := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(9.4, 1.6, 7.4)
			roof.mesh = pm
			roof.material_override = gold
			roof.position = Vector3(0, 5.05, bz)
			root.add_child(roof)
		3:  # dağ şehri: yükselen teraslar ve evler
			for k in 4:
				var y := -1.0 + k * 1.3
				world.add_box(root, Vector3(0, y, bz - k * 1.8), Vector3(10.0 - k, 2.0 + k * 0.0, 3.0), stone)
				for hx in range(-1, 2):
					world.add_box(root, Vector3(hx * 2.6, y + 1.6, bz - k * 1.8), Vector3(1.6, 1.2, 1.4), dark, false)
			world.add_box(root, Vector3(0, 5.4, bz - 5.4), Vector3(0.3, 2.0, 0.3), gold, false)
		4:  # çok katlı kompleks
			for k in 3:
				var w := 9.0 - k * 2.0
				world.add_box(root, Vector3(0, -0.5 + k * 2.4, bz - 1.0), Vector3(w, 2.2, w * 0.8), stone)
				for wx in range(-1, 2):
					world.add_box(root, Vector3(wx * w * 0.3, 0.2 + k * 2.4, bz - 1.0 + w * 0.4 + 0.02), Vector3(0.7, 0.9, 0.05), World.mat(Color(0.05, 0.04, 0.04)), false)
			world.add_box(root, Vector3(w_ramp(), 0.8, bz + 2.4), Vector3(1.4, 0.3, 4.0), dark, false, 0.0)
		5:  # yıldız rasathanesi: dikili taş halkası + altın dikilitaş
			for k in 10:
				var a := TAU * k / 10.0
				world.add_box(root, Vector3(cos(a) * 4.2, 1.0, bz + sin(a) * 4.2), Vector3(0.7, 3.0, 0.7), stone, true, -a)
			world.add_box(root, Vector3(0, 2.4, bz), Vector3(0.9, 5.4, 0.9), gold)
			var orb := MeshInstance3D.new()
			var om := SphereMesh.new()
			om.radius = 0.45
			om.height = 0.9
			orb.mesh = om
			var em := World.mat(Color(0.6, 0.8, 1.0), 0.1, 0.0)
			em.emission_enabled = true
			em.emission = Color(0.5, 0.7, 1.0)
			em.emission_energy_multiplier = 2.0
			orb.material_override = em
			orb.position = Vector3(0, 5.6, bz)
			root.add_child(orb)
	# tablet, mekanizma, kasa kapısı (öndeki avlu)
	var tab_p := Vector3(-3.0, 0, 3.0)
	var mech_p := Vector3(3.0, 0, 3.0)
	var vault_p := Vector3(0, 0, 0.6)
	tab_p.y = world.height_at(c.x + tab_p.x, c.z + tab_p.z) - c.y
	mech_p.y = world.height_at(c.x + mech_p.x, c.z + mech_p.z) - c.y
	vault_p.y = world.height_at(c.x, c.z + vault_p.z) - c.y
	world.add_box(root, tab_p + Vector3(0, 0.7, 0), Vector3(1.2, 1.6, 0.25), dark)
	world.add_box(root, tab_p + Vector3(0, 0.8, 0.14), Vector3(0.9, 1.1, 0.03), gold, false)
	world.add_box(root, mech_p + Vector3(0, 0.5, 0), Vector3(0.8, 1.0, 0.8), dark)
	var rings := []
	for k in 3:
		var rg := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.28 + k * 0.18
		tm.outer_radius = 0.38 + k * 0.18
		rg.mesh = tm
		rg.material_override = gold
		rg.position = mech_p + Vector3(0, 1.4, 0)
		rg.rotation = Vector3(PI / 2, 0, 0)
		root.add_child(rg)
		rings.append(rg)
	# kasa: çerçeve + kayan kapı
	world.add_box(root, vault_p + Vector3(-1.3, 1.2, -0.6), Vector3(0.5, 2.6, 0.6), stone)
	world.add_box(root, vault_p + Vector3(1.3, 1.2, -0.6), Vector3(0.5, 2.6, 0.6), stone)
	world.add_box(root, vault_p + Vector3(0, 2.7, -0.6), Vector3(3.1, 0.5, 0.6), stone)
	var door := world.add_box(root, vault_p + Vector3(0, 1.1, -0.6), Vector3(2.1, 2.2, 0.3), gold)
	if flag("vault", i):
		door.position.y -= 2.3
	var mus := AudioStreamPlayer3D.new()
	mus.stream = ambient(i)
	mus.max_distance = 30.0
	mus.unit_size = 6.0
	mus.volume_db = -8.0
	mus.position = Vector3(0, 2.0, bz)
	root.add_child(mus)
	sites.append({"pos": c, "root": root, "tablet": c + tab_p, "mech": c + mech_p, "vault": c + vault_p, "door": door,
		"rings": rings, "music": mus})
	_sync_rings(i)

func w_ramp() -> float:
	return 3.4


## Her uygarlığa özgü döngüsel ortam müziği (prosedürel, lisans gerektirmez)
static func ambient(ci: int) -> AudioStreamWAV:
	var rate := 22050
	var scales := [[0, 3, 7, 10], [0, 4, 7, 9], [0, 1, 5, 8], [0, 5, 7, 10], [0, 3, 6, 10], [0, 4, 7, 11]]
	var sc: Array = scales[ci % scales.size()]
	var base := 110.0 * pow(2.0, ci / 12.0)
	var dur := 8.0
	var smp := PackedFloat32Array()
	smp.resize(int(rate * dur))
	for i in smp.size():
		var t := i / float(rate)
		var v := sin(TAU * base * t) * 0.12 + sin(TAU * base * 1.5 * t) * 0.05   # dron
		var step := int(t / 0.5)
		var tt := t - step * 0.5
		var f := base * 4.0 * pow(2.0, sc[(step * (ci + 1)) % sc.size()] / 12.0)
		v += sin(TAU * f * tt) * exp(-tt * 5.0) * 0.1 * (0.6 if step % 2 else 1.0)
		smp[i] = v * minf(1.0, minf(t, dur - t) * 4.0)
	return Sfx.make_wav(smp, true)


func _sync_rings(i: int) -> void:
	var r := rings_of(i)
	for k in 3:
		sites[i]["rings"][k].rotation.y = TAU * r[k] / RINGS.size()


func _process(delta: float) -> void:
	_t += delta
	if _t < 0.5 or main == null or main.player == null:
		return
	_t = 0.0
	var pp: Vector3 = main.player.global_position
	for i in sites.size():
		var d: float = pp.distance_to(sites[i]["pos"])
		var mus: AudioStreamPlayer3D = sites[i]["music"]
		var near: bool = d < 30.0 and not main.in_sea and not main.in_cave
		if near and not mus.playing and float(GameState.settings.get("volume", 0.8)) > 0.0:
			mus.play()
		elif not near and mus.playing:
			mus.stop()
		if d < 14.0 and not flag("found", i):
			discover(i)


func discover(i: int) -> void:
	s()["found"][str(i)] = true
	GameState.add_xp(150)
	if main.ui != null:
		main.ui.toast("Kayıp uygarlık keşfedildi: %s — %s" % [Catalog.CULTURES[i], ARCH[i]], 4.0)


## Etkileşim: [tür, metin] ("" = yok)
func interact_at(pp: Vector3) -> Array:
	for i in sites.size():
		var st: Dictionary = sites[i]
		if pp.distance_to(st["pos"]) > 12.0:
			continue
		if pp.distance_to(st["tablet"]) < 2.0:
			return ["civ_tab", "Şifreli Tablet: %s" % Catalog.CULTURES[i], i]
		if pp.distance_to(st["mech"]) < 2.0:
			return ["civ_mech", "Halka Mekanizması", i]
		if pp.distance_to(st["vault"]) < 2.2 and not flag("vault", i):
			return ["civ_vault", "Mühürlü Kasa", i]
	return ["", "", -1]


# ------------------------------------------------------------ bulmacalar
## Tablet ekranı: [metin, seçenekler [[etiket, etkin, callable]]]
func tablet_menu(i: int) -> Array:
	if not unlocked(i):
		return ["Tablet tozla kaplı; yüzeyindeki oyuk %s ile açılıyor. Önce önceki uygarlığın kasasını aç." % RELICS[i - 1], []]
	var k := shift(i)
	var enc := encode(answer(i), k)
	if flag("tab", i):
		var t := target(i)
		return ["Çözüldü: \"%s\". Mekanizma sırası: %s · %s · %s\n\n%s" % [answer(i), RINGS[t[0]], RINGS[t[1]], RINGS[t[2]], STORY[i]], []]
	var opts := []
	var words: Array = WORDS[i].duplicate()
	words.sort()
	for w in words:
		var ww: String = w
		opts.append([ww, true, func(): return solve_tablet(i, ww)])
	return ["Kazınmış yazı: %s\nKenardaki işaret: her harf alfabede %d adım ileri kaydırılmış. Doğru sözcüğü seç." % [enc, k], opts]

func solve_tablet(i: int, w: String) -> String:
	if not unlocked(i):
		return "Tablet kilitli."
	if w != answer(i):
		GameState.energy = maxf(0.0, GameState.energy - 3.0)
		return "Yanlış okuma; tablet sessiz kaldı (−3 enerji)."
	s()["tab"][str(i)] = true
	GameState.add_xp(200)
	var t := target(i)
	return "Tablet çözüldü! Halkalar: %s · %s · %s" % [RINGS[t[0]], RINGS[t[1]], RINGS[t[2]]]

func mech_menu(i: int) -> Array:
	var r := rings_of(i)
	var txt := "Üç iç içe halka: %s · %s · %s" % [RINGS[r[0]], RINGS[r[1]], RINGS[r[2]]]
	if mech_ok(i):
		return [txt + "\nMekanizma kilitlendi: kasa açılmaya hazır.", []]
	if not flag("tab", i):
		txt += "\nDoğru sıra tablette yazıyor."
	var opts := []
	for k in 3:
		var kk := k
		opts.append(["%d. halkayı çevir (%s)" % [k + 1, RINGS[r[k]]], true, func(): return turn_ring(i, kk)])
	return [txt, opts]

func turn_ring(i: int, k: int) -> String:
	var r := rings_of(i)
	r[k] = (r[k] + 1) % RINGS.size()
	s()["mech"][str(i)] = r
	if sites.size() > i:
		_sync_rings(i)
	if main != null:
		main._play("creak")
	return "Mekanizma yerine oturdu! Kasa açılabilir." if mech_ok(i) else "Halka döndü: %s" % RINGS[r[k]]

func mech_ok(i: int) -> bool:
	return flag("tab", i) and rings_of(i) == target(i)

func can_open(i: int) -> String:
	if not unlocked(i):
		return "Kasada %s yuvası var; önce önceki uygarlığın kasasını aç." % RELICS[i - 1]
	if not flag("tab", i):
		return "Kasa kilitli: önce şifreli tableti çöz."
	if not mech_ok(i):
		return "Kasa kilitli: halka mekanizması doğru sırada değil."
	return ""

## Kasayı aç: kapı iner, hazine anı (uygarlık müziği), eşyalar + mühür, hikâye bölümü
func open_vault(i: int, cinematic := true) -> String:
	if flag("vault", i):
		return "Bu kasa zaten açıldı."
	var why := can_open(i)
	if why != "":
		return why
	s()["vault"][str(i)] = true
	var door: Node3D = sites[i]["door"] if sites.size() > i else null
	if door != null:
		var tw := create_tween()
		tw.tween_property(door, "position:y", door.position.y - 2.3, 1.6)
	var give := func():
		GameState.add_item("%s %s" % [Catalog.CULTURES[i], RELICS[i]], 900 + i * 250, "eser", 3)
		for k in 2:
			var it := Catalog.make(i, (i + k * 3) % Catalog.OBJECTS.size(), 2 + (k % 2))
			GameState.add_item(it["name"], it["value"], "eser", int(it["rarity"]))
		GameState.add_xp(600)
		GameState.save_game()
	var pos: Vector3 = sites[i]["vault"] + Vector3(0, 0.3, 1.6) if sites.size() > i else Vector3.ZERO
	if cinematic and main != null and main.moment != null:
		main.moment.play(main, pos, give, i)
	else:
		give.call()
	var msg := "%s kasası açıldı! %s ve %s eserleri senin." % [Catalog.CULTURES[i], RELICS[i], Catalog.CULTURES[i]]
	if opened_count() == Catalog.CULTURES.size() and not bool(s().get("final", false)):
		s()["final"] = true
		GameState.add_money(int(FINAL_REWARD["money"]))
		GameState.add_xp(int(FINAL_REWARD["xp"]))
		msg += " Altı mühür birleşti: Yıldız Kapısı açıldı! +%d Akçe" % int(FINAL_REWARD["money"])
	return msg


## Merkez sekmesi için özet satırları
func summary() -> Array:
	var out := []
	for i in Catalog.CULTURES.size():
		var p: Vector3 = sites[i]["pos"] if sites.size() > i else Vector3.ZERO
		var st := "Kasa açıldı" if flag("vault", i) else ("Kilitli (önceki mühür gerekli)" if not unlocked(i) else ("Tablet çözüldü" if flag("tab", i) else "Keşfedilmeyi bekliyor"))
		out.append({"title": "%s — %s" % [Catalog.CULTURES[i], ARCH[i]], "found": flag("found", i), "status": st,
			"pos": "x %d, z %d" % [int(p.x), int(p.z)], "story": STORY[i] if flag("vault", i) else ""})
	return out
