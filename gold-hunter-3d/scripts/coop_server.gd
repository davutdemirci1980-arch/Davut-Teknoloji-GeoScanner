class_name CoopServer
extends RefCounted
## ORTAK KEŞİF ALTYAPISI (2–4 oyuncu) — SADECE SUNUCU TARAFI DOĞRULAMA MANTIĞI.
## Bu sınıf yetkili (authoritative) sunucunun kurallarını içerir: parti/davet kodu, ortak kazı,
## hedef sahiplenme, hazine paylaşımı, oyuncular arası takas ve hile önleme kontrolleri.
## DİKKAT: Ağ katmanı ve çalışan bir sunucu YOKTUR. Oyunda çok oyunculu mod sunulmaz;
## bu kod yalnızca otomatik testlerle doğrulanır ve ileride bir sunucuya taşınmak üzere yazılmıştır.

const MAX_PLAYERS := 4
const DIG_REACH := 3.0
const DIG_COOLDOWN := 0.3
const MAX_SPEED := 13.0       # m/s (ATV dahil) — üstü ışınlanma hilesi sayılır

var world: World
var parties := {}             # code → {host, members: [pid]}
var players := {}             # pid → {party, pos, t, last_dig, inventory: [], money}
var claimed := {}             # target id → pid
var trades := {}              # trade id → {a, b, item_a, item_b, ok_a, ok_b}
var _trade_seq := 0
var events: Array = []


func _init(w: World = null) -> void:
	world = w


func _reject(msg: String) -> Dictionary:
	events.append("RED: " + msg)
	return {"ok": false, "error": msg}


func register(pid: String, pos: Vector3, now: float) -> void:
	players[pid] = {"party": "", "pos": pos, "t": now, "last_dig": -99.0, "inventory": [], "money": 0}


func create_party(pid: String) -> String:
	var code := "%06d" % (abs(hash(pid + str(parties.size()))) % 1000000)
	parties[code] = {"host": pid, "members": [pid]}
	players[pid]["party"] = code
	return code


func join(code: String, pid: String) -> Dictionary:
	if not parties.has(code):
		return _reject("Geçersiz davet kodu")
	var p: Dictionary = parties[code]
	if p["members"].size() >= MAX_PLAYERS:
		return _reject("Parti dolu (en fazla %d)" % MAX_PLAYERS)
	if p["members"].has(pid):
		return _reject("Zaten partide")
	p["members"].append(pid)
	players[pid]["party"] = code
	return {"ok": true}


## Konum güncellemesi: hız sınırı ile ışınlanma hilesi engellenir
func move(pid: String, pos: Vector3, now: float) -> Dictionary:
	var pl: Dictionary = players[pid]
	var dt := maxf(0.001, now - float(pl["t"]))
	var d := Vector2(pos.x - pl["pos"].x, pos.z - pl["pos"].z).length()
	if d / dt > MAX_SPEED:
		return _reject("Hız ihlali (%.1f m/s)" % (d / dt))
	pl["pos"] = pos
	pl["t"] = now
	return {"ok": true}


## Ortak kazı isteği: menzil ve hız sınırı sunucuda kontrol edilir
func dig(pid: String, at: Vector3, now: float) -> Dictionary:
	var pl: Dictionary = players[pid]
	if Vector2(at.x - pl["pos"].x, at.z - pl["pos"].z).length() > DIG_REACH:
		return _reject("Kazı noktası oyuncuya çok uzak")
	if now - float(pl["last_dig"]) < DIG_COOLDOWN:
		return _reject("Kazı hızı sınırı")
	pl["last_dig"] = now
	return {"ok": true}


## Hedef sahiplenme: hedef gerçekten var mı, yeterince derin kazıldı mı, oyuncu yakında mı?
func claim(pid: String, target_id: int) -> Dictionary:
	if claimed.has(target_id):
		return _reject("Hedef zaten alındı")
	var t = null
	for x in world.targets:
		if int(x["id"]) == target_id:
			t = x
	if t == null:
		return _reject("Böyle bir hedef yok")
	var pl: Dictionary = players[pid]
	if Vector2(t["x"] - pl["pos"].x, t["z"] - pl["pos"].z).length() > DIG_REACH:
		return _reject("Hedefe uzak")
	if world.hole_depth_at(t["x"], t["z"]) < float(t["depth"]) - 0.2:
		return _reject("Hedef derinliğine inilmedi")
	claimed[target_id] = pid
	return {"ok": true, "target": t}


## Hazine paylaşımı: değer partideki oyunculara eşit bölünür, artan host'a gider
func share(pid: String, value: int) -> Dictionary:
	var code: String = players[pid]["party"]
	if code == "":
		players[pid]["money"] += value
		return {"ok": true, "each": value}
	var mem: Array = parties[code]["members"]
	var each := value / mem.size()
	for m in mem:
		players[m]["money"] += each
	players[parties[code]["host"]]["money"] += value - each * mem.size()
	return {"ok": true, "each": each}


func offer_trade(a: String, b: String, item_a: int, item_b: int) -> Dictionary:
	if players[a]["party"] == "" or players[a]["party"] != players[b]["party"]:
		return _reject("Takas yalnızca aynı partideki oyuncular arasında")
	if item_a < 0 or item_a >= players[a]["inventory"].size() or item_b < 0 or item_b >= players[b]["inventory"].size():
		return _reject("Eşya sahipliği doğrulanamadı")
	_trade_seq += 1
	trades[_trade_seq] = {"a": a, "b": b, "item_a": players[a]["inventory"][item_a], "item_b": players[b]["inventory"][item_b],
		"ok_a": true, "ok_b": false}
	return {"ok": true, "id": _trade_seq}


## Takas iki taraf onaylayınca ve eşyalar hâlâ sahiplerindeyse atomik olarak yapılır
func accept_trade(id: int, pid: String) -> Dictionary:
	if not trades.has(id):
		return _reject("Takas yok")
	var tr: Dictionary = trades[id]
	if pid != tr["b"]:
		return _reject("Bu takası yalnızca karşı taraf onaylayabilir")
	var ia: Array = players[tr["a"]]["inventory"]
	var ib: Array = players[tr["b"]]["inventory"]
	if not ia.has(tr["item_a"]) or not ib.has(tr["item_b"]):
		trades.erase(id)
		return _reject("Eşya artık sahibinde değil (çift harcama engellendi)")
	ia.erase(tr["item_a"])
	ib.erase(tr["item_b"])
	ia.append(tr["item_b"])
	ib.append(tr["item_a"])
	trades.erase(id)
	return {"ok": true}
