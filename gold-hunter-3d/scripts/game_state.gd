extends Node
## Oyun durumu, ekonomi ve otomatik kayıt (tamamen çevrimdışı, user:// içine).

signal money_changed
signal inventory_changed
signal saved

const SAVE_PATH := "user://gold_hunter_save.json"
const SAVE_VERSION := 1
const AUTOSAVE_INTERVAL := 20.0

const UPGRADES := {
	"detector": {"name": "Dedektör Bobini", "desc": "Algılama derinliği artar", "prices": [400, 1200, 3000]},
	"shovel": {"name": "Kazı Küreği", "desc": "Daha hızlı ve daha derin kazı", "prices": [300, 1000, 2500]},
	"scanner": {"name": "Tarama Modülü", "desc": "Daha yüksek çözünürlük, daha az parazit", "prices": [350, 1100, 2800]},
}

var money := 0
var inventory: Array = []          # [{ "name": String, "value": int }]
var upgrades := {"detector": 0, "shovel": 0, "scanner": 0}
var found_ids: Array = []
var opened_chests: Array = []
var chamber_open := false
var heights_b64 := ""
var player_pos := Vector3.ZERO
var player_yaw := 0.0
var has_player_pos := false
var total_found := 0

var world = null   # World referansı (kazı haritasını kaydetmek için)
var player = null
var _timer := 0.0
var loaded := false


func _ready() -> void:
	load_game()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= AUTOSAVE_INTERVAL:
		_timer = 0.0
		save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()


# --- Ekipman değerleri ---
func detector_range() -> float:
	return 1.3 + upgrades["detector"] * 0.45

func max_dig_depth() -> float:
	return [1.2, 2.0, 2.8, 3.4][upgrades["shovel"]]

func dig_step() -> float:
	return [0.22, 0.3, 0.38, 0.46][upgrades["shovel"]]

func scan_res() -> int:
	return [16, 22, 28, 34][upgrades["scanner"]]

func scan_noise() -> float:
	return [0.10, 0.06, 0.035, 0.015][upgrades["scanner"]]


# --- Ekonomi ---
func add_money(v: int) -> void:
	money += v
	money_changed.emit()

func add_item(item_name: String, value: int) -> void:
	inventory.append({"name": item_name, "value": value})
	total_found += 1
	inventory_changed.emit()

func sell_item(idx: int) -> int:
	if idx < 0 or idx >= inventory.size():
		return 0
	var v: int = int(inventory[idx]["value"])
	inventory.remove_at(idx)
	add_money(v)
	inventory_changed.emit()
	save_game()
	return v

func sell_all() -> int:
	var total := 0
	for it in inventory:
		total += int(it["value"])
	inventory.clear()
	add_money(total)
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


# --- Kayıt ---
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
		"version": SAVE_VERSION,
		"money": money,
		"inventory": inventory,
		"upgrades": upgrades,
		"found_ids": found_ids,
		"opened_chests": opened_chests,
		"chamber_open": chamber_open,
		"heights": heights_b64,
		"player": [player_pos.x, player_pos.y, player_pos.z, player_yaw] if has_player_pos else [],
		"total_found": total_found,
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
	heights_b64 = str(d.get("heights", ""))
	var p: Array = d.get("player", [])
	if p.size() == 4:
		player_pos = Vector3(p[0], p[1], p[2])
		player_yaw = p[3]
		has_player_pos = true
	total_found = int(d.get("total_found", 0))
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
	upgrades = {"detector": 0, "shovel": 0, "scanner": 0}
	found_ids = []
	opened_chests = []
	chamber_open = false
	heights_b64 = ""
	has_player_pos = false
	total_found = 0
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
