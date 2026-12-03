class_name Controls
extends Node
## Kontroller (Faz 5): Bluetooth/USB oyun kumandası, jiroskopla bakış, otomatik koşu, çömelme,
## tırmanma, solak düzen, joystick boyutu, sürüklenerek taşınabilir düğmeler (düzen düzenleyici)
## ve ilk açılışta otomatik cihaz grafik profili.

const DEAD := 0.18

var main
var ui
var editing := false
var edit_overlay: Control
var edit_lbl: Label
var _drag := ""                # "joy" / "actions"
var _drag_off := Vector2.ZERO
var pad_connected := false
var last_pad_buttons: Array = []


func setup(m) -> void:
	main = m
	ui = m.ui
	if str(GameState.settings.get("profile", "")) == "":
		apply_auto_profile()
	edit_overlay = Control.new()
	edit_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	edit_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edit_overlay.visible = false
	ui.root.add_child(edit_overlay)
	var p := PanelContainer.new()
	p.position = Vector2(340, 90)
	edit_overlay.add_child(p)
	var h := HBoxContainer.new()
	p.add_child(h)
	edit_lbl = Label.new()
	edit_lbl.text = "DÜZEN DÜZENLEME: joystick'i ve sağ düğme grubunu sürükleyerek taşı"
	h.add_child(edit_lbl)
	for b in [["Sıfırla", reset_layout], ["Bitti", end_edit]]:
		var bt := Button.new()
		bt.text = b[0]
		bt.custom_minimum_size = Vector2(110, 50)
		bt.focus_mode = Control.FOCUS_NONE
		bt.pressed.connect(b[1])
		h.add_child(bt)
	apply_layout()


# ------------------------------------------------------------ cihaz profili
## İşlemci çekirdeği, ekran çözünürlüğü ve GPU adına göre ilk ayar (kullanıcı sonra değiştirebilir)
static func detect_profile() -> Dictionary:
	var cores := OS.get_processor_count()
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var scr := DisplayServer.screen_get_size()
	var score := 0
	score += 2 if cores >= 8 else (1 if cores >= 6 else 0)
	for hi in ["adreno (tm) 7", "adreno (tm) 6", "mali-g7", "mali-g6", "immortalis", "xclipse", "nvidia", "radeon", "geforce"]:
		if hi in gpu:
			score += 2
			break
	for lo in ["mali-4", "mali-t", "adreno (tm) 3", "adreno (tm) 4", "powervr", "llvmpipe", "swiftshader"]:
		if lo in gpu:
			score -= 2
	if scr.x * scr.y > 2400 * 1080:
		score -= 1
	var q := clampi(score, 0, 3)
	var name: String = ["Düşük", "Orta", "Yüksek", "Ultra"][q]
	return {"quality": q, "fps": 30 if q == 0 else 60, "name": "%s (%d çekirdek, %s)" % [name, cores, gpu if gpu != "" else "bilinmeyen GPU"]}

func apply_auto_profile() -> void:
	var p := detect_profile()
	GameState.settings["quality"] = p["quality"]
	GameState.settings["fps"] = p["fps"]
	GameState.settings["profile"] = p["name"]
	GameState.save_settings()
	if main.atmo:
		main.atmo.apply_settings()


# ------------------------------------------------------------ düzen
func joy_rest() -> Vector2:
	var vs: Vector2 = ui.get_viewport().get_visible_rect().size
	var lay: Dictionary = GameState.settings.get("layout", {})
	if lay.has("joy"):
		return Vector2(lay["joy"][0], lay["joy"][1]).clamp(Vector2(60, 60), vs - Vector2(60, 60))
	return Vector2(vs.x - 150, vs.y - 150) if GameState.settings.get("left_hand", false) else Vector2(150, vs.y - 150)

func joy_zone(p: Vector2) -> bool:
	var vs: Vector2 = ui.get_viewport().get_visible_rect().size
	var r := joy_rest()
	if GameState.settings.get("layout", {}).has("joy"):
		return p.distance_to(r) < 230.0
	if GameState.settings.get("left_hand", false):
		return p.x > vs.x * 0.55 and p.y > vs.y * 0.4
	return p.x < vs.x * 0.45 and p.y > vs.y * 0.4

func apply_layout() -> void:
	var box: Control = ui.action_box
	var lay: Dictionary = GameState.settings.get("layout", {})
	var vs: Vector2 = ui.get_viewport().get_visible_rect().size
	var left: bool = GameState.settings.get("left_hand", false)
	if lay.has("actions"):
		box.set_anchors_preset(Control.PRESET_TOP_LEFT)
		box.grow_horizontal = Control.GROW_DIRECTION_END
		box.grow_vertical = Control.GROW_DIRECTION_END
		box.position = Vector2(lay["actions"][0], lay["actions"][1]).clamp(Vector2.ZERO, vs - Vector2(120, 120))
	elif left:
		box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		box.grow_horizontal = Control.GROW_DIRECTION_END
		box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		box.offset_left = 16
		box.offset_bottom = -16
	else:
		box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		box.offset_right = -16
		box.offset_bottom = -16
	ui.joystick.scale_r = float(GameState.settings.get("joy_size", 1.0))

func begin_edit() -> void:
	ui.close_all()
	editing = true
	edit_overlay.visible = true

func end_edit() -> void:
	editing = false
	edit_overlay.visible = false
	GameState.save_settings()

func reset_layout() -> void:
	GameState.settings["layout"] = {}
	GameState.save_settings()
	apply_layout()

## Düzen düzenleme sırasında dokunma/sürükleme (ui._input'tan çağrılır). true = olay tüketildi
func edit_input(e: InputEvent) -> bool:
	if not editing:
		return false
	var pos: Vector2
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		pos = e.position
		if e.pressed:
			if edit_overlay.get_child(0).get_global_rect().has_point(pos):
				return false
			if ui.action_box.get_global_rect().has_point(pos):
				_drag = "actions"
				_drag_off = pos - ui.action_box.global_position
			elif pos.distance_to(joy_rest()) < 140.0:
				_drag = "joy"
		else:
			_drag = ""
		return true
	if (e is InputEventScreenDrag or e is InputEventMouseMotion) and _drag != "":
		pos = e.position
		var lay: Dictionary = GameState.settings.get("layout", {}).duplicate()
		if _drag == "joy":
			lay["joy"] = [pos.x, pos.y]
		else:
			var p := pos - _drag_off
			lay["actions"] = [p.x, p.y]
		GameState.settings["layout"] = lay
		apply_layout()
		return true
	return false


# ------------------------------------------------------------ kumanda + jiroskop
func pad_move() -> Vector2:
	var pads := Input.get_connected_joypads()
	pad_connected = not pads.is_empty()
	if not pad_connected:
		return Vector2.ZERO
	var d: int = pads[0]
	var v := Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
	return v if v.length() > DEAD else Vector2.ZERO

func _process(delta: float) -> void:
	if main == null or main.player == null:
		return
	var pl = main.player
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var d: int = pads[0]
		var look := Vector2(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X), Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y))
		if look.length() > DEAD:
			pl.add_look(look * 520.0 * delta)
	if GameState.settings.get("gyro", false):
		var g := Input.get_gyroscope()
		if g.length() > 0.02:
			# yatay ekran: cihazın x ekseni yukarı-aşağı, y ekseni sağa-sola bakış
			pl.add_look(Vector2(-g.x, -g.y) * float(GameState.settings.get("gyro_sens", 1.0)) * 260.0 * delta)

func _input(e: InputEvent) -> void:
	if not (e is InputEventJoypadButton) or not e.pressed or main == null:
		return
	pad_button(e.button_index)

## Kumanda düğmesi eşlemesi (test edilebilir olsun diye ayrı)
func pad_button(b: int) -> String:
	var pl = main.player
	match b:
		JOY_BUTTON_A:
			pl.jump_req = true
			return "zıpla"
		JOY_BUTTON_X:
			main.do_dig()
			return "kaz"
		JOY_BUTTON_Y:
			main.do_interact()
			return "etkileşim"
		JOY_BUTTON_B:
			pl.crouching = not pl.crouching
			return "çömel"
		JOY_BUTTON_LEFT_SHOULDER:
			pl.auto_run = not pl.auto_run
			return "oto-koş"
		JOY_BUTTON_RIGHT_SHOULDER:
			main.toggle_detector()
			return "dedektör"
		JOY_BUTTON_BACK:
			pl.toggle_view()
			return "görünüm"
		JOY_BUTTON_START:
			ui.close_all()
			ui.settings_modal.visible = true
			return "ayarlar"
	return ""
