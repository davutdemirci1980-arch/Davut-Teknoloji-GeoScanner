class_name Economy
extends RefCounted
## Dinamik ekonomi (Faz 5, kurgusal): kategori bazlı piyasa fiyatları (günlük dalgalanma + oyuncunun
## arzı fiyatı düşürür + olay şokları), bölgesel ticaret merkezleri, bölge yatırımları, oyuncunun kendi
## dedektör modelleri (tasarım → üretim → satış, rakip şirketlerle pazar payı rekabeti) ve günlük
## gelir / gider / şirket değeri geçmişi (grafikler için). Veri GameState.economy'de saklanır.

const CATS := {"altin": "Altın", "gumus": "Gümüş", "bakir": "Bakır/Bronz", "eser": "Antik eser", "deniz": "Deniz buluntusu", "hurda": "Hurda metal"}
const HUBS := {
	"vadi": {"name": "Vadi Pazarı", "fee": 0.0, "bonus": {}, "req": "", "desc": "Yerel pazar, komisyon yok"},
	"liman": {"name": "Liman Borsası", "fee": 0.05, "bonus": {"deniz": 0.25, "gumus": 0.1}, "req": "tekne", "desc": "Deniz buluntularına +%25 (tekne gerekir)"},
	"baskent": {"name": "Başkent Müzayede Evi", "fee": 0.08, "bonus": {"eser": 0.3, "altin": 0.15}, "req": "lvl8", "desc": "Eser +%30, altın +%15 (seviye 8)"},
}
const REGIONS := {
	"vadi": {"name": "Kayıp Vadi", "cost": 3000, "ret": 0.012},
	"liman": {"name": "Göl Limanı", "cost": 5000, "ret": 0.016},
	"col": {"name": "Kızıl Çöl", "cost": 8000, "ret": 0.022},
}
const COILS := {"dd": ["DD bobin", 1.0, 180], "konsantrik": ["Konsantrik", 0.9, 140], "buyuk": ["Büyük derin bobin", 1.25, 260]}
const FREQS := {"vlf": ["VLF 14 kHz", 1.0, 0], "cok": ["Çoklu frekans", 1.3, 220], "pi": ["Darbe indüksiyon (PI)", 1.2, 160]}
const BODIES := {"plastik": ["Plastik gövde", 0.9, 60], "karbon": ["Karbon gövde", 1.15, 200]}
const HISTORY := 30


static func e() -> Dictionary:
	if GameState.economy.is_empty():
		GameState.economy = fresh()
	return GameState.economy

static func fresh() -> Dictionary:
	var idx := {}
	for k in CATS:
		idx[k] = 1.0
	return {"idx": idx, "idx_hist": [], "supply": {}, "hub": "vadi", "inv": {}, "models": [], "share": 0.0,
		"hist": [], "day": 0, "event": "", "income_today": 0, "expense_today": 0}

static func category(it: Dictionary) -> String:
	var n := str(it.get("name", ""))
	var kind := str(it.get("kind", ""))
	if kind == "deniz":
		return "deniz"
	if int(it.get("value", 0)) < 10:
		return "hurda"
	if kind == "eser":
		return "eser"
	if "Altın" in n:
		return "altin"
	if "Gümüş" in n:
		return "gumus"
	if "Bronz" in n or "Bakır" in n:
		return "bakir"
	return "eser" if int(it.get("value", 0)) >= 200 else "hurda"

static func hub_ok(h: String) -> bool:
	var req: String = HUBS[h]["req"]
	if req == "":
		return true
	if req == "lvl8":
		return GameState.level() >= 8
	return GameState.has_eq(req)

static func region_bonus(cat: String) -> float:
	var inv: Dictionary = e()["inv"]
	var b := 0.0
	if cat == "deniz":
		b += int(inv.get("liman", 0)) * 0.03
	if cat in ["altin", "eser"]:
		b += int(inv.get("col", 0)) * 0.02
	b += int(inv.get("vadi", 0)) * 0.01
	return b

## Bir eşyanın şu anki satış fiyatı: taban × piyasa endeksi × (1 + bonuslar + merkez) × (1 − komisyon)
static func price(it: Dictionary) -> int:
	var cat := category(it)
	var h: Dictionary = HUBS[e()["hub"]]
	var mul: float = float(e()["idx"].get(cat, 1.0))
	mul *= 1.0 + GameState.sell_bonus() + float(h["bonus"].get(cat, 0.0)) + region_bonus(cat)
	mul *= 1.0 - float(h["fee"])
	return maxi(1, int(int(it["value"]) * mul))

## Satış piyasayı etkiler: aynı kategoride çok satış fiyatı geçici düşürür
## Gelir/gider kaydı (GameState.add_money her para hareketinde çağırır)
static func record(v: int) -> void:
	if GameState.economy.is_empty():
		return
	if v > 0:
		GameState.economy["income_today"] = int(GameState.economy["income_today"]) + v
	else:
		GameState.economy["expense_today"] = int(GameState.economy["expense_today"]) - v


static func on_sold(it: Dictionary, amount: int) -> void:
	var cat := category(it)
	var ec := e()
	var sup: Dictionary = ec["supply"]
	sup[cat] = float(sup.get(cat, 0.0)) + float(amount)
	ec["idx"][cat] = maxf(0.55, float(ec["idx"][cat]) - minf(0.08, amount / 40000.0))

static func set_hub(h: String) -> String:
	if not HUBS.has(h):
		return "Bilinmeyen merkez"
	if not hub_ok(h):
		return "%s için koşul: %s" % [HUBS[h]["name"], HUBS[h]["desc"]]
	e()["hub"] = h
	return "Satışlar artık %s üzerinden." % HUBS[h]["name"]

static func invest(r: String) -> String:
	var ec := e()
	var lv := int(ec["inv"].get(r, 0))
	if lv >= 5:
		return "Bu bölgede en üst yatırım seviyesindesin."
	var cost := int(REGIONS[r]["cost"]) * (lv + 1)
	if GameState.money < cost:
		return "Yetersiz Akçe (%d gerekli)." % cost
	GameState.add_money(-cost)
	ec["inv"][r] = lv + 1
	return "%s yatırımı seviye %d (−%d Akçe)." % [REGIONS[r]["name"], lv + 1, cost]

static func invest_value() -> int:
	var v := 0
	for r in e()["inv"]:
		for l in int(e()["inv"][r]):
			v += int(REGIONS[r]["cost"]) * (l + 1)
	return v

## Kendi dedektör modelini tasarla (Ar-Ge tamamlanmış olmalı: en az bir Company Ar-Ge'si)
static func design_cost(coil: String, freq: String, body: String) -> int:
	return 2500 + int(COILS[coil][2]) * 5 + int(FREQS[freq][2]) * 5 + int(BODIES[body][2]) * 5

static func model_quality(coil: String, freq: String, body: String) -> float:
	return float(COILS[coil][1]) * float(FREQS[freq][1]) * float(BODIES[body][1])

static func design(name: String, coil: String, freq: String, body: String) -> String:
	if Company.c()["rnd_done"].is_empty():
		return "Önce şirket Ar-Ge'sinde en az bir proje tamamla."
	var ec := e()
	if ec["models"].size() >= 3:
		return "En çok 3 model üretilebilir."
	var cost := design_cost(coil, freq, body)
	if GameState.money < cost:
		return "Yetersiz Akçe (%d gerekli)." % cost
	GameState.add_money(-cost)
	var unit := int(COILS[coil][2]) + int(FREQS[freq][2]) + int(BODIES[body][2]) + 120
	var q := model_quality(coil, freq, body)
	ec["models"].append({"name": name, "coil": coil, "freq": freq, "body": body, "q": q, "unit_cost": unit,
		"price": int(unit * 1.6), "sold": 0})
	return "%s tasarlandı (kalite %.2f, birim maliyet %d Akçe)." % [name, q, unit]

static func set_model_price(i: int, p: int) -> void:
	e()["models"][i]["price"] = clampi(p, 50, 20000)

## Günlük talep: kalite ve fiyat oranı; rakip şirketler pazar payı alır
static func model_demand(m: Dictionary, rng: RandomNumberGenerator) -> int:
	var ratio := float(m["price"]) / float(m["unit_cost"])
	var base := 6.0 * float(m["q"]) * clampf(2.2 - ratio * 0.75, 0.0, 2.0)
	var rival_pressure := 0.0
	for r in Company.c()["rivals"]:
		rival_pressure += float(r[1]) / 60000.0
	base *= clampf(1.2 - rival_pressure * 0.3, 0.3, 1.2)
	return maxi(0, int(base * rng.randf_range(0.7, 1.3)))


## Günlük işlem (yaşayan dünya gün dönümünde)
static func new_day(day: int) -> Array:
	var ec := e()
	var msgs := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(GameState.world_seed * 7 + day)
	# piyasa: ortalamaya dönen rastgele yürüyüş + arz etkisinin sönmesi + olaylar
	ec["event"] = ""
	var ev := rng.randf()
	var shock_cat := ""
	if ev < 0.12:
		shock_cat = CATS.keys()[rng.randi() % CATS.size()]
		ec["event"] = "%s talebi patladı (+%%25)" % CATS[shock_cat]
	elif ev < 0.2:
		shock_cat = CATS.keys()[rng.randi() % CATS.size()]
		ec["event"] = "%s piyasası durgun (−%%20)" % CATS[shock_cat]
	for k in CATS:
		var v := float(ec["idx"][k])
		v += (1.0 - v) * 0.15 + rng.randf_range(-0.06, 0.06)
		if k == shock_cat:
			v *= 1.25 if ev < 0.12 else 0.8
		ec["idx"][k] = clampf(v, 0.55, 1.6)
	ec["supply"] = {}
	if ec["event"] != "":
		msgs.append("Piyasa: " + ec["event"])
	var snap := {}
	for k in CATS:
		snap[k] = snappedf(ec["idx"][k], 0.01)
	ec["idx_hist"].append(snap)
	# yatırım getirisi
	var ret := 0
	for r in ec["inv"]:
		ret += int(int(REGIONS[r]["cost"]) * float(REGIONS[r]["ret"]) * int(ec["inv"][r]))
	if ret > 0:
		GameState.add_money(ret)
	# kendi modellerin üretim ve satışı
	var units_total := 0
	for m in ec["models"]:
		var n := model_demand(m, rng)
		var profit := n * (int(m["price"]) - int(m["unit_cost"]))
		m["sold"] = int(m["sold"]) + n
		units_total += n
		GameState.add_money(profit)
	if not ec["models"].is_empty():
		msgs.append("Cihaz satışı: %d adet" % units_total)
	# pazar payı: senin satışların / (senin + rakiplerin tahmini)
	var rival_units := 0.0
	for r in Company.c()["rivals"]:
		r[1] = int(int(r[1]) * (1.0 + (float(ec["idx"]["altin"]) - 1.0) * 0.02))
		rival_units += float(r[1]) / 1500.0
	ec["share"] = snappedf(units_total / maxf(units_total + rival_units, 1.0), 0.001)
	# geçmiş (grafikler)
	ec["hist"].append({"day": day, "inc": int(ec["income_today"]), "exp": int(ec["expense_today"]),
		"value": Company.company_value() + invest_value()})
	while ec["hist"].size() > HISTORY:
		ec["hist"].pop_front()
	while ec["idx_hist"].size() > HISTORY:
		ec["idx_hist"].pop_front()
	ec["income_today"] = 0
	ec["expense_today"] = 0
	ec["day"] = day
	return msgs
