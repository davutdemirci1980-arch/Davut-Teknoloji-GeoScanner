class_name Tutorial
extends Node
## Adım adım öğretici (gerçek oyun eylemleriyle ilerler), uyarlanır yardım ve duruma göre öneriler.
##  Uyarlanır yardım: uzun süre bulgu yoksa ya da çok boş kazı yapılırsa önce yön ipucu ve +%10 dedektör
##  menzili (seviye 1), daha uzun sürerse haritada en yakın değerli hedefin çevresi (seviye 2). Bulguda sıfırlanır.

const STEPS := [
	["Joystick ile 10 metre yürü.", "walk"],
	["Dedektörü bir hedefin üstünde gezdir: sinyal gücü %50'yi geçsin.", "signal"],
	["Sinyalin güçlü olduğu yerde KAZ düğmesine bas.", "dig"],
	["Kazmaya devam et ve bir eşya bul.", "find"],
	["Gradyometre düğmesiyle bir yeraltı taraması yap.", "scan"],
	["Lab düğmesiyle Analiz Laboratuvarı'nı aç.", "lab"],
	["Envanterde bir eşyaya Restore de ve fırçala.", "restore"],
	["Satış merkezinde bir eşya sat.", "sell"],
]
const ASSIST1_TIME := 300.0
const ASSIST2_TIME := 600.0
const EMPTY_DIGS := 15

var main
var banner: PanelContainer
var lbl: Label
var base := {}
var since_find := 0.0
var empty_digs := 0
var assist := 0
var hint_target := -1
var _rec_t := 0.0
var _last_step := -1


func _ready() -> void:
	if GameState.tutorial_step < 0:
		# eski kayıt: deneyimli oyuncu öğreticiyi görmez
		GameState.tutorial_step = STEPS.size() if GameState.total_found > 0 else 0
	banner = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.12, 0.88)
	sb.border_color = Color(1, 0.8, 0.3)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	banner.add_theme_stylebox_override("panel", sb)
	banner.position = Vector2(390, 84)
	banner.custom_minimum_size = Vector2(500, 0)
	var h := HBoxContainer.new()
	banner.add_child(h)
	lbl = Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lbl.custom_minimum_size = Vector2(380, 0)
	lbl.add_theme_font_size_override("font_size", 16)
	h.add_child(lbl)
	var skip := Button.new()
	skip.text = "Atla"
	skip.focus_mode = Control.FOCUS_NONE
	skip.custom_minimum_size = Vector2(80, 44)
	skip.pressed.connect(func():
		GameState.tutorial_step = STEPS.size()
		GameState.save_game())
	h.add_child(skip)
	main.ui.root.add_child(banner)
	_snapshot()


func _snapshot() -> void:
	base = {"walk": float(GameState.stats["walk"]), "dig": int(GameState.stats["dig"]), "found": GameState.total_found,
		"scan": int(GameState.stats["scan"]), "sold": int(GameState.stats.get("sold", 0))}


func done() -> bool:
	return GameState.tutorial_step >= STEPS.size()


func _check(kind: String) -> bool:
	match kind:
		"walk": return float(GameState.stats["walk"]) - float(base["walk"]) >= 10.0
		"signal": return main.cur_signal > 0.5
		"dig": return int(GameState.stats["dig"]) > int(base["dig"])
		"find": return GameState.total_found > int(base["found"])
		"scan": return int(GameState.stats["scan"]) > int(base["scan"])
		"lab": return main.ui.lab.visible
		"restore":
			for it in GameState.inventory:
				if it.has("cond") and (float(it["cond"]["dirt"]) < 0.9 or it.get("restored", false)):
					return true
			return false
		"sell": return int(GameState.stats.get("sold", 0)) > int(base["sold"])
	return false


func _process(delta: float) -> void:
	var on: bool = GameState.settings.get("tutorial", true)
	# öğretici
	if not done():
		var st: Array = STEPS[GameState.tutorial_step]
		if _last_step != GameState.tutorial_step:
			_last_step = GameState.tutorial_step
			main.audio.narrate(st[0])
		lbl.text = "Öğretici %d/%d: %s" % [GameState.tutorial_step + 1, STEPS.size(), st[0]]
		if _check(st[1]):
			GameState.tutorial_step += 1
			GameState.add_xp(20)
			main.play_chime()
			_snapshot()
			if done():
				main.ui.toast("Öğretici tamamlandı! Artık bölge senin.", 4.0)
			GameState.save_game()
	var modal := false
	for mp in main.ui._modals():
		if mp.visible:
			modal = true
	banner.visible = on and not done() and not modal and not main.ui.photo.visible and not main.in_cave and not main.vehicles.flying
	# uyarlanır yardım
	if main.scanning == null and not main.in_cave:
		since_find += delta
	var lvl := 0
	if since_find > ASSIST2_TIME:
		lvl = 2
	elif since_find > ASSIST1_TIME or empty_digs >= EMPTY_DIGS:
		lvl = 1
	if not on:
		lvl = 0
	if lvl != assist:
		assist = lvl
		GameState.assist_mul = 1.1 if assist >= 1 else 1.0
		if assist >= 1:
			var t = nearest_valuable()
			hint_target = int(t["id"]) if t != null and assist >= 2 else -1
			main.ui.toast(hint_text(t), 6.0)
		else:
			hint_target = -1
	# öneriler (ara sıra)
	_rec_t += delta
	if on and _rec_t > 150.0:
		_rec_t = 0.0
		var r := recommendations()
		if not r.is_empty():
			main.ui.toast("Öneri: " + r[0], 5.0)


func on_found() -> void:
	since_find = 0.0
	empty_digs = 0


func on_dig(p: Vector3) -> void:
	for t in main.world.targets:
		if not t["found"] and Vector2(t["x"] - p.x, t["z"] - p.z).length() < 1.6:
			return
	empty_digs += 1


func nearest_valuable():
	var pp: Vector3 = main.player.global_position
	var best = null
	var bd := 1e9
	for t in main.world.targets:
		if t["found"] or not Npcs.VALUABLE.has(t["type"]):
			continue
		var d := Vector2(t["x"] - pp.x, t["z"] - pp.z).length()
		if d < bd:
			bd = d
			best = t
	return best


func hint_text(t) -> String:
	if t == null:
		return "Yardım: bu bölgede değerli hedef kalmadı; başka bölgeye geç."
	var pp: Vector3 = main.player.global_position
	var dirs := ["kuzey", "kuzeydoğu", "doğu", "güneydoğu", "güney", "güneybatı", "batı", "kuzeybatı"]
	var ang := atan2(t["x"] - pp.x, -(t["z"] - pp.z))
	var di := int(round(fposmod(ang, TAU) / (TAU / 8.0))) % 8
	var d := int(Vector2(t["x"] - pp.x, t["z"] - pp.z).length())
	return "Yardım: dedektör hassasiyeti artırıldı. ~%d m %s yönünde güçlü bir iz var.%s" % [d, dirs[di],
		" Haritada turuncu daire ile işaretlendi." if assist >= 2 else ""]


## Duruma göre öneriler (yalnızca gerçek durumdan)
func recommendations() -> Array:
	var r := []
	if GameState.battery < 20.0:
		r.append("Batarya azaldı: tüccardan yedek batarya al ya da kampta şarj et.")
	if GameState.energy < 25.0:
		r.append("Enerjin düşük: kamp kurup uyu ya da enerji içeceği al.")
	for k in ["shovel", "detector", "pickaxe"]:
		if float(GameState.durability.get(k, 100.0)) < 25.0:
			r.append("%s yıpranmış: mağazadan onar." % {"shovel": "Kürek", "detector": "Dedektör", "pickaxe": "Kazma"}[k])
			break
	var dirty := 0
	for it in GameState.inventory:
		if Restoration.needs(it):
			dirty += 1
	if dirty >= 3:
		r.append("%d eşya restorasyon bekliyor: restore edilen eşya daha değerli." % dirty)
	if GameState.upgrades["scanner"] == 0 and GameState.money >= int(GameState.UPGRADES["scanner"]["prices"][0]) * 2:
		r.append("Gradyometre modülünü geliştir: daha büyük tarama alanı.")
	if GameState.hq_level == 0 and GameState.money >= GameState.hq_price():
		r.append("Kâşif Merkezi kurabilirsin: müze, açık artırma ve şirket açılır.")
	if not GameState.adventure.is_empty() and int(GameState.adventure.get("step", 0)) == 0:
		r.append("Görevler › Macera'da çözülmeyi bekleyen şifreli bir mektup var.")
	return r
