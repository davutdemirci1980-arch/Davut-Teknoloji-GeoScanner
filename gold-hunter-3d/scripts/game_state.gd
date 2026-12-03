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
const SAVE_VERSION := 3
const MAX_LEVEL := 100
const FOG_N := 64          # keşif sisi ızgarası (2 m hücre)
const AUTOSAVE_INTERVAL := 20.0
const MAX_ENERGY := 100.0

const DETECTORS := {
	"gh1": {"tech": "VLF", "name": "GH-1 Başlangıç", "range": 1.3, "disc": 0.45, "mineral_rej": 0.25, "price": 0, "level": 1,
		"desc": "Temel cihaz. Sığ hedefler, zayıf ayrım."},
	"gh2": {"tech": "VLF", "name": "GH-2 Pro", "range": 1.8, "disc": 0.75, "mineral_rej": 0.6, "price": 1500, "level": 3,
		"desc": "Daha derin algılama, iyi metal ayrımı, mineral filtresi."},
	"dm3": {"tech": "VLF", "name": "DeepMax 3", "range": 2.6, "disc": 0.92, "mineral_rej": 0.85, "price": 5000, "level": 5,
		"desc": "Profesyonel derin arama cihazı. Hassas ayrım."},
	"pi1": {"tech": "PI", "name": "PulseMax PI", "range": 3.0, "disc": 0.1, "mineral_rej": 0.97, "price": 4000, "level": 7,
		"desc": "Pulse Induction: en derin algılama, mineral etkilenmez, ama metal ayrımı yok."},
}
## Satın alınabilir ekipman ve araçlar
const EQUIPMENT := {
	"battery": {"name": "Yedek Batarya", "desc": "Cihaz bataryasını %100 doldurur.", "price": 80, "level": 1, "consumable": true},
	"torch": {"name": "Meşale", "desc": "Yeraltında geniş, sıcak ışık.", "price": 150, "level": 1},
	"nightvision": {"name": "Gece Görüş Gözlüğü", "desc": "Karanlıkta yeşil gece görüşü.", "price": 1800, "level": 5},
	"gpr": {"name": "Sanal Yer Radarı (GPR)", "desc": "Baktığın yöndeki 12 m'lik dikey kesiti 4 m derinliğe kadar çizer + 3 eksen gradyometre.", "price": 3000, "level": 4},
	"tent": {"name": "Kamp Çadırı", "desc": "Kamp kur, uyu: enerji dolar, zaman ilerler.", "price": 400, "level": 2},
	"generator": {"name": "Jeneratör ve Şarj İstasyonu", "desc": "Kampta cihaz bataryasını şarj eder (çadır gerekir).", "price": 1200, "level": 3},
	"atv": {"name": "ATV", "desc": "Hızlı ulaşım. Sürerken dedektör ve kazı kapalı.", "price": 3500, "level": 4},
	"drone": {"name": "Keşif Drone'u", "desc": "Havadan keşif: haritanın gizli bölümlerini açar (60 sn uçuş).", "price": 2500, "level": 6},
	"breaker": {"name": "Hidrolik Kırıcı", "desc": "Ana kayayı kazmadan ~2.5 kat hızlı kırar; yumuşak toprakta verimsiz. Alet düğmesiyle seçilir.", "price": 2200, "level": 4},
	"excavator": {"name": "Mini Ekskavatör", "desc": "Geniş ve hızlı kazı (1.8× çap), az enerji. Kayayı kıramaz. Alet düğmesiyle seçilir.", "price": 6000, "level": 7},
	"dalis": {"name": "Dalış Takımı", "desc": "Tüp, regülatör, palet: 30 m'ye dalış, 3 dk oksijen (Dalış Paketi yükseltmesiyle artar).", "price": 1500, "level": 2},
	"tekne": {"name": "Keşif Teknesi", "desc": "Deniz bölgesinde sürülebilir tekne + multibeam sonar ile taban haritası.", "price": 2800, "level": 3},
	"liftbag": {"name": "Kaldırma Balonu", "desc": "Ağır bir eseri deniz tabanından yüzeye çıkarır (tek kullanımlık).", "price": 120, "level": 2, "consumable": true},
	"rov": {"name": "Su Altı Robotu (ROV)", "desc": "Tekneden kumanda edilen kameralı, ışıklı robot; 40 m kablo, balon bağlayabilir.", "price": 4000, "level": 6},
	"m_ekskavator": {"name": "Ekskavatör (iş makinesi)", "desc": "Sürülebilir; kepçeyle geniş ve derin kazı. Yakıt + bakım ister.", "price": 9000, "level": 5},
	"m_paletli": {"name": "Paletli Taşıyıcı", "desc": "Engebeli arazide yük taşır.", "price": 6000, "level": 4},
	"m_vinc": {"name": "Mobil Vinç", "desc": "Ağır sandık ve yükleri kancayla kaldırır.", "price": 8000, "level": 6},
	"m_kamyon": {"name": "Kamyon", "desc": "Fiziksel kasasında ekipman sandıkları taşır; teslimat işi.", "price": 5000, "level": 4},
	"m_mobil_lab": {"name": "Mobil Laboratuvar", "desc": "Sahada tarama merkezi + batarya şarjı.", "price": 12000, "level": 7},
	"rezistivite": {"name": "Rezistivite Seti", "desc": "Füzyon merkezi: boşluk (yüksek direnç) ve yeraltı suyu (düşük direnç).", "price": 2500, "level": 4},
	"sismik": {"name": "Sismik Sensör", "desc": "Füzyon merkezi: derindeki büyük boşluklar, kaba çözünürlük.", "price": 5000, "level": 7},
	"laptop": {"name": "Taşınabilir Analiz Bilgisayarı", "desc": "Analiz ekranında 4D: derinlik katmanlarını zaman içinde oynatır.", "price": 1500, "level": 3},
}
const HQ_PRICES := [2500, 6000, 15000]   # merkez binası seviye 1..3
## Yetenek ağacı: her dal 10 kademe, seviye başına 1 puan
const SKILLS := {
	"kazici": {"name": "Kazıcı", "desc": "Kademe başına +%6 kazı hızı, -%5 kazı enerjisi"},
	"dedektor": {"name": "Dedektör Ustası", "desc": "Kademe başına +%4 algılama menzili"},
	"tuccar": {"name": "Tüccar", "desc": "Kademe başına +%3 satış ve açık artırma fiyatı"},
	"dayaniklilik": {"name": "Usta Bakım", "desc": "Kademe başına -%8 aşınma ve batarya tüketimi"},
	"kasif": {"name": "Kâşif", "desc": "Kademe başına +%4 yürüme hızı, daha geniş keşif alanı, +şans"},
}
const SKILL_MAX := 10
const ACHIEVEMENTS := {
	"ilk_bulus": {"text": "İlk değerli buluntu", "title": "Acemi Avcı"},
	"yuz_kazi": {"text": "100 kazı yap", "title": "Kürek Ustası"},
	"bin_kazi": {"text": "1000 kazı yap", "title": "Toprak Fatihi"},
	"tarama10": {"text": "10 gradyometre taraması", "title": "Jeofizikçi"},
	"zengin": {"text": "Toplam 50.000 Akçe kazan", "title": "Altın Baron"},
	"efsane": {"text": "Efsanevi bir eşya bul", "title": "Efsane Avcısı"},
	"muze10": {"text": "Müzeye 10 eser bağışla", "title": "Küratör"},
	"kasif": {"text": "Haritanın %80'ini keşfet", "title": "Haritacı"},
	"seviye25": {"text": "Seviye 25'e ulaş", "title": "Kıdemli Kâşif"},
	"seviye50": {"text": "Seviye 50'ye ulaş", "title": "Usta Kâşif"},
	"seviye100": {"text": "Seviye 100'e ulaş", "title": "Efsanevi Kâşif"},
	"rakip": {"text": "Rakiplerden önce 10 değerli hedef çıkar", "title": "Rakipsiz"},
	"hikaye": {"text": "Hikâye görevlerini bitir", "title": "Kayıp Vadi'nin Kâşifi"},
	"set": {"text": "Bir uygarlık setinin 8 türünü topla", "title": "Koleksiyoner"},
	"artirma": {"text": "Açık artırmada eşya sat", "title": "Müzayedeci"},
}
## Hikâye görevleri (Profesör Ayla)
const STORY := [
	{"text": "Dedektörle 3 değerli eşya bul.", "check": "valuable3", "money": 300, "xp": 150},
	{"text": "Gradyometreyle bir tarama yap ve analiz et.", "check": "scan1", "money": 400, "xp": 200},
	{"text": "Harabenin altındaki kayıp odayı bul.", "check": "chamber", "money": 800, "xp": 400},
	{"text": "Yeraltındaki şifreli kapıyı aç.", "check": "puzzle", "money": 1200, "xp": 600},
	{"text": "Efsanevi hazine haritasının gösterdiği yeri kaz.", "check": "legend", "money": 3000, "xp": 1500},
	{"text": "Müzene 5 eser bağışla.", "check": "museum5", "money": 5000, "xp": 2500},
]
const GRADIOMETER_PRICE := 0
const PICKAXE_PRICE := 0
const ENERGY_DRINK := {"price": 60, "energy": 50.0}

const UPGRADES := {
	"shovel": {"name": "Kazı Küreği", "desc": "Daha hızlı ve daha derin kazı", "prices": [300, 1000, 2500]},
	"scanner": {"name": "Gradyometre Modülü", "desc": "11×11 / 13×13 tarama, daha az parazit", "prices": [350, 1100, 2800]},
	"dalis": {"name": "Dalış Paketi", "desc": "Daha büyük tüp: oksijen 3 → 5 → 7 → 10 dk.", "prices": [800, 1800, 3500]},
	"drone": {"name": "Drone Paketi", "desc": "Sv1 termal kamera · Sv2 multispektral · Sv3 uzun batarya. Her seviye batarya ve hız artırır.", "prices": [900, 2200, 4500]},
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
var upgrades := {"shovel": 0, "scanner": 0, "drone": 0, "dalis": 0}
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
var durability := {"detector": 100.0, "shovel": 100.0, "pickaxe": 100.0, "gradiometer": 100.0, "breaker": 100.0, "excavator": 100.0}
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
# Faz 3
var world_seed := 0             # 0: eski kayıt (sabit hazine yerleri)
var battery := 100.0
var calibration := 1.0          # 1 = kalibre, düştükçe VDI kayar ve zemin gürültüsü artar
var sensitivity := 1.0
var iron_filter := false
var equipment: Array = []
var light_mode := "flashlight"  # flashlight / torch / nightvision / off
var hq_level := 0
var skills := {"kazici": 0, "dedektor": 0, "tuccar": 0, "dayaniklilik": 0, "kasif": 0}
var achievements: Array = []
var title := ""
var museum: Array = []          # bağışlanan eşyalar
var auctions: Array = []        # [{item, start, bid, bidder, end}]
var set_rewards: Array = []     # "ci:small" / "ci:full"
var explored := PackedByteArray()
var story_step := 0
var hint_targets: Array = []    # ipucu haritası alınan hedef id'leri
var legend_map := false
var rival_taken: Array = []     # rakiplerin çıkardığı hedef id'leri
var beat_rivals := 0
var camp := []                  # [x, y, z] kamp yeri
var atv_pos := []               # [x, y, z, yaw]
var side_quest := {}            # {target_id, text, money, xp}
var earned_total := 0
var rubble_cleared := false
var region_rewards: Array = []
var saved_scans: Array = []     # laboratuvarda kaydedilen taramalar (en çok 8)
var adventure := {}             # aktif macera zinciri (QuestEngine)
var adv_chain := 0
var adv_used: Array = []
var drone_pois: Array = []      # [[x, z, tür]] drone ile işaretlenen ilgi noktaları
var tutorial_step := -1
var assist_mul := 1.0           # uyarlanır yardım dedektör çarpanı (kaydedilmez)
var sea := {}                   # deniz bölgesi: found, revealed, boat
var civ := {}                    # kayıp uygarlıklar: keşif, tablet, halka, kasa durumu
var machines := {}               # iş makineleri durumu (yakıt, bakım, parçalar, konum)
var relations := {}              # YZ karakter ilişkileri (−100..100)
var reputation := 0
var merchant := {}               # tüccarın kendi kararları
var rep_quest := {}
var economy := {}                # dinamik ekonomi (Economy)
var fusion_history: Array = []  # tarama merkezi füzyon kayıtları
var living := {}                # yaşayan dünya: day, events, fissures, cave_open
var liftbags := 0
var company := {}               # Company modülü durumu
var rubble_hits := 0

var settings := {"quality": 1, "fps": 60, "sens": 1.0, "volume": 0.8, "dynres": true, "autoq": true, "music": true, "narration": false, "tutorial": true,
	"joy_size": 1.0, "left_hand": false, "gyro": false, "gyro_sens": 1.0, "layout": {}, "profile": ""}

var world = null
var player = null
var _timer := 0.0
var loaded := false


func _ready() -> void:
	load_settings()
	# Otomatik test: temiz durum ve sabit (tekrarlanabilir) hazine yerleşimi
	var args := OS.get_cmdline_user_args()
	if args.has("--autotest") or (args.size() > 0 and args[0].begins_with("--shots")):
		if FileAccess.file_exists(SAVE_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
		world_seed = 0
		refresh_daily()
		return
	load_game()
	if not loaded and world_seed == 0:
		world_seed = randi() % 900000 + 1
	refresh_daily()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= AUTOSAVE_INTERVAL:
		_timer = 0.0
		save_game()
	if energy < MAX_ENERGY:
		energy = minf(MAX_ENERGY, energy + delta * 0.6)
	if not auctions.is_empty():
		_tick_auctions(delta)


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
	r *= 0.6 if durability["detector"] <= 0.0 else 1.0
	r *= lerpf(0.75, 1.2, clampf((sensitivity - 0.5), 0.0, 1.0))
	return r * (1.0 + skills["dedektor"] * 0.04) * (1.12 if Company.has_rnd("bobin") else 1.0) * assist_mul

func is_pi() -> bool:
	return det().get("tech", "VLF") == "PI"

func has_eq(id: String) -> bool:
	return equipment.has(id)

## Batarya tüketimi (saniyede %)
func drain_battery(delta: float, rate: float) -> void:
	battery = maxf(0.0, battery - delta * rate * (1.0 - skills["dayaniklilik"] * 0.08) * (0.75 if Company.has_rnd("batarya") else 1.0))

## Kalibrasyon zamanla ve sarsıntıyla bozulur
func drift_calibration(delta: float) -> void:
	calibration = maxf(0.4, calibration - delta * 0.0012)

func max_dig_depth() -> float:
	return [2.8, 3.0, 3.2, 3.4][upgrades["shovel"]]   # yeraltı odası/mağara ücretsiz erişilebilir

func dig_step() -> float:
	return [0.22, 0.3, 0.38, 0.46][upgrades["shovel"]] * (1.0 + skills["kazici"] * 0.06) * (1.1 if Company.has_rnd("alasim") else 1.0)

func dig_energy_mul() -> float:
	return 1.0 - skills["kazici"] * 0.05

func scan_sizes() -> Array:
	return [9, 11, 13].slice(0, 1 + mini(upgrades["scanner"], 2))

func scan_noise() -> float:
	return [0.10, 0.06, 0.035, 0.015][upgrades["scanner"]]

func level() -> int:
	return mini(MAX_LEVEL, int(floor(sqrt(xp / 60.0))) + 1)

func skill_points() -> int:
	var spent := 0
	for k in skills:
		spent += int(skills[k])
	return level() - 1 - spent

func learn_skill(k: String) -> bool:
	if not skills.has(k) or skills[k] >= SKILL_MAX or skill_points() <= 0:
		return false
	skills[k] += 1
	stats_changed.emit()
	save_game()
	return true

func xp_for(lvl: int) -> int:
	return int(pow(lvl - 1, 2) * 60)


# --- Kariyer ---
func add_xp(v: int) -> void:
	var before := level()
	xp += v
	if level() > before:
		message.emit("SEVİYE ATLADIN! Seviye %d  (+1 yetenek puanı)" % level())
		check_achievements()
	stats_changed.emit()

func use_energy(v: float) -> bool:
	if energy < v:
		return false
	energy -= v
	stats_changed.emit()
	return true

func wear(item: String, v: float) -> void:
	durability[item] = maxf(0.0, durability[item] - v * (1.0 - skills["dayaniklilik"] * 0.08))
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
	if v > 0:
		earned_total += v
	if v != 0:
		Economy.record(v)
	money_changed.emit()

func add_item(item_name: String, value: int, kind := "", rarity := -1) -> void:
	var c := Catalog.find(item_name)
	if rarity < 0:
		rarity = int(c["rarity"]) if not c.is_empty() else Catalog.rarity_for_value(value)
	var it := {"name": item_name, "value": value, "kind": kind, "rarity": rarity}
	if value >= 20:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(item_name + str(total_found) + str(world_seed))
		Restoration.init_condition(it, rng)
	inventory.append(it)
	total_found += 1
	if rarity >= 1 and not achievements.has("ilk_bulus"):
		unlock("ilk_bulus")
	if rarity >= 3:
		unlock("efsane")
	if (COLLECTIBLES.has(item_name) or not c.is_empty()) and not collection.has(item_name):
		collection.append(item_name)
		var old_n := 0
		for x in collection:
			if COLLECTIBLES.has(x):
				old_n += 1
		message.emit("Koleksiyona eklendi: %s (%s)" % [item_name, Catalog.RARITY[rarity]])
		if old_n >= 4:
			complete_special("collector")
		if not c.is_empty():
			_check_set(int(c["culture"]))
	inventory_changed.emit()

func _check_set(ci: int) -> void:
	var pr := Catalog.culture_progress(collection, ci)
	var cn: String = Catalog.CULTURES[ci]
	if pr["objects"] >= Catalog.OBJECTS.size() and not set_rewards.has("%d:small" % ci):
		set_rewards.append("%d:small" % ci)
		add_money(Catalog.SET_SMALL["money"])
		add_xp(Catalog.SET_SMALL["xp"])
		unlock("set")
		message.emit("SET ÖDÜLÜ: %s uygarlığının 8 eşya türü! +%d Akçe" % [cn, Catalog.SET_SMALL["money"]])
	if pr["total"] >= Catalog.OBJECTS.size() * Catalog.MATERIALS.size() and not set_rewards.has("%d:full" % ci):
		set_rewards.append("%d:full" % ci)
		add_money(Catalog.SET_FULL["money"])
		add_xp(Catalog.SET_FULL["xp"])
		message.emit("TAM SET: %s koleksiyonu tamamlandı! +%d Akçe" % [cn, Catalog.SET_FULL["money"]])

func sell_bonus() -> float:
	return minf(0.3, (level() - 1) * 0.03) + skills["tuccar"] * 0.03 + minf(0.25, museum.size() * 0.005) + hq_level * 0.05 + Company.staff("arkeolog") * 0.04

## Satış merkezi fiyatı: seviye (%3/seviye, en çok %30), tüccar yeteneği, müze ve merkez bonusu
func sell_price(value: int) -> int:
	return int(value * (1.0 + sell_bonus()))

# --- Başarımlar ---
func unlock(id: String) -> void:
	if achievements.has(id) or not ACHIEVEMENTS.has(id):
		return
	achievements.append(id)
	if title == "":
		title = ACHIEVEMENTS[id]["title"]
	add_xp(100)
	message.emit("BAŞARIM: %s — unvan: \"%s\"" % [ACHIEVEMENTS[id]["text"], ACHIEVEMENTS[id]["title"]])

func check_achievements() -> void:
	if int(stats["dig"]) >= 100: unlock("yuz_kazi")
	if int(stats["dig"]) >= 1000: unlock("bin_kazi")
	if int(stats["scan"]) >= 10: unlock("tarama10")
	if earned_total >= 50000: unlock("zengin")
	if museum.size() >= 10: unlock("muze10")
	if explored_ratio() >= 0.8: unlock("kasif")
	if level() >= 25: unlock("seviye25")
	if level() >= 50: unlock("seviye50")
	if level() >= 100: unlock("seviye100")
	if beat_rivals >= 10: unlock("rakip")
	if story_step >= STORY.size(): unlock("hikaye")

# --- Keşif sisi ---
func reveal(x: float, z: float, radius: float) -> void:
	if explored.size() != FOG_N * FOG_N:
		explored.resize(FOG_N * FOG_N)
		explored.fill(0)
	var cr := int(ceil(radius / 2.0))
	var cx := int((x + 64.0) / 2.0)
	var cz := int((z + 64.0) / 2.0)
	for dz in range(-cr, cr + 1):
		for dx in range(-cr, cr + 1):
			var ix := cx + dx
			var iz := cz + dz
			if ix < 0 or iz < 0 or ix >= FOG_N or iz >= FOG_N or dx * dx + dz * dz > cr * cr:
				continue
			explored[iz * FOG_N + ix] = 1

## Bölgesel keşif ödülü: 4×4 bölgeden biri %70 keşfedilince
func check_regions() -> void:
	if explored.size() != FOG_N * FOG_N:
		return
	var q := FOG_N / 4
	for rz in 4:
		for rx in 4:
			var key := "%d,%d" % [rx, rz]
			if region_rewards.has(key):
				continue
			var n := 0
			for z in range(rz * q, (rz + 1) * q):
				for x in range(rx * q, (rx + 1) * q):
					n += explored[z * FOG_N + x]
			if n >= q * q * 0.7:
				region_rewards.append(key)
				add_money(250)
				add_xp(100)
				message.emit("BÖLGE KEŞFEDİLDİ! +250 Akçe, +100 XP")
	check_achievements()


func is_explored(x: float, z: float) -> bool:
	if explored.size() != FOG_N * FOG_N:
		return false
	var ix := clampi(int((x + 64.0) / 2.0), 0, FOG_N - 1)
	var iz := clampi(int((z + 64.0) / 2.0), 0, FOG_N - 1)
	return explored[iz * FOG_N + ix] == 1

func explored_ratio() -> float:
	if explored.size() != FOG_N * FOG_N:
		return 0.0
	var n := 0
	for v in explored:
		n += v
	return n / float(FOG_N * FOG_N)

# --- Müze ---
func donate(idx: int) -> bool:
	if idx < 0 or idx >= inventory.size() or hq_level < 1:
		return false
	museum.append(inventory[idx])
	inventory.remove_at(idx)
	add_xp(25)
	check_achievements()
	inventory_changed.emit()
	save_game()
	return true

# --- Açık artırma (çevrimdışı NPC alıcılar) ---
const BIDDERS := ["Koleksiyoncu Nail", "Antikacı Feride", "Tüccar Rıza", "Müzeci Leman", "Bay Gizemli"]
const AUCTION_TIME := 90.0

func auction_slots() -> int:
	return hq_level

func start_auction(idx: int) -> bool:
	if idx < 0 or idx >= inventory.size() or auctions.size() >= auction_slots():
		return false
	var it: Dictionary = inventory[idx]
	inventory.remove_at(idx)
	var start := int(int(it["value"]) * 0.8)
	auctions.append({"item": it, "start": start, "bid": 0, "bidder": "", "left": AUCTION_TIME, "log": []})
	inventory_changed.emit()
	save_game()
	return true

## Teklifler, eşyanın değeri ve nadirliğinden türetilen bir tavan fiyata doğru yükselir.
func _tick_auctions(delta: float) -> void:
	for a in auctions.duplicate():
		a["left"] = float(a["left"]) - delta
		var it: Dictionary = a["item"]
		var rar := Catalog.rarity_of(it)
		var ceiling := int(int(it["value"]) * (1.15 + rar * 0.25 + skills["tuccar"] * 0.03))
		if randf() < delta * 0.25 and int(a["bid"]) < ceiling:
			var nb := maxi(int(a["start"]), int(a["bid"]) + maxi(5, int(int(it["value"]) * randf_range(0.03, 0.12))))
			a["bid"] = mini(nb, ceiling)
			a["bidder"] = BIDDERS[randi() % BIDDERS.size()]
			a["log"].append("%s: %d" % [a["bidder"], a["bid"]])
		if float(a["left"]) <= 0.0:
			auctions.erase(a)
			if int(a["bid"]) > 0:
				add_money(int(a["bid"]))
				unlock("artirma")
				message.emit("Açık artırma bitti: %s → %s, %d Akçe" % [it["name"], a["bidder"], a["bid"]])
			else:
				inventory.append(it)
				message.emit("Açık artırmada teklif gelmedi: %s geri döndü." % it["name"])
			inventory_changed.emit()

# --- Ekipman satın alma ---
func buy_equipment(id: String) -> String:
	if not EQUIPMENT.has(id):
		return "Bilinmeyen ürün."
	var e: Dictionary = EQUIPMENT[id]
	if not e.get("consumable", false) and equipment.has(id):
		return "Zaten sahipsin."
	if level() < int(e["level"]):
		return "Seviye %d gerekli." % e["level"]
	if money < int(e["price"]):
		return "Yeterli Akçe yok."
	money -= int(e["price"])
	if id == "battery":
		battery = 100.0
	elif id == "liftbag":
		liftbags += 1
	else:
		equipment.append(id)
	money_changed.emit()
	stats_changed.emit()
	save_game()
	return "OK"

func hq_price() -> int:
	return HQ_PRICES[hq_level] if hq_level < HQ_PRICES.size() else -1

func buy_hq() -> String:
	var p := hq_price()
	if p < 0: return "Merkez en üst seviyede."
	if level() < 3: return "Seviye 3 gerekli."
	if money < p: return "Yeterli Akçe yok."
	money -= p
	hq_level += 1
	money_changed.emit()
	save_game()
	return "OK"

# --- Hikâye ---
func story_ready() -> bool:
	if story_step >= STORY.size():
		return false
	var valuable := 0
	for it in inventory:
		if int(it["value"]) >= 50:
			valuable += 1
	match STORY[story_step]["check"]:
		"valuable3": return total_found >= 3 and (valuable >= 3 or total_found >= 6)
		"scan1": return int(stats["scan"]) >= 1
		"chamber": return chamber_open
		"puzzle": return puzzle_solved
		"legend": return found_ids.has(997)
		"museum5": return museum.size() >= 5
	return false

func claim_story() -> bool:
	if not story_ready():
		return false
	var st: Dictionary = STORY[story_step]
	add_money(int(st["money"]))
	add_xp(int(st["xp"]))
	story_step += 1
	check_achievements()
	save_game()
	return true

func sell_item(idx: int) -> int:
	if idx < 0 or idx >= inventory.size():
		return 0
	var v := Economy.price(inventory[idx])
	Economy.on_sold(inventory[idx], v)
	inventory.remove_at(idx)
	add_money(v)
	progress("sell", v)
	stats["sold"] = int(stats.get("sold", 0)) + 1
	inventory_changed.emit()
	save_game()
	return v

func sell_all() -> int:
	var total := 0
	for it in inventory:
		var p := Economy.price(it)
		Economy.on_sold(it, p)
		total += p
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
	if world != null and is_instance_valid(world) and world.sea != null:
		sea["revealed"] = encode_bytes(world.sea.revealed)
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
		"world_seed": world_seed, "battery": battery, "calibration": calibration, "sensitivity": sensitivity,
		"iron_filter": iron_filter, "equipment": equipment, "light_mode": light_mode, "hq_level": hq_level,
		"skills": skills, "achievements": achievements, "title": title, "museum": museum, "auctions": auctions,
		"set_rewards": set_rewards, "explored": Marshalls.raw_to_base64(explored.compress(FileAccess.COMPRESSION_DEFLATE)) if explored.size() > 0 else "",
		"story_step": story_step, "hint_targets": hint_targets, "legend_map": legend_map, "rival_taken": rival_taken,
		"beat_rivals": beat_rivals, "camp": camp, "atv_pos": atv_pos, "side_quest": side_quest, "earned_total": earned_total,
		"rubble_cleared": rubble_cleared, "rubble_hits": rubble_hits, "region_rewards": region_rewards, "saved_scans": saved_scans, "adventure": adventure, "adv_chain": adv_chain, "adv_used": adv_used, "drone_pois": drone_pois, "company": company, "sea": sea, "living": living, "fusion_history": fusion_history, "economy": economy, "relations": relations, "machines": machines, "civ": civ, "reputation": reputation, "merchant": merchant, "rep_quest": rep_quest, "liftbags": liftbags, "tutorial_step": tutorial_step,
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
	# Faz 3 alanları (eski kayıtlarda yoksa varsayılan)
	world_seed = int(d.get("world_seed", 0))
	battery = float(d.get("battery", 100.0))
	calibration = float(d.get("calibration", 1.0))
	sensitivity = float(d.get("sensitivity", 1.0))
	iron_filter = bool(d.get("iron_filter", false))
	equipment = d.get("equipment", [])
	light_mode = str(d.get("light_mode", "flashlight"))
	hq_level = int(d.get("hq_level", 0))
	var sk: Dictionary = d.get("skills", {})
	for k in skills.keys():
		skills[k] = int(sk.get(k, 0))
	achievements = d.get("achievements", [])
	title = str(d.get("title", ""))
	museum = d.get("museum", [])
	auctions = d.get("auctions", [])
	set_rewards = d.get("set_rewards", [])
	explored = PackedByteArray()
	var ex := str(d.get("explored", ""))
	if ex != "":
		explored = Marshalls.base64_to_raw(ex).decompress(FOG_N * FOG_N, FileAccess.COMPRESSION_DEFLATE)
	story_step = int(d.get("story_step", 0))
	hint_targets = d.get("hint_targets", []).map(func(x): return int(x))
	legend_map = bool(d.get("legend_map", false))
	rival_taken = d.get("rival_taken", []).map(func(x): return int(x))
	beat_rivals = int(d.get("beat_rivals", 0))
	camp = d.get("camp", [])
	atv_pos = d.get("atv_pos", [])
	side_quest = d.get("side_quest", {})
	earned_total = int(d.get("earned_total", money))
	rubble_cleared = bool(d.get("rubble_cleared", false))
	rubble_hits = int(d.get("rubble_hits", 0))
	region_rewards = d.get("region_rewards", [])
	saved_scans = d.get("saved_scans", [])
	adventure = d.get("adventure", {})
	adv_chain = int(d.get("adv_chain", 0))
	adv_used = d.get("adv_used", [])
	drone_pois = d.get("drone_pois", [])
	company = d.get("company", {})
	sea = d.get("sea", {})
	living = d.get("living", {})
	fusion_history = d.get("fusion_history", [])
	economy = d.get("economy", {})
	relations = d.get("relations", {})
	machines = d.get("machines", {})
	civ = d.get("civ", {})
	reputation = int(d.get("reputation", 0))
	merchant = d.get("merchant", {})
	rep_quest = d.get("rep_quest", {})
	liftbags = int(d.get("liftbags", 0))
	tutorial_step = int(d.get("tutorial_step", -1))
	if int(d.get("version", 1)) < 3:
		earned_total = money
	loaded = true


func encode_bytes(b: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(b.compress(FileAccess.COMPRESSION_DEFLATE))


func decode_bytes(s: String, expected: int) -> PackedByteArray:
	if s != "":
		var dec := Marshalls.base64_to_raw(s).decompress(expected, FileAccess.COMPRESSION_DEFLATE)
		if dec.size() == expected:
			return dec
	var z := PackedByteArray()
	z.resize(expected)
	return z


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
	upgrades = {"shovel": 0, "scanner": 0, "drone": 0, "dalis": 0}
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
	durability = {"detector": 100.0, "shovel": 100.0, "pickaxe": 100.0, "gradiometer": 100.0, "breaker": 100.0, "excavator": 100.0}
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
	world_seed = randi() % 900000 + 1   # her yeni oyunda farklı hazine konumları
	battery = 100.0
	calibration = 1.0
	sensitivity = 1.0
	iron_filter = false
	equipment = []
	light_mode = "flashlight"
	hq_level = 0
	skills = {"kazici": 0, "dedektor": 0, "tuccar": 0, "dayaniklilik": 0, "kasif": 0}
	achievements = []
	title = ""
	museum = []
	auctions = []
	set_rewards = []
	explored = PackedByteArray()
	story_step = 0
	hint_targets = []
	legend_map = false
	rival_taken = []
	beat_rivals = 0
	camp = []
	atv_pos = []
	side_quest = {}
	earned_total = 0
	rubble_cleared = false
	rubble_hits = 0
	region_rewards = []
	saved_scans = []
	adventure = {}
	adv_chain = 0
	adv_used = []
	drone_pois = []
	company = {}
	sea = {}
	living = {}
	fusion_history = []
	economy = {}
	relations = {}
	machines = {}
	civ = {}
	reputation = 0
	merchant = {}
	rep_quest = {}
	liftbags = 0
	tutorial_step = 0
	assist_mul = 1.0
	loaded = false
	world = null
	player = null
	refresh_daily()
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
