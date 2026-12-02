extends Node
## Oyun durumu: ekonomi, kariyer (XP/seviye), görevler, enerji, dayanıklılık, cihazlar,
## koleksiyon, ayarlar ve otomatik kayıt (tamamen çevrimdışı, user:// içine).

signal money_changed
signal inventory_changed
signal saved
signal stats_changed
signal message(text: String)

const SAVE_PATH := "user://gold_hunter_save.json"
const SETTINGS_PATH := "user://settings.cfg"
const SAVE_VERSION := 2
const AUTOSAVE_INTERVAL := 20.0
const MAX_ENERGY := 100.0

const DETECTORS := {
	"gh1": {"name": "GH-1 Başlangıç", "range": 1.3, "disc": 0.45, "mineral_rej": 0.25, "price": 0, "level": 1,
		"desc": "Temel cihaz. Sığ hedefler, zayıf ayrım."},
	"gh2": {"name": "GH-2 Pro", "range": 1.8, "disc": 0.75, "mineral_rej": 0.6, "price": 1500, "level": 3,
		"desc": "Daha derin algılama, iyi metal ayrımı, mineral filtresi."},
	"dm3": {"name": "DeepMax 3", "range": 2.6, "disc": 0.92, "mineral_rej": 0.85, "price": 5000, "level": 5,
		"desc": "Profesyonel derin arama cihazı. Hassas ayrım."},
}
const GRADIOMETER_PRICE := 0
const PICKAXE_PRICE := 0
const ENERGY_DRINK := {"price": 60, "energy": 50.0}

const UPGRADES := {
	"shovel": {"name": "Kazı Küreği", "desc": "Daha hızlı ve daha derin kazı", "prices": [300, 1000, 2500]},
	"scanner": {"name": "Gradyometre Modülü", "desc": "11×11 / 13×13 tarama, daha az parazit", "prices": [350, 1100, 2800]},
}

const COLLECTIBLES := ["Antik Mühür", "Bronz Fibula", "Pişmiş Toprak Kandil", "Gümüş Muska",
	"Kayıp Hazine Tacı", "Altın Kadeh", "Mücevherli Kolye", "Yakut Taşlı Yüzük"]

const DAILY_POOL := [
	{"type": "dig", "n": 25, "text": "%d kez kazı yap"},
	{"type": "find_valuable", "n": 3, "text": "%d değerli eşya bul"},
	{"type": "scan", "n": 2, "text": "%d gradyometre taraması tamamla"},
	{"type": "sell", "n": 400, "text": "%d Akçe'lik satış yap"},
	{"type": "find_any", "n": 6, "text": "%d nesne çıkar (çöp dahil)"},
	{"type": "walk", "n": 400, "text": "%d metre yürü"},
]
const SPECIAL_QUESTS := {
	"chamber": {"text": "Kayıp Oda: yapının altındaki odayı bul", "money": 500, "xp": 300},
	"puzzle": {"text": "Şifreli Kapı: yeraltı bulmacasını çöz", "money": 1000, "xp": 500},
	"deep": {"text": "Derin Kazı: 2 metreden derine in", "money": 200, "xp": 120},
	"collector": {"text": "Koleksiyoncu: 4 farklı koleksiyon eşyası topla", "money": 1500, "xp": 600},
	"night": {"text": "Gece Avcısı: gece değerli bir eşya bul", "money": 300, "xp": 200},
	"cave": {"text": "Mağara Kâşifi: mağaradaki hazineyi çıkar", "money": 400, "xp": 250},
}

var money := 0
var inventory: Array = []
var upgrades := {"shovel": 0, "scanner": 0}
var found_ids: Array = []
var opened_chests: Array = []
var chamber_open := false
var puzzle_solved := false
var puzzle_state := [0, 0, 0]
var heights_b64 := ""
var player_pos := Vector3.ZERO
var player_yaw := 0.0
var has_player_pos := false
var total_found := 0
# Faz 2
var xp := 0
var energy := MAX_ENERGY
var durability := {"detector": 100.0, "shovel": 100.0, "pickaxe": 100.0, "gradiometer": 100.0}
var owned_detectors: Array = ["gh1"]
var detector := "gh1"
var has_gradiometer := true
var has_pickaxe := true
var tool := "shovel"
var collection: Array = []
var daily_date := ""
var daily: Array = []          # [{type,n,text,progress,claimed}]
var special_done: Array = []   # tamamlanan
var special_claimed: Array = []
var time_of_day := 9.0
var weather := "acik"
var stats := {"dig": 0, "scan": 0, "walk": 0.0}

# Ayarlar
var settings := {"quality": 1, "fps": 60, "sens": 1.0, "volume": 0.8, "dynres": true}

var world = null
var player = null
var _timer := 0.0
var loaded := false


func _ready() -> void:
	load_settings()
	load_game()
	refresh_daily()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= AUTOSAVE_INTERVAL:
		_timer = 0.0
		save_game()
	if energy < MAX_ENERGY:
		energy = minf(MAX_ENERGY, energy + delta * 0.6)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if world != null and is_instance_valid(world):
			save_game()


# --- Cihaz değerleri ---
func det() -> Dictionary:
	return DETECTORS[detector]

func detector_range() -> float:
	var r: float = det()["range"]
	return r * (0.6 if durability["detector"] <= 0.0 else 1.0)

func max_dig_depth() -> float:
	return [2.8, 3.0, 3.2, 3.4][upgrades["shovel"]]   # yeraltı odası/mağara ücretsiz erişilebilir

func dig_step() -> float:
	return [0.22, 0.3, 0.38, 0.46][upgrades["shovel"]]

func scan_sizes() -> Array:
	return [9, 11, 13].slice(0, 1 + mini(upgrades["scanner"], 2))

func scan_noise() -> float:
	return [0.10, 0.06, 0.035, 0.015][upgrades["scanner"]]

func level() -> int:
	return int(floor(sqrt(xp / 60.0))) + 1

func xp_for(lvl: int) -> int:
	return int(pow(lvl - 1, 2) * 60)


# --- Kariyer ---
func add_xp(v: int) -> void:
	var before := level()
	xp += v
	if level() > before:
		message.emit("SEVİYE ATLADIN! Seviye %d" % level())
	stats_changed.emit()

func use_energy(v: float) -> bool:
	if energy < v:
		return false
	energy -= v
	stats_changed.emit()
	return true

func wear(item: String, v: float) -> void:
	durability[item] = maxf(0.0, durability[item] - v)
	stats_changed.emit()

func repair_price(item: String) -> int:
	return int(ceil((100.0 - durability[item]) * 1.5))

func repair(item: String) -> bool:
	var p := repair_price(item)
	if p <= 0 or money < p:
		return false
	money -= p
	durability[item] = 100.0
	money_changed.emit()
	stats_changed.emit()
	save_game()
	return true


# --- Görevler ---
func refresh_daily() -> void:
	var today := Time.get_date_string_from_system()
	if today == daily_date and daily.size() == 3:
		return
	daily_date = today
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(today)
	var pool := DAILY_POOL.duplicate()
	daily = []
	for i in 3:
		var q: Dictionary = pool.pop_at(rng.randi() % pool.size())
		daily.append({"type": q["type"], "n": q["n"], "text": q["text"] % q["n"], "progress": 0, "claimed": false})

func progress(type: String, amount := 1) -> void:
	for q in daily:
		if q["type"] == type and not q["claimed"]:
			var was_done: bool = q["progress"] >= q["n"]
			q["progress"] = mini(int(q["progress"]) + amount, int(q["n"]))
			if not was_done and q["progress"] >= q["n"]:
				message.emit("Günlük görev tamamlandı: %s" % q["text"])
	stats_changed.emit()

func complete_special(id: String) -> void:
	if not special_done.has(id):
		special_done.append(id)
		message.emit("Özel görev tamamlandı: %s" % SPECIAL_QUESTS[id]["text"])

func claim_daily(i: int) -> bool:
	var q: Dictionary = daily[i]
	if q["claimed"] or q["progress"] < q["n"]:
		return false
	q["claimed"] = true
	add_money(150)
	add_xp(80)
	save_game()
	return true

func claim_special(id: String) -> bool:
	if not special_done.has(id) or special_claimed.has(id):
		return false
	special_claimed.append(id)
	add_money(SPECIAL_QUESTS[id]["money"])
	add_xp(SPECIAL_QUESTS[id]["xp"])
	save_game()
	return true


# --- Ekonomi ---
func add_money(v: int) -> void:
	money += v
	money_changed.emit()

func add_item(item_name: String, value: int, kind := "") -> void:
	inventory.append({"name": item_name, "value": value, "kind": kind})
	total_found += 1
	if COLLECTIBLES.has(item_name) and not collection.has(item_name):
		collection.append(item_name)
		message.emit("Koleksiyona eklendi: %s (%d/%d)" % [item_name, collection.size(), COLLECTIBLES.size()])
		if collection.size() >= 4:
			complete_special("collector")
	inventory_changed.emit()

## Satış merkezi fiyatı: seviye bonusu (%3/seviye, en çok %30)
func sell_price(value: int) -> int:
	return int(value * (1.0 + minf(0.3, (level() - 1) * 0.03)))

func sell_item(idx: int) -> int:
	if idx < 0 or idx >= inventory.size():
		return 0
	var v := sell_price(int(inventory[idx]["value"]))
	inventory.remove_at(idx)
	add_money(v)
	progress("sell", v)
	inventory_changed.emit()
	save_game()
	return v

func sell_all() -> int:
	var total := 0
	for it in inventory:
		total += sell_price(int(it["value"]))
	inventory.clear()
	add_money(total)
	progress("sell", total)
	inventory_changed.emit()
	save_game()
	return total

func upgrade_price(key: String) -> int:
	var lvl: int = upgrades[key]
	var prices: Array = UPGRADES[key]["prices"]
	if lvl >= prices.size():
		return -1
	return prices[lvl]

func buy_upgrade(key: String) -> bool:
	var p := upgrade_price(key)
	if p < 0 or money < p:
		return false
	money -= p
	upgrades[key] += 1
	money_changed.emit()
	save_game()
	return true

func buy(what: String) -> String:
	match what:
		"gradiometer":
			if has_gradiometer: return "Zaten sahipsin."
			if money < GRADIOMETER_PRICE: return "Yeterli Akçe yok."
			money -= GRADIOMETER_PRICE
			has_gradiometer = true
		"pickaxe":
			if has_pickaxe: return "Zaten sahipsin."
			if money < PICKAXE_PRICE: return "Yeterli Akçe yok."
			money -= PICKAXE_PRICE
			has_pickaxe = true
		"energy":
			if money < ENERGY_DRINK["price"]: return "Yeterli Akçe yok."
			money -= ENERGY_DRINK["price"]
			energy = minf(MAX_ENERGY, energy + ENERGY_DRINK["energy"])
		_:
			if DETECTORS.has(what):
				var d: Dictionary = DETECTORS[what]
				if owned_detectors.has(what):
					detector = what
					save_game()
					return "%s takıldı." % d["name"]
				if level() < d["level"]: return "Seviye %d gerekli." % d["level"]
				if money < d["price"]: return "Yeterli Akçe yok."
				money -= d["price"]
				owned_detectors.append(what)
				detector = what
				durability["detector"] = 100.0
			else:
				return "Bilinmeyen ürün."
	money_changed.emit()
	stats_changed.emit()
	save_game()
	return "OK"


# --- Ayarlar ---
func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		for k in settings.keys():
			settings[k] = cf.get_value("s", k, settings[k])

func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("s", k, settings[k])
	cf.save(SETTINGS_PATH)


# --- Kayıt ---
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func save_game() -> void:
	if world != null and is_instance_valid(world):
		var raw: PackedByteArray = world.heights.to_byte_array().compress(FileAccess.COMPRESSION_DEFLATE)
		heights_b64 = Marshalls.raw_to_base64(raw)
	if player != null and is_instance_valid(player) and player.has_method("save_position"):
		var sp: Dictionary = player.save_position()
		if sp.get("valid", false):
			player_pos = sp["pos"]
			player_yaw = sp["yaw"]
			has_player_pos = true
	var d := {
		"version": SAVE_VERSION, "money": money, "inventory": inventory, "upgrades": upgrades,
		"found_ids": found_ids, "opened_chests": opened_chests, "chamber_open": chamber_open,
		"puzzle_solved": puzzle_solved, "puzzle_state": puzzle_state, "heights": heights_b64,
		"player": [player_pos.x, player_pos.y, player_pos.z, player_yaw] if has_player_pos else [],
		"total_found": total_found, "xp": xp, "energy": energy, "durability": durability,
		"owned_detectors": owned_detectors, "detector": detector, "has_gradiometer": has_gradiometer,
		"has_pickaxe": has_pickaxe, "tool": tool, "collection": collection, "daily_date": daily_date,
		"daily": daily, "special_done": special_done, "special_claimed": special_claimed,
		"time_of_day": time_of_day, "weather": weather, "stats": stats,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Kayıt yazılamadı: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(d))
	f.close()
	saved.emit()


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(d) != TYPE_DICTIONARY:
		push_warning("Kayıt dosyası bozuk, yeni oyun başlatılıyor.")
		return
	money = int(d.get("money", 0))
	inventory = d.get("inventory", [])
	var up: Dictionary = d.get("upgrades", {})
	for k in upgrades.keys():
		upgrades[k] = int(up.get(k, 0))
	found_ids = d.get("found_ids", []).map(func(x): return int(x))
	opened_chests = d.get("opened_chests", []).map(func(x): return int(x))
	chamber_open = bool(d.get("chamber_open", false))
	puzzle_solved = bool(d.get("puzzle_solved", false))
	puzzle_state = d.get("puzzle_state", [0, 0, 0]).map(func(x): return int(x))
	heights_b64 = str(d.get("heights", ""))
	var p: Array = d.get("player", [])
	if p.size() == 4:
		player_pos = Vector3(p[0], p[1], p[2])
		player_yaw = p[3]
		has_player_pos = true
	total_found = int(d.get("total_found", 0))
	xp = int(d.get("xp", 0))
	energy = float(d.get("energy", MAX_ENERGY))
	var du: Dictionary = d.get("durability", {})
	for k in durability.keys():
		durability[k] = float(du.get(k, 100.0))
	owned_detectors = d.get("owned_detectors", ["gh1"])
	detector = str(d.get("detector", "gh1"))
	# Faz 1 kaydı: eski dedektör geliştirmesi → GH-2 Pro
	if int(up.get("detector", 0)) > 0 and not owned_detectors.has("gh2"):
		owned_detectors.append("gh2")
	if not DETECTORS.has(detector):
		detector = "gh1"
	# Gradyometre ve kazma artık herkese ücretsiz
	has_gradiometer = true
	has_pickaxe = true
	tool = str(d.get("tool", "shovel"))
	collection = d.get("collection", [])
	daily_date = str(d.get("daily_date", ""))
	daily = d.get("daily", [])
	special_done = d.get("special_done", [])
	special_claimed = d.get("special_claimed", [])
	time_of_day = float(d.get("time_of_day", 9.0))
	weather = str(d.get("weather", "acik"))
	var st: Dictionary = d.get("stats", {})
	for k in stats.keys():
		stats[k] = st.get(k, stats[k])
	loaded = true


func decode_heights(expected: int) -> PackedFloat32Array:
	if heights_b64 == "":
		return PackedFloat32Array()
	var raw := Marshalls.base64_to_raw(heights_b64)
	var dec := raw.decompress(expected * 4, FileAccess.COMPRESSION_DEFLATE)
	var arr := dec.to_float32_array()
	if arr.size() != expected:
		return PackedFloat32Array()
	return arr


func reset_game() -> void:
	money = 0
	inventory = []
	upgrades = {"shovel": 0, "scanner": 0}
	found_ids = []
	opened_chests = []
	chamber_open = false
	puzzle_solved = false
	puzzle_state = [0, 0, 0]
	heights_b64 = ""
	has_player_pos = false
	total_found = 0
	xp = 0
	energy = MAX_ENERGY
	durability = {"detector": 100.0, "shovel": 100.0, "pickaxe": 100.0, "gradiometer": 100.0}
	owned_detectors = ["gh1"]
	detector = "gh1"
	has_gradiometer = true
	has_pickaxe = true
	tool = "shovel"
	collection = []
	daily_date = ""
	special_done = []
	special_claimed = []
	time_of_day = 9.0
	weather = "acik"
	stats = {"dig": 0, "scan": 0, "walk": 0.0}
	loaded = false
	world = null
	player = null
	refresh_daily()
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
