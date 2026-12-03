class_name Npcs
extends Node3D
## Yapay zekâlı karakterler: tüccar, görev veren profesör ve kendi başına sanal hazine arayan
## rakip define avcıları. Rakipler gerçek oyun hedeflerine yürür, dedektörle arar, kazar ve
## hedefi oyuncudan önce çıkarırsa o hedef kaybedilir (kalıcı olarak kaydedilir).

const VALUABLE := ["sikke", "gumus", "yuzuk", "kulce", "muhur", "fibula", "muska", "eser"]

var main
var world: World
var list: Array = []      # tüm NPC'ler: {kind, name, node, hero, ...}
var rivals: Array = []
var rng := RandomNumberGenerator.new()


func setup(m) -> void:
	main = m
	world = m.world
	rng.randomize()
	var hut_p := World.HUT + Vector2(3.0, 2.5)
	_spawn({"kind": "merchant", "name": "Tüccar Selim", "pos": hut_p, "hat": "SELİM",
		"vest": Color(0.55, 0.15, 0.2), "shirt": Color(0.85, 0.8, 0.65), "hatc": Color(0.3, 0.2, 0.12)})
	_spawn({"kind": "professor", "name": "Profesör Ayla", "pos": World.SPAWN + Vector2(3.5, 2.5), "hat": "AYLA",
		"vest": Color(0.25, 0.35, 0.7), "shirt": Color(0.9, 0.9, 0.95), "hatc": Color(0.75, 0.7, 0.6)})
	# Rakipler: farklı kişilikler (hız, kazı süresi, beceri, saldırganlık)
	var rv := [
		{"name": "Kara Veli", "hat": "VELİ", "vest": Color(0.15, 0.15, 0.15), "shirt": Color(0.5, 0.1, 0.1),
			"speed": 3.2, "dig": 16.0, "skill": 0.75, "rest": [150.0, 280.0], "personality": "aceleci ve açgözlü",
			"lines": ["Bu topraklar benim, uzak dur!", "Senden önce bulacağım, görürsün.", "Dedektörün oyuncak gibi duruyor...", "Altının kokusunu alırım ben!"]},
		{"name": "Sessiz Sinan", "hat": "SİNAN", "vest": Color(0.35, 0.4, 0.3), "shirt": Color(0.6, 0.55, 0.45),
			"speed": 2.0, "dig": 24.0, "skill": 0.5, "rest": [240.0, 420.0], "personality": "sabırlı ve dikkatli",
			"lines": ["Acele işe şeytan karışır.", "Mineralli toprak çok aldatır, dikkat et.", "Gece taramak daha sakin olur...", "Ben yavaş ama emin adımlarla ilerlerim."]},
		{"name": "Neşeli Nermin", "hat": "NERMİN", "vest": Color(0.9, 0.4, 0.6), "shirt": Color(0.95, 0.85, 0.4),
			"speed": 2.6, "dig": 20.0, "skill": 0.6, "rest": [180.0, 340.0], "personality": "konuşkan ve rekabetçi",
			"lines": ["Bugün harika bir gün, değil mi?", "Dün köyün orada bir sikke buldum!", "Tapınağın çevresinde efsaneler anlatılır...", "Hadi bakalım, kim daha çok bulacak?"]},
	]
	for i in rv.size():
		var d: Dictionary = rv[i]
		var start: Vector2 = [Vector2(30, 10), Vector2(-30, -10), Vector2(10, 38)][i]
		var n := _spawn({"kind": "rival", "name": d["name"], "pos": start, "hat": d["hat"], "vest": d["vest"],
			"shirt": d["shirt"], "hatc": Color(0.4, 0.3, 0.2), "device": true})
		for k in d.keys():
			n[k] = d[k]
		n["state"] = "rest"
		n["home"] = start
		n["mode"] = "work"
		n["bt"] = AISocial.rival_tree()
		n["timer"] = rng.randf_range(40.0, 120.0)
		n["goal"] = start
		n["target"] = null
		rivals.append(n)


func _spawn(d: Dictionary) -> Dictionary:
	var node := Node3D.new()
	node.name = d["name"].replace(" ", "_")
	add_child(node)
	var p: Vector2 = d["pos"]
	node.global_position = Vector3(p.x, world.height_at(p.x, p.y), p.y)
	var h := Hero.new()
	h.hat_text = d["hat"]
	h.vest_color = d["vest"]
	h.shirt_color = d["shirt"]
	h.hat_color = d["hatc"]
	h.carry_device = d.get("device", false)
	node.add_child(h)
	var l := Label3D.new()
	l.text = d["name"]
	l.font_size = 40
	l.pixel_size = 0.005
	l.outline_size = 8
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = Vector3(0, 2.55, 0)
	l.visibility_range_end = 25.0
	l.modulate = Color(1.0, 0.6, 0.5) if d["kind"] == "rival" else Color(0.7, 1.0, 0.7)
	node.add_child(l)
	var n := {"kind": d["kind"], "name": d["name"], "node": node, "hero": h, "label": l}
	list.append(n)
	return n


func nearest(p: Vector3, max_d := 2.8):
	var best = null
	var bd := max_d
	for n in list:
		var d: float = n["node"].global_position.distance_to(p)
		if d < bd:
			bd = d
			best = n
	return best


func _physics_process(delta: float) -> void:
	if main == null or main.in_cave:
		return
	var pp: Vector3 = main.player.global_position
	var night: bool = main.atmo.is_night()
	for r in rivals:
		think(r, pp, night)
		match r["mode"]:
			"sleep":
				_walk_to(r, r["home"], 2.0, delta)
			"yield":
				var t = r["target"]
				if t != null:
					r["target"] = null
					r["state"] = "rest"
					r["timer"] = 20.0
					r["hero"].body.rotation.x = 0.0
					main.ui.toast("%s: \"Bu hedef senin olsun, dostum.\"" % r["name"], 3.0)
				_rival_step(r, delta)
			"taunt":
				r["taunt_cd"] = float(r.get("taunt_cd", 0.0)) - delta
				if r["taunt_cd"] <= 0.0:
					r["taunt_cd"] = 45.0
					main.ui.toast("%s: \"%s\"" % [r["name"], r["lines"][0]], 3.0)
				_rival_step(r, delta)
			_:
				_rival_step(r, delta)
	# günlük rutinler (tüccar, profesör)
	for n in list:
		if n["kind"] != "rival":
			var key := AISocial.routine_key(n["name"], GameState.time_of_day)
			if key != "":
				n["routine"] = key
				if _walk_to(n, AISocial.place_pos(key, main), 1.6, delta):
					pass
	# Dost NPC'ler oyuncuya döner
	for n in list:
		if n["kind"] != "rival" and float(n.get("moving", 0.0)) <= 0.0:
			var to: Vector3 = pp - n["node"].global_position
			if to.length() < 8.0:
				n["node"].rotation.y = lerp_angle(n["node"].rotation.y, atan2(-to.x, -to.z), delta * 3.0)


## Davranış ağacı bağlamı ve karar
func think(r: Dictionary, pp: Vector3, night: bool) -> String:
	var t = r["target"]
	var near_t := false
	if t != null:
		near_t = Vector2(t["x"] - pp.x, t["z"] - pp.z).length() < 8.0
	var ctx := {"r": r, "night": night, "rel": AISocial.rel(r["name"]), "player_near_target": near_t,
		"player_dist": r["node"].global_position.distance_to(pp)}
	r["bt"].tick(ctx)
	return r["mode"]


## Bir noktaya yürü; vardıysa true
func _walk_to(n: Dictionary, goal: Vector2, speed: float, delta: float) -> bool:
	var node: Node3D = n["node"]
	var p := Vector2(node.global_position.x, node.global_position.z)
	var to := goal - p
	if to.length() < 0.4:
		n["hero"].speed = 0.0
		n["moving"] = 0.0
		return true
	p += to.normalized() * minf(to.length(), speed * delta)
	node.global_position = Vector3(p.x, world.height_at(p.x, p.y), p.y)
	node.rotation.y = lerp_angle(node.rotation.y, atan2(-to.x, -to.y), 0.12)
	n["hero"].speed = speed
	n["moving"] = 1.0
	return false


## Ekonomik denge: rakipler değerli hedeflerin en fazla %30'unu alabilir
func rival_cap_reached() -> bool:
	var n := 0
	for t in world.targets:
		if VALUABLE.has(t["type"]):
			n += 1
	return GameState.rival_taken.size() >= int(n * 0.3)


func _pick_target(r: Dictionary):
	if rival_cap_reached():
		return null
	var pos: Vector3 = r["node"].global_position
	var best = null
	var bd := 30.0 * float(r["skill"]) + 8.0
	for t in world.targets:
		if t["found"] or not VALUABLE.has(t["type"]):
			continue
		var d := Vector2(t["x"] - pos.x, t["z"] - pos.z).length()
		if d < bd:
			bd = d
			best = t
	return best


func _rival_step(r: Dictionary, delta: float) -> void:
	var node: Node3D = r["node"]
	var hero: Hero = r["hero"]
	r["timer"] = float(r["timer"]) - delta
	match r["state"]:
		"rest":
			hero.speed = 0.0
			if r["timer"] <= 0.0:
				var t = _pick_target(r) if rng.randf() < float(r["skill"]) + 0.2 else null
				if t != null:
					r["target"] = t
					r["goal"] = Vector2(t["x"], t["z"]) + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
					r["state"] = "walk"
				else:
					r["target"] = null
					var p := Vector2(node.global_position.x, node.global_position.z)
					r["goal"] = (p + Vector2(rng.randf_range(-15, 15), rng.randf_range(-15, 15))).clamp(Vector2(-46, -46), Vector2(46, 46))
					r["state"] = "walk"
		"walk":
			var p := Vector2(node.global_position.x, node.global_position.z)
			var to: Vector2 = r["goal"] - p
			if r["target"] != null and r["target"]["found"]:
				r["state"] = "rest"
				r["timer"] = 3.0
				return
			if to.length() < 0.3:
				r["state"] = "detect" if r["target"] != null else "rest"
				r["timer"] = 3.0 if r["target"] != null else rng.randf_range(r["rest"][0], r["rest"][1])
				if r["target"] != null:
					r["goal"] = Vector2(r["target"]["x"], r["target"]["z"])
				return
			var step := minf(to.length(), float(r["speed"]) * delta)
			p += to.normalized() * step
			node.global_position = Vector3(p.x, world.height_at(p.x, p.y), p.y)
			node.rotation.y = lerp_angle(node.rotation.y, atan2(-to.x, -to.y), 0.12)
			hero.speed = float(r["speed"])
		"detect":
			# yerinde dedektör taraması (sağa sola dönerek)
			hero.speed = 0.6
			node.rotation.y += sin(float(r["timer"]) * 4.0) * delta * 1.5
			if r["timer"] <= 0.0:
				var g: Vector2 = r["goal"]
				node.global_position = Vector3(g.x, world.height_at(g.x, g.y), g.y + 0.9)
				r["state"] = "dig"
				r["timer"] = float(r["dig"])
				r["dig_fx"] = 0.0
		"dig":
			hero.speed = 0.0
			var t = r["target"]
			if t == null or t["found"]:
				r["state"] = "rest"
				r["timer"] = 4.0
				hero.body.rotation.x = 0.0
				return
			hero.body.rotation.x = absf(sin(float(r["timer"]) * 5.0)) * 0.5
			r["dig_fx"] = float(r.get("dig_fx", 0.0)) - delta
			if r["dig_fx"] <= 0.0:
				r["dig_fx"] = 1.2
				var near := node.global_position.distance_to(main.player.global_position) < 30.0
				if near:
					main._emit(main.dirt_pool, Vector3(t["x"], world.height_at(t["x"], t["z"]) + 0.2, t["z"]), World.LAYERS[0]["color"])
			if r["timer"] <= 0.0:
				hero.body.rotation.x = 0.0
				_rival_claim(r, t)
				r["state"] = "rest"
				r["timer"] = rng.randf_range(r["rest"][0], r["rest"][1])


func _rival_claim(r: Dictionary, t: Dictionary) -> void:
	t["found"] = true
	GameState.rival_taken.append(int(t["id"]))
	main.ui.minimap.holes.append(Vector2(t["x"], t["z"]))
	var nm: String = World.TYPES[t["type"]]["name"]
	main.ui.toast("Rakip %s bir %s çıkardı! Daha hızlı olmalısın." % [r["name"], nm], 4.0)
	if GameState.side_quest.get("id", -1) == int(t["id"]):
		GameState.side_quest = {}
		main.ui.toast("Yan görev başarısız: %s hedefi senden önce çıkardı." % r["name"], 4.0)
	r["found_count"] = int(r.get("found_count", 0)) + 1
	AISocial.change(r["name"], -1)


## Oyuncu, bir rakibin peşinde olduğu hedefi önce çıkarırsa
func on_player_found(t: Dictionary) -> void:
	for r in rivals:
		if r["target"] == t and r["state"] in ["walk", "detect", "dig"]:
			GameState.beat_rivals += 1
			AISocial.change(r["name"], -5)
			AISocial.add_rep(2)
			GameState.check_achievements()
			main.ui.toast("%s'nin peşinde olduğu hedefi önce sen çıkardın!" % r["name"], 3.5)
			r["state"] = "rest"
			r["timer"] = 6.0
			r["hero"].body.rotation.x = 0.0


## Diyalog içeriği: [metin, [[düğme, etkin, callable]]]
func dialog_for(n: Dictionary) -> Array:
	var r := _dialog_base(n)
	var nm: String = n["name"]
	AISocial.change(nm, 1 if int(GameState.relations.get("_talk_" + nm, -1)) != int(GameState.living.get("day", 0)) else 0)
	GameState.relations["_talk_" + nm] = int(GameState.living.get("day", 0))
	var head := "%s  [%s · ilişki %d]\n\"%s\"\nİtibarın: %s (%d)\n\n" % [nm, AISocial.mood(nm), AISocial.rel(nm), AISocial.line(nm, n["kind"], main), AISocial.rep_title(), GameState.reputation]
	var opts: Array = r[1]
	opts.append(["Hediye ver (en ucuz eşyan)", not GameState.inventory.is_empty(), func(): return AISocial.give_gift(nm)])
	if n["kind"] == "merchant" and not GameState.inventory.is_empty():
		var bi := 0
		for i in GameState.inventory.size():
			if int(GameState.inventory[i]["value"]) > int(GameState.inventory[bi]["value"]):
				bi = i
		var it: Dictionary = GameState.inventory[bi]
		opts.append(["Selim'e sat: %s (%d Akçe teklif)" % [it["name"], AISocial.merchant_offer(it)], true, func(): return AISocial.sell_to_merchant(bi)])
	if n["kind"] == "professor":
		if GameState.rep_quest.is_empty():
			opts.append(["İtibar görevi iste (%s)" % AISocial.rep_quest_offer()["text"], true, func(): return AISocial.start_rep_quest()])
		else:
			opts.append(["İtibar görevini teslim et: %s" % GameState.rep_quest["text"], AISocial.rep_quest_ready(), func(): return AISocial.claim_rep_quest()])
	return [head + r[0], opts]


func _dialog_base(n: Dictionary) -> Array:
	var opts := []
	var text := ""
	match n["kind"]:
		"merchant":
			text = "Hoş geldin kâşif! Kulağıma gelen söylentileri haritaya dökerim. Bir de cihazın için batarya satarım."
			var hp := 300
			opts.append(["İpucu haritası (%d Akçe)" % hp, GameState.money >= hp, func(): return buy_hint(hp)])
			var lp := 2500
			if GameState.legend_map:
				opts.append(["Efsanevi harita (alındı)", false, func(): return ""])
			else:
				opts.append(["Efsanevi hazine haritası (%d Akçe, Sv 6)" % lp, GameState.money >= lp and GameState.level() >= 6, func(): return buy_legend(lp)])
			opts.append(["Yedek batarya (80 Akçe)", GameState.money >= 80 and GameState.battery < 99.0, func():
				var r := GameState.buy_equipment("battery")
				return "Batarya doldu." if r == "OK" else r])
		"professor":
			if GameState.story_step < GameState.STORY.size():
				var st: Dictionary = GameState.STORY[GameState.story_step]
				text = "Kayıp Vadi'nin sırrını çözmeliyiz. Bölüm %d/%d:\n%s\nÖdül: %d Akçe + %d XP" % [
					GameState.story_step + 1, GameState.STORY.size(), st["text"], st["money"], st["xp"]]
				opts.append(["Görevi Teslim Et", GameState.story_ready(), func():
					return "Harika iş! Bölüm tamamlandı." if GameState.claim_story() else "Henüz tamamlanmadı."])
			else:
				text = "Kayıp Vadi'nin bütün sırlarını çözdün. Sen gerçek bir kâşifsin!"
			if GameState.side_quest.is_empty():
				opts.append(["Yan görev iste", true, func(): return give_side_quest()])
			else:
				text += "\n\nYan görev: %s" % GameState.side_quest["text"]
		"rival":
			var lines: Array = n["lines"]
			text = "%s (%s):\n\"%s\"\nBugüne kadar çıkardığı hedef: %d" % [n["name"], n["personality"],
				lines[rng.randi() % lines.size()], int(n.get("found_count", 0))]
	return [text, opts]


func buy_hint(price: int) -> String:
	var cands := []
	for t in world.targets:
		if not t["found"] and t["type"] in ["eser", "kulce", "muska", "muhur", "sandik"] and not GameState.hint_targets.has(int(t["id"])):
			cands.append(t)
	if cands.is_empty():
		return "Şu an satacak söylentim kalmadı."
	GameState.money -= price
	GameState.money_changed.emit()
	var t: Dictionary = cands[rng.randi() % cands.size()]
	GameState.hint_targets.append(int(t["id"]))
	GameState.save_game()
	return "Haritana bir daire çizdim. Aradığın şey o dairenin içinde bir yerde."


func buy_legend(price: int) -> String:
	if GameState.money < price or GameState.level() < 6:
		return "Bunun için hazır değilsin."
	GameState.money -= price
	GameState.legend_map = true
	GameState.money_changed.emit()
	GameState.save_game()
	return "Bu harita Kayıp Vadi'nin efsanevi hazinesini gösteriyor. Haritanda altın renkli X işaretine bak!"


func give_side_quest() -> String:
	var pp: Vector3 = main.player.global_position
	var best = null
	var bd := 1e9
	for t in world.targets:
		if t["found"] or not VALUABLE.has(t["type"]):
			continue
		var d := Vector2(t["x"] - pp.x, t["z"] - pp.z).length()
		if d > 8.0 and d < bd:
			bd = d
			best = t
	if best == null:
		return "Şu an yeni bir görevim yok."
	var reward := 200 + int(bd * 8)
	var dirs := ["kuzey", "kuzeydoğu", "doğu", "güneydoğu", "güney", "güneybatı", "batı", "kuzeybatı"]
	var ang := atan2(best["x"] - pp.x, -(best["z"] - pp.z))
	var di := int(round(fposmod(ang, TAU) / (TAU / 8.0))) % 8
	GameState.side_quest = {"id": int(best["id"]), "money": reward, "xp": 120,
		"text": "%d m %s yönünde bir sinyal bildirildi. Haritadaki mavi dairede ara. Ödül: %d Akçe" % [int(bd), dirs[di], reward]}
	GameState.save_game()
	return "Yeni yan görev: " + GameState.side_quest["text"]
