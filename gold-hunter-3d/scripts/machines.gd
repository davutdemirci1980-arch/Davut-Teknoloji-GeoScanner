class_name Machines
extends Node3D
## İş makineleri (Faz 5): ekskavatör, paletli taşıyıcı, vinç, kamyon, mobil laboratuvar.
## Yakıt ve bakım (aşınma), yükseltilebilir parçalar (motor / depo / hidrolik-kasa), kabin içi ve dış
## kamera, fiziksel yük (kamyon kasası AnimatableBody3D, sandıklar RigidBody3D — hızlı/eğimli sürüşte
## düşebilir), ekipman taşıma işi, vinçle yük kaldırma, ekskavatör kepçesiyle büyük kazı.

const PARK := Vector2(-4.0, -16.0)          # makine parkı (merkezin yanında)
const DEFS := {
	"ekskavator": {"name": "Ekskavatör", "speed": 1.3, "burn": 0.06, "wear": 0.02, "color": Color(0.95, 0.7, 0.1), "action": "Kepçe ile Kaz"},
	"paletli": {"name": "Paletli Taşıyıcı", "speed": 1.8, "burn": 0.04, "wear": 0.012, "color": Color(0.3, 0.45, 0.25), "action": "Yük Al / Bırak"},
	"vinc": {"name": "Mobil Vinç", "speed": 1.4, "burn": 0.05, "wear": 0.015, "color": Color(0.9, 0.35, 0.1), "action": "Kanca: Kaldır / Bırak"},
	"kamyon": {"name": "Kamyon", "speed": 2.8, "burn": 0.035, "wear": 0.01, "color": Color(0.2, 0.4, 0.8), "action": "Yükü Teslim Et"},
	"mobil_lab": {"name": "Mobil Laboratuvar", "speed": 2.2, "burn": 0.03, "wear": 0.008, "color": Color(0.9, 0.9, 0.92), "action": "Laboratuvar / Şarj"},
}
const PARTS := {"motor": ["Motor", [0, 1500, 3500]], "depo": ["Yakıt deposu", [0, 900, 2200]], "hidrolik": ["Hidrolik / Kasa", [0, 1800, 4000]]}
const FUEL_PRICE := 6          # 1 birim yakıt
const REPAIR_PRICE := 12       # 1 puan bakım

var main
var world: World
var nodes := {}                # id → Node3D
var cur := ""                  # sürülen makine
var cab_view := false
var chase_cam: Camera3D
var hud: PanelContainer
var hud_lbl: Label
var act_btn: Button
var bed: AnimatableBody3D
var crates: Array = []         # RigidBody3D
var hook_load: RigidBody3D = null
var site := Vector2.ZERO       # teslim noktası (kazı alanı)
var site_mark: Node3D
var _last_pos := Vector3.ZERO


static func owned(id: String) -> bool:
	return GameState.has_eq("m_" + id)

static func st(id: String) -> Dictionary:
	if not GameState.machines.has(id):
		GameState.machines[id] = {"fuel": 60.0, "cond": 100.0, "motor": 0, "depo": 0, "hidrolik": 0, "pos": []}
	return GameState.machines[id]

static func fuel_cap(id: String) -> float:
	return 100.0 + int(st(id)["depo"]) * 50.0

static func speed_mul(id: String) -> float:
	var s: Dictionary = st(id)
	var cond_pen := 1.0 if float(s["cond"]) > 30.0 else 0.6
	return float(DEFS[id]["speed"]) * (1.0 + int(s["motor"]) * 0.25) * cond_pen


func setup(m) -> void:
	main = m
	world = m.world
	chase_cam = Camera3D.new()
	chase_cam.fov = 65
	add_child(chase_cam)
	_build_hud()
	refresh()
	site = Vector2(18.0, 4.0)
	site_mark = Node3D.new()
	add_child(site_mark)
	var flag := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.05
	cm.height = 3.0
	flag.mesh = cm
	flag.material_override = World.mat(Color(1, 0.3, 0.2))
	flag.position.y = 1.5
	site_mark.add_child(flag)
	world.add_box(site_mark, Vector3(0.4, 2.7, 0), Vector3(0.8, 0.5, 0.03), World.mat(Color(1, 0.85, 0.2)), false)
	site_mark.global_position = Vector3(site.x, world.height_at(site.x, site.y), site.y)
	site_mark.visible = false


## Sahip olunan makineleri parkta (ya da kayıtlı konumda) kur
func refresh() -> void:
	var i := 0
	for id in DEFS:
		if owned(id) and not nodes.has(id):
			var n := _build(id)
			nodes[id] = n
			var s: Dictionary = st(id)
			if s["pos"].size() == 4 and World.river_dist(float(s["pos"][0]), float(s["pos"][2])) > 4.0:
				n.global_position = Vector3(s["pos"][0], s["pos"][1], s["pos"][2])
				n.rotation.y = s["pos"][3]
			else:
				var p := park_spot(i)
				n.global_position = Vector3(p.x, world.height_at(p.x, p.y), p.y)
		i += 1


## Park yeri: akarsu / göl / binalardan uzak düz alan
func park_spot(i: int) -> Vector2:
	var p := PARK + Vector2(i * 5.0, 0)
	for k in 40:
		if World.river_dist(p.x, p.y) > 6.0 and not world.in_lake(p.x, p.y) and p.distance_to(Vehicles.HQ_POS) > 7.0:
			break
		p = PARK + Vector2(i * 5.0 - k * 1.5, -k * 1.2)
	return p


func _build(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "M_" + id
	add_child(root)
	var col: Color = DEFS[id]["color"]
	var paint := World.mat(col, 0.5, 0.3)
	var dark := World.mat(Color(0.12, 0.12, 0.13), 0.8, 0.2)
	var glass := World.mat(Color(0.5, 0.7, 0.85, 0.5), 0.05, 0.5)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	match id:
		"ekskavator", "vinc", "paletli":
			world.add_box(root, Vector3(-0.9, 0.35, 0), Vector3(0.6, 0.7, 3.2), dark, false)    # paletler
			world.add_box(root, Vector3(0.9, 0.35, 0), Vector3(0.6, 0.7, 3.2), dark, false)
			world.add_box(root, Vector3(0, 0.95, 0.2), Vector3(2.0, 0.6, 2.4), paint, false)
			if id != "paletli":
				world.add_box(root, Vector3(-0.4, 1.8, 0.5), Vector3(1.1, 1.2, 1.2), glass, false)   # kabin
			else:
				var b := world.add_box(root, Vector3(0, 1.45, 0.3), Vector3(1.9, 0.4, 2.2), paint, false)
				b.name = "Deck"
		"kamyon", "mobil_lab":
			for w in [Vector3(-0.95, 0.45, 1.3), Vector3(0.95, 0.45, 1.3), Vector3(-0.95, 0.45, -1.4), Vector3(0.95, 0.45, -1.4)]:
				var wm := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.45
				cyl.bottom_radius = 0.45
				cyl.height = 0.35
				wm.mesh = cyl
				wm.material_override = dark
				wm.rotation.z = PI / 2
				wm.position = w
				root.add_child(wm)
			world.add_box(root, Vector3(0, 1.4, -1.6), Vector3(2.0, 1.5, 1.4), paint, false)      # kabin (önde, −z)
			world.add_box(root, Vector3(0, 1.7, -2.31), Vector3(1.8, 0.7, 0.03), glass, false)
			if id == "kamyon":
				world.add_box(root, Vector3(0, 0.75, 0.6), Vector3(2.0, 0.3, 3.2), dark, false)
			else:
				world.add_box(root, Vector3(0, 1.6, 0.7), Vector3(2.1, 2.0, 3.2), paint, false)
				var st3 := Label3D.new()
				st3.text = "MOBİL LAB"
				st3.font_size = 64
				st3.pixel_size = 0.006
				st3.position = Vector3(1.07, 1.7, 0.7)
				st3.rotation.y = PI / 2
				root.add_child(st3)
	if id == "ekskavator":
		var arm := Node3D.new()
		arm.name = "Arm"
		arm.position = Vector3(0.4, 1.4, -0.7)
		root.add_child(arm)
		world.add_box(arm, Vector3(0, 0.6, -1.1), Vector3(0.3, 0.3, 2.4), paint, false, 0.0).rotation.x = 0.45
		world.add_box(arm, Vector3(0, -0.1, -2.5), Vector3(0.9, 0.6, 0.6), dark, false)
	if id == "vinc":
		var boom := Node3D.new()
		boom.name = "Boom"
		boom.position = Vector3(0.3, 1.4, 0)
		root.add_child(boom)
		var bm := world.add_box(boom, Vector3(0, 2.2, -1.8), Vector3(0.3, 0.3, 5.2), paint, false)
		bm.rotation.x = 0.7
		var hook := Node3D.new()
		hook.name = "Hook"
		hook.position = Vector3(0, 3.6, -3.6)
		boom.add_child(hook)
		world.add_box(hook, Vector3(0, -0.4, 0), Vector3(0.05, 0.8, 0.05), dark, false)
	if id == "kamyon":
		bed = AnimatableBody3D.new()
		bed.name = "Bed"
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.0, 0.2, 3.2)
		cs.shape = bs
		bed.add_child(cs)
		for side in [[Vector3(-1.0, 0.35, 0), Vector3(0.1, 0.5, 3.2)], [Vector3(1.0, 0.35, 0), Vector3(0.1, 0.5, 3.2)], [Vector3(0, 0.35, 1.6), Vector3(2.0, 0.5, 0.1)], [Vector3(0, 0.45, -1.6), Vector3(2.0, 0.7, 0.1)]]:
			var c2 := CollisionShape3D.new()
			var b2 := BoxShape3D.new()
			b2.size = side[1]
			c2.shape = b2
			c2.position = side[0]
			bed.add_child(c2)
			world.add_box(bed, side[0], side[1], paint, false)
		root.add_child(bed)
		bed.top_level = true           # fizik gövdesi kamyonu her fizik karesinde izler (yükleri iter)
		bed.global_transform = root.global_transform * Transform3D(Basis(), Vector3(0, 0.95, 0.6))
	var lbl := Label3D.new()
	lbl.text = DEFS[id]["name"]
	lbl.font_size = 40
	lbl.pixel_size = 0.005
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0, 3.4, 0)
	lbl.visibility_range_end = 25.0
	root.add_child(lbl)
	return root


func _build_hud() -> void:
	hud = PanelContainer.new()
	hud.position = Vector2(340, 90)
	hud.visible = false
	main.ui.root.add_child(hud)
	var v := VBoxContainer.new()
	hud.add_child(v)
	hud_lbl = Label.new()
	hud_lbl.add_theme_font_size_override("font_size", 16)
	v.add_child(hud_lbl)
	var h := HBoxContainer.new()
	v.add_child(h)
	act_btn = _b(h, "Eylem", func(): main.ui.toast(action(), 3.5))
	_b(h, "Kabin / Dış Kamera", func(): set_cab(not cab_view))
	_b(h, "İn", func(): exit())
	main.ui.touch_blockers.append(hud)

func _b(p: Control, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(150, 54)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	p.add_child(b)
	return b


# ------------------------------------------------------------ binme / sürüş
func near(p: Vector3) -> String:
	if cur != "":
		return ""
	for id in nodes:
		if nodes[id].global_position.distance_to(p) < 3.2:
			return id
	return ""

func enter(id: String) -> String:
	if not nodes.has(id) or main.player.driving:
		return ""
	var s: Dictionary = st(id)
	if float(s["fuel"]) <= 0.0:
		return "%s: yakıt bitmiş. Merkezde yakıt al." % DEFS[id]["name"]
	cur = id
	var pl: Player = main.player
	pl.driving = true
	pl.speed_mul = speed_mul(id)
	pl.detector.visible = false
	pl.hero.visible = false
	pl.global_position = nodes[id].global_position + Vector3(0, 0.6, 0)
	pl.yaw = nodes[id].rotation.y
	main.detector_on = false
	_last_pos = pl.global_position
	hud.visible = true
	act_btn.text = DEFS[id]["action"]
	set_cab(false)
	if id == "kamyon" and crates.is_empty():
		spawn_cargo()
	return "%s çalıştı. Yakıt %d, bakım %%%d." % [DEFS[id]["name"], int(s["fuel"]), int(s["cond"])]

func exit() -> void:
	if cur == "":
		return
	var pl: Player = main.player
	var n: Node3D = nodes[cur]
	st(cur)["pos"] = [n.global_position.x, n.global_position.y, n.global_position.z, n.rotation.y]
	pl.driving = false
	pl.speed_mul = 1.0
	pl.detector.visible = true
	pl.global_position = n.global_position + n.global_transform.basis.x * 2.2 + Vector3(0, 0.4, 0)
	pl.cam.current = true
	pl.hero.visible = pl.third_person
	main.detector_on = true
	hud.visible = false
	cur = ""
	cab_view = false
	GameState.save_game()

func set_cab(v: bool) -> void:
	cab_view = v
	if cur == "":
		return
	if v:
		main.player.cam.current = true      # kabin içi: oyuncunun gözü koltukta
	else:
		chase_cam.current = true

var _ref_t := 0.0

func _physics_process(delta: float) -> void:
	_ref_t += delta
	if _ref_t > 1.0:
		_ref_t = 0.0
		refresh()
	if bed != null and nodes.has("kamyon"):
		bed.global_transform = nodes["kamyon"].global_transform * Transform3D(Basis(), Vector3(0, 0.95, 0.6))
	if cur == "":
		return
	var pl: Player = main.player
	var n: Node3D = nodes[cur]
	var s: Dictionary = st(cur)
	var g := pl.global_position
	n.global_position = Vector3(g.x, world.height_at(g.x, g.z), g.z)
	n.rotation.y = pl.yaw
	var moved := Vector2(g.x - _last_pos.x, g.z - _last_pos.z).length()
	_last_pos = g
	if moved > 0.001 and moved < 2.0:
		s["fuel"] = maxf(0.0, float(s["fuel"]) - moved * float(DEFS[cur]["burn"]) * 10.0)
		s["cond"] = maxf(0.0, float(s["cond"]) - moved * float(DEFS[cur]["wear"]))
	pl.speed_mul = speed_mul(cur) if float(s["fuel"]) > 0.0 else 0.0
	if hook_load != null:
		var hook: Node3D = n.get_node("Boom/Hook")
		hook_load.global_position = hook.global_position + Vector3(0, -1.0, 0)
		hook_load.linear_velocity = Vector3.ZERO
	# kamera: arkadan takip
	var back := n.global_transform.basis.z * 7.5 + Vector3(0, 4.0, 0)
	chase_cam.global_position = chase_cam.global_position.lerp(n.global_position + back, minf(1.0, delta * 4.0))
	chase_cam.look_at(n.global_position + Vector3(0, 1.2, 0))
	if cab_view:
		pl.head.position.y = 2.0
	hud_lbl.text = "%s · Yakıt %.0f/%.0f · Bakım %%%.0f%s · Motor Sv%d · Depo Sv%d · Hidrolik Sv%d%s" % [DEFS[cur]["name"], s["fuel"], fuel_cap(cur), s["cond"],
		" (ARIZA: yavaş)" if float(s["cond"]) <= 30.0 else "", s["motor"], s["depo"], s["hidrolik"],
		("\nKasada %d sandık · teslim: kırmızı bayrak" % cargo_on_bed()) if cur == "kamyon" else ""]


# ------------------------------------------------------------ eylemler
func action() -> String:
	match cur:
		"ekskavator": return excavate()
		"vinc": return crane_toggle()
		"kamyon": return deliver()
		"paletli": return crane_toggle()
		"mobil_lab":
			GameState.battery = 100.0
			exit()
			main.ui.open_fusion()
			return "Mobil lab: batarya doldu, tarama merkezi açıldı."
	return ""

## Kepçe: önündeki noktada geniş ve derin kazı (hidrolik seviyesi yarıçapı büyütür)
func excavate() -> String:
	var n: Node3D = nodes["ekskavator"]
	var s: Dictionary = st("ekskavator")
	if float(s["fuel"]) < 2.0:
		return "Yakıt yetersiz."
	var p := n.global_position - n.global_transform.basis.z * 3.6
	var r := world.dig(p, 0.5, GameState.max_dig_depth(), 2.4 + int(s["hidrolik"]) * 0.4)
	s["fuel"] = float(s["fuel"]) - 2.0
	s["cond"] = float(s["cond"]) - 0.5
	var arm: Node3D = n.get_node("Arm")
	var tw := create_tween()
	tw.tween_property(arm, "rotation:x", 0.5, 0.35)
	tw.tween_property(arm, "rotation:x", 0.0, 0.45)
	if r == "ok":
		main._emit(main.dirt_pool, p + Vector3(0, 0.3, 0), World.LAYERS[0]["color"])
		var t = world.check_found(p)
		if t != null:
			main._on_found(t)
		return "Kepçe: %.2f m³ toprak kazıldı (derinlik %.1f m)." % [world.last_removed, world.hole_depth_at(p.x, p.z)]
	return {"max": "Bu derinlikten fazla kazılamaz.", "edge": "Harita sınırı.", "water": "Akarsuya kepçe vurulamaz."}.get(r, r)

## Fiziksel yük sandıkları (ekipman) — kamyon kasasına konur
func spawn_cargo() -> void:
	var n: Node3D = nodes.get("kamyon")
	if n == null:
		return
	var wood := World.mat(Color(0.55, 0.4, 0.22), 0.8)
	for i in 3 + int(st("kamyon")["hidrolik"]):
		var b := RigidBody3D.new()
		b.mass = 40.0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.7, 0.55, 0.7)
		cs.shape = bs
		b.add_child(cs)
		world.add_box(b, Vector3.ZERO, Vector3(0.7, 0.55, 0.7), wood, false)
		b.physics_material_override = PhysicsMaterial.new()
		b.physics_material_override.friction = 0.9
		add_child(b)
		b.global_position = bed.global_position + n.global_transform.basis * Vector3(-0.45 + (i % 2) * 0.9, 0.45 + (i / 2) * 0.6, -0.8 + (i / 2) * 0.9)
		crates.append(b)
	site_mark.visible = true

func cargo_on_bed() -> int:
	var c := 0
	if bed == null:
		return 0
	for b in crates:
		if is_instance_valid(b):
			var lp: Vector3 = bed.global_transform.affine_inverse() * b.global_position
			if absf(lp.x) < 1.1 and absf(lp.z) < 1.7 and lp.y > -0.2 and lp.y < 1.6:
				c += 1
	return c

func deliver() -> String:
	var n: Node3D = nodes["kamyon"]
	if Vector2(n.global_position.x - site.x, n.global_position.z - site.y).length() > 6.0:
		return "Teslim noktası kırmızı bayrak (%.0f m uzakta). Kasada %d sandık." % [Vector2(n.global_position.x - site.x, n.global_position.z - site.y).length(), cargo_on_bed()]
	var c := cargo_on_bed()
	var lost := crates.size() - c
	for b in crates:
		if is_instance_valid(b):
			b.queue_free()
	crates.clear()
	var pay := c * 350
	GameState.add_money(pay)
	GameState.add_xp(c * 20)
	site = Vector2(randf_range(-38, 38), randf_range(-38, 38))
	site_mark.global_position = Vector3(site.x, world.height_at(site.x, site.y), site.y)
	site_mark.visible = false
	return "Ekipman teslim edildi: %d sandık, +%d Akçe%s" % [c, pay, (" (%d sandık yolda düştü!)" % lost) if lost > 0 else ""]

## Vinç / paletli: en yakın sandığı kancaya al ya da bırak
func crane_toggle() -> String:
	var n: Node3D = nodes[cur]
	if hook_load != null:
		hook_load.freeze = false
		hook_load = null
		return "Yük bırakıldı."
	if cur == "paletli":
		var deck_pos := n.global_position + Vector3(0, 2.0, 0)
		for b in crates:
			if is_instance_valid(b) and b.global_position.distance_to(n.global_position) < 5.0:
				b.global_position = deck_pos
				b.linear_velocity = Vector3.ZERO
				return "Sandık güverteye yüklendi."
		return "Yakında yük yok."
	var hook: Node3D = n.get_node("Boom/Hook")
	var best: RigidBody3D = null
	var bd := 5.0 + int(st("vinc")["hidrolik"]) * 1.5
	for b in crates:
		if is_instance_valid(b):
			var d: float = b.global_position.distance_to(hook.global_position)
			if d < bd:
				bd = d
				best = b
	if best == null:
		return "Kancanın erişiminde yük yok (%.0f m)." % (5.0 + int(st("vinc")["hidrolik"]) * 1.5)
	hook_load = best
	return "Yük kancaya alındı."


# ------------------------------------------------------------ servis (merkezde)
func refuel(id: String) -> String:
	var s: Dictionary = st(id)
	var need := fuel_cap(id) - float(s["fuel"])
	var cost := int(ceil(need * FUEL_PRICE))
	if need <= 0.5:
		return "Depo dolu."
	if GameState.money < cost:
		return "Yetersiz Akçe (%d)." % cost
	GameState.add_money(-cost)
	s["fuel"] = fuel_cap(id)
	return "%s yakıt aldı (−%d Akçe)." % [DEFS[id]["name"], cost]

func repair(id: String) -> String:
	var s: Dictionary = st(id)
	var need := 100.0 - float(s["cond"])
	var cost := int(ceil(need * REPAIR_PRICE))
	if need <= 0.5:
		return "Bakım gerekmiyor."
	if GameState.money < cost:
		return "Yetersiz Akçe (%d)." % cost
	GameState.add_money(-cost)
	s["cond"] = 100.0
	return "%s bakımdan geçti (−%d Akçe)." % [DEFS[id]["name"], cost]

func upgrade(id: String, part: String) -> String:
	var s: Dictionary = st(id)
	var lv: int = int(s[part])
	var prices: Array = PARTS[part][1]
	if lv >= prices.size() - 1:
		return "En üst seviye."
	var cost := int(prices[lv + 1])
	if GameState.money < cost:
		return "Yetersiz Akçe (%d)." % cost
	GameState.add_money(-cost)
	s[part] = lv + 1
	return "%s: %s seviye %d" % [DEFS[id]["name"], PARTS[part][0], lv + 1]
