class_name QuestEngine
extends RefCounted
## Prosedürel macera motoru (çevrimdışı). Her zincir dünyadaki GERÇEK, bulunmamış bir hedefe
## dayanır ve dört adımdan oluşur:
##   0 Şifreli mektup  → oyuncu şifreyi (Kaydırma / Ayna / Sayı) çözer, ipucu açılır
##   1 Eski harita     → karargâha göre yön ve adım; oyuncu alana ulaşınca ilerler
##   2 Seçim           → "Profesöre bildir" (+XP, güvenli) / "Gizli tut" (×1.6 Akçe, ama 240 sn içinde kazılmazsa rakip kapar)
##   3 Kazı            → hedef bulununca ödül, sonraki zincir üretilir
## Kullanılan hedefler ve metin kombinasyonları tekrar edilmez. Her şey kurgusaldır.

const ALPHA := "ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZ"
const DIRS := ["KUZEY", "KUZEYDOĞU", "DOĞU", "GÜNEYDOĞU", "GÜNEY", "GÜNEYBATI", "BATI", "KUZEYBATI"]
const SENDERS := ["Yaşlı Kâtip Nuri", "Kervancı Selma", "Gezgin Rahip Toma", "Kayıp Kaşif Ferit", "Demirci Usta Halil", "Kalecinin Kızı Leyla"]
const OPENINGS := ["Bu mektubu bulan kişi sırrımı taşımalı.", "Yıllardır sakladığım yeri artık açıklıyorum.",
	"Peşimdekiler var; izi yalnız sen sürebilirsin.", "Atalarımızın emanetini toprağa gömdük.", "Harita yandı, ama yolu ezberledim."]
const SECRET_TIME := 240.0
const REACH := 7.0

var main
var world: World


func _init(m = null) -> void:
	main = m
	if m != null:
		world = m.world


static func letter_index(ch: String) -> int:
	return ALPHA.find(ch)


static func caesar(text: String, shift: int) -> String:
	var out := ""
	for ch in text:
		var i := ALPHA.find(ch)
		out += ch if i < 0 else ALPHA[posmod(i + shift, ALPHA.length())]
	return out


static func atbash(text: String) -> String:
	var out := ""
	for ch in text:
		var i := ALPHA.find(ch)
		out += ch if i < 0 else ALPHA[ALPHA.length() - 1 - i]
	return out


static func to_numbers(text: String) -> String:
	var parts := PackedStringArray()
	for word in text.split(" "):
		var w := PackedStringArray()
		for ch in word:
			var i := ALPHA.find(ch)
			w.append(str(i + 1) if i >= 0 else ch)
		parts.append("-".join(w))
	return " / ".join(parts)


static func from_numbers(text: String) -> String:
	var words := PackedStringArray()
	for part in text.split(" / "):
		var w := ""
		for n in part.split("-"):
			w += ALPHA[int(n) - 1] if n.is_valid_int() and int(n) >= 1 and int(n) <= ALPHA.length() else n
		words.append(w)
	return " ".join(words)


static func encode(plain: String, method: String, shift: int) -> String:
	match method:
		"caesar": return caesar(plain, shift)
		"atbash": return atbash(plain)
		"number": return to_numbers(plain)
	return plain


static func decode(cipher: String, method: String, shift: int) -> String:
	match method:
		"caesar": return caesar(cipher, -shift)
		"atbash": return atbash(cipher)
		"number": return from_numbers(cipher)
	return cipher


## Yeni zincir üret. Uygun hedef yoksa boş sözlük döner.
func generate() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(GameState.world_seed * 7919 + GameState.adv_chain * 104729 + 17)
	var hq := Vehicles.HQ_POS
	var cands := []
	for t in world.targets:
		if t["found"] or not Npcs.VALUABLE.has(t["type"]) or GameState.adv_used.has(int(t["id"])):
			continue
		if GameState.side_quest.get("id", -1) == int(t["id"]):
			continue
		var d := Vector2(t["x"] - hq.x, t["z"] - hq.y).length()
		if d > 10.0 and d < 90.0:
			cands.append(t)
	if cands.is_empty():
		return {}
	var t: Dictionary = cands[rng.randi() % cands.size()]
	var dx: float = t["x"] - hq.x
	var dz: float = t["z"] - hq.y
	var ang := atan2(dx, -dz)
	var di := int(round(fposmod(ang, TAU) / (TAU / 8.0))) % 8
	var steps := int(round(Vector2(dx, dz).length()))
	var plain := "KARARGAHTAN %s YÖNÜNE %s ADIM" % [DIRS[di], _num_word(steps)]
	var methods := ["caesar", "atbash", "number"]
	var method: String = methods[(GameState.adv_chain + rng.randi() % 2) % 3]
	var shift := rng.randi_range(3, 25)
	var sender: String = SENDERS[(GameState.adv_chain + rng.randi() % SENDERS.size()) % SENDERS.size()]
	var opening: String = OPENINGS[rng.randi() % OPENINGS.size()]
	return {"id": int(t["id"]), "step": 0, "method": method, "shift": shift, "plain": plain,
		"cipher": encode(plain, method, shift), "sender": sender, "opening": opening, "steps": steps,
		"dir": di, "choice": "", "timer": 0.0, "title": "Bölüm %d: %s'in mektubu" % [GameState.adv_chain + 1, sender],
		"map_seed": rng.randi()}


## Sayıyı Türkçe büyük harf kelimeye çevirir (0–199): şifre yalnız harflerden oluşsun diye
static func _num_word(n: int) -> String:
	var ones := ["", "BİR", "İKİ", "ÜÇ", "DÖRT", "BEŞ", "ALTI", "YEDİ", "SEKİZ", "DOKUZ"]
	var tens := ["", "ON", "YİRMİ", "OTUZ", "KIRK", "ELLİ", "ALTMIŞ", "YETMİŞ", "SEKSEN", "DOKSAN"]
	n = clampi(n, 0, 199)
	var s := PackedStringArray()
	if n >= 100:
		s.append("YÜZ")
		n -= 100
	if n >= 10:
		s.append(tens[n / 10])
	if n % 10 > 0:
		s.append(ones[n % 10])
	return " ".join(s) if not s.is_empty() else "SIFIR"


func ensure() -> void:
	if GameState.adventure.is_empty() or target() == null:
		GameState.adventure = generate()


func target() -> Variant:
	var a: Dictionary = GameState.adventure
	if a.is_empty():
		return null
	for t in world.targets:
		if int(t["id"]) == int(a["id"]):
			return t
	return null


## Oyuncunun önerdiği çözümü dener
func try_solve(method: String, shift: int) -> bool:
	var a: Dictionary = GameState.adventure
	if a.is_empty() or int(a["step"]) != 0:
		return false
	if decode(a["cipher"], method, shift) != a["plain"]:
		return false
	a["step"] = 1
	GameState.add_xp(60)
	GameState.save_game()
	return true


func choose(c: String) -> void:
	var a: Dictionary = GameState.adventure
	if a.is_empty() or int(a["step"]) != 2:
		return
	a["choice"] = c
	a["step"] = 3
	if c == "secret":
		a["timer"] = SECRET_TIME
	else:
		GameState.add_xp(150)
	GameState.save_game()


## main._process'ten çağrılır: harita adımında varış, gizli seçimde süre
func tick(delta: float, pos: Vector3) -> String:
	var a: Dictionary = GameState.adventure
	if a.is_empty():
		return ""
	var t = target()
	if t == null:
		return ""
	var step := int(a["step"])
	if step == 1 and Vector2(t["x"] - pos.x, t["z"] - pos.z).length() < REACH:
		a["step"] = 2
		return "Haritadaki yere ulaştın! Görevler › Macera'dan kararını ver."
	if step == 3 and a["choice"] == "secret" and not t["found"]:
		a["timer"] = float(a["timer"]) - delta
		if float(a["timer"]) <= 0.0:
			t["found"] = true
			GameState.rival_taken.append(int(t["id"]))
			GameState.adv_used.append(int(a["id"]))
			GameState.adv_chain += 1
			GameState.adventure = generate()
			GameState.save_game()
			return "Süre doldu: rakip ekip hazineyi senden önce çıkardı! Yeni bir mektup geldi."
	return ""


## Hedef bulunduğunda (main._on_found) — ödül ve sonraki zincir
func on_found(t: Dictionary) -> String:
	var a: Dictionary = GameState.adventure
	if a.is_empty() or int(a["id"]) != int(t["id"]):
		return ""
	var reward := 300 + GameState.adv_chain * 80
	if a["choice"] == "secret":
		reward = int(reward * 1.6)
	if int(a["step"]) < 3:
		reward = int(reward * 0.5)   # mektup çözülmeden bulunduysa yarım ödül
	GameState.add_money(reward)
	GameState.add_xp(200)
	GameState.adv_used.append(int(a["id"]))
	GameState.adv_chain += 1
	GameState.adventure = generate()
	GameState.save_game()
	return "Macera bölümü tamamlandı! +%d Akçe" % reward
