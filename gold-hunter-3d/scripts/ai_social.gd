class_name AISocial
extends RefCounted
## Yapay zekâ karakterleri (Faz 5, çevrimdışı): zamanla değişen ilişkiler, itibar ve itibara bağlı
## görevler, duruma göre değişen diyaloglar, günlük rutinler, kendi kararını veren tüccar ve rakipler
## için davranış ağacı (BT). Hiçbir dış servis kullanılmaz; tamamı kural tabanlı oyun içi yapay zekâ.

const MOODS := [[-60, "Düşman"], [-20, "Soğuk"], [20, "Nötr"], [60, "Dost"], [101, "Müttefik"]]
const REP_TIERS := [[0, "Yeni kâşif"], [20, "Tanınan kâşif"], [50, "Güvenilir kâşif"], [90, "Efsanevi kâşif"]]
## Günlük rutin: [başlangıç saati, yer anahtarı]
const ROUTINES := {
	"Tüccar Selim": [[0.0, "hut"], [8.0, "shop"], [18.0, "harbor"], [22.0, "hut"]],
	"Profesör Ayla": [[0.0, "hq"], [7.0, "ruins"], [12.0, "camp"], [20.0, "hq"]],
}

# ------------------------------------------------------------ ilişki / itibar
static func rel(name: String) -> int:
	return int(GameState.relations.get(name, 0))

static func change(name: String, d: int) -> void:
	GameState.relations[name] = clampi(rel(name) + d, -100, 100)

static func mood(name: String) -> String:
	var v := rel(name)
	for m in MOODS:
		if v < int(m[0]):
			return m[1]
	return "Müttefik"

static func rep_title() -> String:
	var t := "Yeni kâşif"
	for r in REP_TIERS:
		if GameState.reputation >= int(r[0]):
			t = r[1]
	return t

static func add_rep(d: int) -> void:
	GameState.reputation = clampi(GameState.reputation + d, 0, 200)

## Günlük: ilişkiler yavaşça nötre döner (unutma), tüccar kararlarını verir
static func new_day(npcs) -> Array:
	var msgs := []
	for k in GameState.relations.keys():
		if str(k).begins_with("_"):
			continue
		var v := rel(k)
		GameState.relations[k] = v - signi(v) if absi(v) > 0 else 0
	msgs.append_array(merchant_decide())
	return msgs


# ------------------------------------------------------------ tüccar kararları
## Tüccar piyasaya, kasasına ve oyuncuyla ilişkisine bakarak kendi kararını verir:
## hangi kategoriyi aradığı (prim), kâr marjı, nerede durduğu
static func merchant_decide() -> Array:
	var md: Dictionary = GameState.merchant
	if md.is_empty():
		md["cash"] = 6000
	var ec := Economy.e()
	var best := "eser"
	var bv := -1.0
	for k in Economy.CATS:
		if k == "hurda":
			continue
		if float(ec["idx"][k]) > bv:
			bv = float(ec["idx"][k])
			best = k
	md["wanted"] = best
	md["margin"] = clampf(0.75 + rel("Tüccar Selim") * 0.0015, 0.6, 0.95)   # oyuncuya teklif oranı
	md["cash"] = int(md["cash"]) + 400                                        # günlük ciro
	md["at_harbor"] = best == "deniz"
	GameState.merchant = md
	return ["Tüccar Selim bugün %s arıyor (prim +%%20)." % Economy.CATS[best]]

static func merchant_offer(it: Dictionary) -> int:
	var md: Dictionary = GameState.merchant
	if md.is_empty():
		merchant_decide()
		md = GameState.merchant
	var p := float(Economy.price(it)) * float(md["margin"])
	if Economy.category(it) == md.get("wanted", ""):
		p *= 1.2
	return mini(int(p), int(md["cash"]))

static func sell_to_merchant(idx: int) -> String:
	if idx < 0 or idx >= GameState.inventory.size():
		return "Satılacak eşya yok."
	var it: Dictionary = GameState.inventory[idx]
	var offer := merchant_offer(it)
	if offer <= 0:
		return "Selim: \"Kasam boş, yarın gel.\""
	GameState.merchant["cash"] = int(GameState.merchant["cash"]) - offer
	GameState.inventory.remove_at(idx)
	GameState.add_money(offer)
	GameState.inventory_changed.emit()
	change("Tüccar Selim", 3)
	add_rep(1)
	return "Selim %s için %d Akçe ödedi. (ilişki: %s)" % [it["name"], offer, mood("Tüccar Selim")]

static func give_gift(name: String) -> String:
	if GameState.inventory.is_empty():
		return "Verecek hediyen yok."
	var ci := 0
	for i in GameState.inventory.size():
		if int(GameState.inventory[i]["value"]) < int(GameState.inventory[ci]["value"]):
			ci = i
	var it: Dictionary = GameState.inventory[ci]
	GameState.inventory.remove_at(ci)
	GameState.inventory_changed.emit()
	var d := clampi(4 + int(it["value"]) / 60, 4, 20)
	change(name, d)
	return "%s hediyeni aldı: %s (+%d ilişki → %s)" % [name, it["name"], d, mood(name)]


# ------------------------------------------------------------ itibar görevleri
static func rep_quest_offer() -> Dictionary:
	var r := GameState.reputation
	if r >= 50:
		return {"type": "rare", "text": "Epik ya da efsanevi bir eser bul ve getir", "money": 3000, "rep": 15}
	if r >= 20:
		return {"type": "deliver", "text": "Profesöre incelemesi için bir antik eser teslim et", "money": 1200, "rep": 10}
	return {"type": "find_n", "n": 3, "text": "3 yeni buluntu çıkar", "money": 400, "rep": 6}

static func start_rep_quest() -> String:
	var q := rep_quest_offer()
	q["start"] = GameState.total_found
	GameState.rep_quest = q
	return "Yeni itibar görevi: " + q["text"]

static func rep_quest_ready() -> bool:
	var q: Dictionary = GameState.rep_quest
	if q.is_empty():
		return false
	match q["type"]:
		"find_n":
			return GameState.total_found - int(q["start"]) >= int(q["n"])
		"deliver":
			for it in GameState.inventory:
				if str(it.get("kind", "")) == "eser":
					return true
		"rare":
			for it in GameState.inventory:
				if int(it.get("rarity", 0)) >= 2:
					return true
	return false

static func claim_rep_quest() -> String:
	if not rep_quest_ready():
		return "Henüz tamamlanmadı."
	var q: Dictionary = GameState.rep_quest
	if q["type"] in ["deliver", "rare"]:
		for i in GameState.inventory.size():
			var it: Dictionary = GameState.inventory[i]
			if (q["type"] == "deliver" and str(it.get("kind", "")) == "eser") or (q["type"] == "rare" and int(it.get("rarity", 0)) >= 2):
				GameState.inventory.remove_at(i)
				GameState.inventory_changed.emit()
				break
	GameState.add_money(int(q["money"]))
	add_rep(int(q["rep"]))
	change("Profesör Ayla", 8)
	GameState.rep_quest = {}
	return "Görev tamam! +%d Akçe, itibar +%d (%s)" % [int(q["money"]), int(q["rep"]), rep_title()]


# ------------------------------------------------------------ dinamik diyalog
## Duruma göre cümle: ilişki, saat, hava, mevsim, son olaylar, itibar
static func line(name: String, kind: String, main) -> String:
	var parts := []
	var m := mood(name)
	match m:
		"Düşman": parts.append("Yine mi sen? Yolumdan çekil.")
		"Soğuk": parts.append("Hmm. Ne istiyorsun?")
		"Dost": parts.append("Ooo, dostum! Seni görmek güzel.")
		"Müttefik": parts.append("Ortağım! Sana her zaman yardım ederim.")
		_: parts.append("Merhaba.")
	var tod := GameState.time_of_day
	if tod < 6.0 or tod > 21.0:
		parts.append("Bu saatte dışarıda ne işin var?")
	var w := GameState.weather
	if w in ["yagmur", "firtina"]:
		parts.append("Bu yağmurda çukurlar suyla dolar, dikkat et.")
	elif w in ["kar", "tipi"]:
		parts.append("Toprak dondu, kazmak zor olacak.")
	elif w == "kum":
		parts.append("Kum fırtınasında cihaz kalibrasyonu bozulur.")
	var L: Dictionary = GameState.living
	var ev: Array = L.get("events", [])
	if not ev.is_empty() and int(ev[-1].get("day", -9)) >= int(L.get("day", 0)) - 1:
		parts.append("Dünkü depremi hissettin mi? Yerde yeni yarıklar açılmış!")
	if kind == "merchant" and not GameState.merchant.is_empty():
		parts.append("Bugün %s arıyorum, iyi fiyat veririm." % Economy.CATS.get(GameState.merchant.get("wanted", "eser"), "eser"))
	if kind == "professor" and GameState.reputation >= 50:
		parts.append("Akademi senin adını konuşuyor, %s." % rep_title().to_lower())
	return " ".join(parts)


# ------------------------------------------------------------ günlük rutin
static func place_pos(key: String, main) -> Vector2:
	match key:
		"hut": return World.HUT + Vector2(1.5, 1.0)
		"shop": return World.HUT + Vector2(3.0, 2.5)
		"harbor":
			var h: Vector3 = main.world.harbor_pos()
			return Vector2(h.x + 2.0, h.z + 2.0)
		"ruins": return World.RUIN_CENTER + Vector2(4.0, 3.0)
		"camp": return World.SPAWN + Vector2(3.5, 2.5)
		"hq": return Vehicles.HQ_POS + Vector2(3.0, 0.0)
	return World.SPAWN

static func routine_key(name: String, tod: float) -> String:
	var r: Array = ROUTINES.get(name, [])
	var key := ""
	for e in r:
		if tod >= float(e[0]):
			key = e[1]
	if name == "Tüccar Selim" and GameState.merchant.get("at_harbor", false) and key == "shop":
		key = "harbor"         # tüccarın kendi kararı: deniz buluntusu arıyorsa limanda
	return key


# ------------------------------------------------------------ davranış ağacı
## Basit davranış ağacı: Selector (ilk başarılı), Sequence (hepsi başarılı), Koşul, Eylem
class BT:
	const OK := 0
	const FAIL := 1
	var kind := ""
	var kids: Array = []
	var fn: Callable
	static func sel(k: Array) -> BT:
		var b := BT.new()
		b.kind = "sel"
		b.kids = k
		return b
	static func seq(k: Array) -> BT:
		var b := BT.new()
		b.kind = "seq"
		b.kids = k
		return b
	static func leaf(f: Callable) -> BT:
		var b := BT.new()
		b.kind = "leaf"
		b.fn = f
		return b
	func tick(ctx: Dictionary) -> int:
		match kind:
			"sel":
				for k in kids:
					if k.tick(ctx) == OK:
						return OK
				return FAIL
			"seq":
				for k in kids:
					if k.tick(ctx) != OK:
						return FAIL
				return OK
		return OK if fn.call(ctx) else FAIL

## Rakip ağacı: gece uyu (aceleci değilse) → oyuncuya düşmansa hedefinden uzak dur →
## dostsa yakındaki hedefi oyuncuya bırak → normal davranış (npcs._rival_step)
static func rival_tree() -> BT:
	return BT.sel([
		BT.seq([BT.leaf(func(c): return c["night"] and c["r"]["personality"] != "aceleci ve açgözlü"),
			BT.leaf(func(c):
				c["r"]["mode"] = "sleep"
				return true)]),
		BT.seq([BT.leaf(func(c): return c["rel"] >= 60 and c["player_near_target"]),
			BT.leaf(func(c):
				c["r"]["mode"] = "yield"
				return true)]),
		BT.seq([BT.leaf(func(c): return c["rel"] <= -60 and c["player_dist"] < 6.0),
			BT.leaf(func(c):
				c["r"]["mode"] = "taunt"
				return true)]),
		BT.leaf(func(c):
			c["r"]["mode"] = "work"
			return true),
	])
