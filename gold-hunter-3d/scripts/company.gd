class_name Company
extends RefCounted
## Kurgusal kazı şirketi: personel, araştırma-geliştirme, filo gideri, rakip şirketler, uluslararası
## (kurgusal bölgelere) görevler ve gelir-gider defteri. Oyun içi her gün dönümünde işler.

const STAFF := {
	"arkeolog": {"name": "Arkeolog", "salary": 150, "hire": 600, "desc": "Satışlarda +%4 (en çok 3 kişi)"},
	"muhendis": {"name": "Mühendis", "salary": 180, "hire": 700, "desc": "Ar-Ge'ye günde +2 puan"},
	"isci": {"name": "Saha İşçisi", "salary": 70, "hire": 250, "desc": "Kazı ekibi: günde +120 Akçe gelir"},
}
const MAX_STAFF := 6
const RND := {
	"bobin": {"name": "Hassas Bobin", "cost": 1500, "pts": 6, "desc": "Dedektör menzili +%12"},
	"batarya": {"name": "Verimli Batarya", "cost": 1200, "pts": 5, "desc": "Batarya tüketimi −%25"},
	"alasim": {"name": "Alaşım Kürek", "cost": 1800, "pts": 7, "desc": "Kazı hızı +%10"},
}
const MISSIONS := [
	{"id": "vaha", "name": "Kızıl Kum Vahası", "days": 2, "need": {"arkeolog": 1, "isci": 2}, "cost": 800, "reward": [2200, 3600]},
	{"id": "buzul", "name": "Buzul Geçidi Mağaraları", "days": 3, "need": {"muhendis": 1, "isci": 2}, "cost": 1200, "reward": [3000, 5000]},
	{"id": "sis", "name": "Sis Adaları Batığı", "days": 4, "need": {"arkeolog": 2, "muhendis": 1}, "cost": 2000, "reward": [5000, 8500]},
]
const RIVALS := ["Altın Pençe Ltd.", "Derinlik Arama A.Ş.", "Kayıp İz Kooperatifi"]
const FLEET_UPKEEP := 40


static func fresh() -> Dictionary:
	return {"staff": {"arkeolog": 0, "muhendis": 0, "isci": 0}, "rnd": "", "rnd_pts": 0, "rnd_done": [],
		"missions": [], "ledger": [], "day": 1, "last_tod": GameState.time_of_day,
		"rivals": [[RIVALS[0], 18000], [RIVALS[1], 12000], [RIVALS[2], 7000]]}


static func c() -> Dictionary:
	if GameState.company.is_empty():
		GameState.company = fresh()
	return GameState.company


static func active() -> bool:
	return GameState.hq_level >= 1


static func staff(kind: String) -> int:
	if GameState.company.is_empty():
		return 0
	return int(GameState.company["staff"].get(kind, 0))


static func busy(kind: String) -> int:
	var n := 0
	for m in c()["missions"]:
		n += int(m["need"].get(kind, 0))
	return n


static func has_rnd(id: String) -> bool:
	return not GameState.company.is_empty() and GameState.company["rnd_done"].has(id)


static func _log(text: String, amount: int) -> void:
	var l: Array = c()["ledger"]
	l.append([int(c()["day"]), text, amount])
	while l.size() > 14:
		l.remove_at(0)


static func total_staff() -> int:
	var n := 0
	for k in STAFF:
		n += staff(k)
	return n


static func hire(kind: String) -> String:
	if not active():
		return "Önce Kâşif Merkezi kur."
	if total_staff() >= MAX_STAFF + GameState.hq_level * 2:
		return "Kadro dolu (merkez seviyesini yükselt)."
	if kind == "arkeolog" and staff("arkeolog") >= 3:
		return "En çok 3 arkeolog."
	var price: int = STAFF[kind]["hire"]
	if GameState.money < price:
		return "Yeterli Akçe yok."
	GameState.add_money(-price)
	c()["staff"][kind] += 1
	_log("%s işe alındı" % STAFF[kind]["name"], -price)
	GameState.save_game()
	return "OK"


static func fire(kind: String) -> String:
	if staff(kind) - busy(kind) <= 0:
		return "Boşta bu görevde personel yok."
	c()["staff"][kind] -= 1
	_log("%s ayrıldı" % STAFF[kind]["name"], 0)
	GameState.save_game()
	return "OK"


static func start_rnd(id: String) -> String:
	if GameState.hq_level < 2:
		return "Araştırma laboratuvarı için Merkez Sv2 gerekir."
	if c()["rnd"] != "":
		return "Zaten bir proje sürüyor."
	if has_rnd(id):
		return "Bu proje tamamlandı."
	if staff("muhendis") == 0:
		return "Ar-Ge için en az 1 mühendis gerekir."
	var cost: int = RND[id]["cost"]
	if GameState.money < cost:
		return "Yeterli Akçe yok."
	GameState.add_money(-cost)
	c()["rnd"] = id
	c()["rnd_pts"] = 0
	_log("Ar-Ge başladı: %s" % RND[id]["name"], -cost)
	GameState.save_game()
	return "OK"


static func start_mission(i: int) -> String:
	var ms: Dictionary = MISSIONS[i]
	for m in c()["missions"]:
		if m["id"] == ms["id"]:
			return "Bu görev zaten sürüyor."
	for k in ms["need"]:
		if staff(k) - busy(k) < int(ms["need"][k]):
			return "Yeterli boşta %s yok." % STAFF[k]["name"]
	if GameState.money < int(ms["cost"]):
		return "Yeterli Akçe yok."
	GameState.add_money(-int(ms["cost"]))
	c()["missions"].append({"id": ms["id"], "name": ms["name"], "left": int(ms["days"]), "need": ms["need"].duplicate(), "i": i})
	_log("Görev yola çıktı: %s" % ms["name"], -int(ms["cost"]))
	GameState.save_game()
	return "OK"


static func fleet() -> Array:
	var f := []
	for e in ["atv", "drone", "excavator", "generator"]:
		if GameState.has_eq(e):
			f.append(GameState.EQUIPMENT[e]["name"])
	return f


static func company_value() -> int:
	var v := GameState.money + total_staff() * 1000 + GameState.hq_level * 4000
	for it in GameState.inventory:
		v += int(it["value"])
	for it in GameState.museum:
		v += int(int(it["value"]) * 1.5)
	return v


## Gün dönümü kontrolü (main._process'ten). Saat 24→0 geçince bir gün işlenir.
static func tick() -> Array:
	if not active():
		return []
	var cc := c()
	var tod := GameState.time_of_day
	var msgs := []
	if tod + 12.0 < float(cc["last_tod"]):
		msgs = new_day()
	cc["last_tod"] = tod
	return msgs


static func new_day() -> Array:
	var cc := c()
	cc["day"] = int(cc["day"]) + 1
	var msgs := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(GameState.world_seed * 31 + int(cc["day"]))
	# gelir
	var inc := staff("isci") - busy("isci")
	if inc > 0:
		GameState.add_money(inc * 120)
		_log("Kazı ekibi geliri", inc * 120)
	# giderler
	var cost := 0
	for k in STAFF:
		cost += staff(k) * int(STAFF[k]["salary"])
	var fl := fleet().size() * FLEET_UPKEEP
	if cost + fl > 0:
		if GameState.money >= cost + fl:
			GameState.add_money(-(cost + fl))
			_log("Maaşlar + filo bakımı", -(cost + fl))
		else:
			# ödenemeyen maaş: boşta olan bir çalışan ayrılır
			for k in ["muhendis", "arkeolog", "isci"]:
				if staff(k) - busy(k) > 0:
					cc["staff"][k] -= 1
					msgs.append("Maaş ödenemedi: bir %s ayrıldı." % STAFF[k]["name"])
					_log("Maaş ödenemedi (%s ayrıldı)" % STAFF[k]["name"], 0)
					break
	# Ar-Ge
	if cc["rnd"] != "" and staff("muhendis") > 0:
		cc["rnd_pts"] = int(cc["rnd_pts"]) + 2 * staff("muhendis")
		var r: Dictionary = RND[cc["rnd"]]
		if int(cc["rnd_pts"]) >= int(r["pts"]):
			cc["rnd_done"].append(cc["rnd"])
			msgs.append("Ar-Ge tamamlandı: %s (%s)" % [r["name"], r["desc"]])
			cc["rnd"] = ""
	# görevler
	var still := []
	for m in cc["missions"]:
		m["left"] = int(m["left"]) - 1
		if int(m["left"]) > 0:
			still.append(m)
			continue
		var ms: Dictionary = MISSIONS[int(m["i"])]
		var chance := 0.7 + 0.05 * staff("arkeolog")
		if rng.randf() < chance:
			var rw := rng.randi_range(int(ms["reward"][0]), int(ms["reward"][1]))
			GameState.add_money(rw)
			var all := Catalog.all_items()
			var it: Dictionary = all[rng.randi() % all.size()]
			GameState.add_item(it["name"], int(it["value"]), "eser", int(it["rarity"]))
			_log("%s başarılı" % ms["name"], rw)
			msgs.append("%s görevi başarılı! +%d Akçe ve %s" % [ms["name"], rw, it["name"]])
		else:
			var back := int(ms["cost"]) / 2
			GameState.add_money(back)
			_log("%s başarısız (yarım iade)" % ms["name"], back)
			msgs.append("%s görevi başarısız döndü; masrafın yarısı iade edildi." % ms["name"])
	cc["missions"] = still
	# rakipler büyür; oyuncunun kaçırdığı hedefler rakibi büyütür
	for r in cc["rivals"]:
		r[1] = int(int(r[1]) * rng.randf_range(1.01, 1.05)) + GameState.rival_taken.size() * 50
	GameState.save_game()
	return msgs


static func ranking() -> Array:
	var rows := [["Senin şirketin", company_value()]]
	for r in c()["rivals"]:
		rows.append([r[0], int(r[1])])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	return rows
