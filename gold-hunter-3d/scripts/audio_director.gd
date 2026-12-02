class_name AudioDirector
extends Node
## Ses yönetmeni: yüzeye bağlı ayak sesleri, rakip kazılarının 3D konumsal sesi,
## duruma göre katmanlanan dinamik müzik ve Türkçe sesli anlatım (cihazın metin-okuma motoru).

var main
var steps := {}
var step_player: AudioStreamPlayer3D
var music: AudioStreamPlayer
var tension: AudioStreamPlayer
var rival_players := {}
var _step_acc := 0.0
var _variant := 0
var last_surface := ""
var music_target := -80.0
var tension_target := -80.0
var tts_voice := ""


func _ready() -> void:
	for sfc in ["grass", "sand", "gravel", "stone", "water"]:
		steps[sfc] = [Sfx.step(sfc, 0), Sfx.step(sfc, 1), Sfx.step(sfc, 2)]
	step_player = AudioStreamPlayer3D.new()
	step_player.unit_size = 4.0
	step_player.volume_db = -6
	main.player.add_child(step_player)
	music = AudioStreamPlayer.new()
	music.stream = Sfx.music()
	music.volume_db = -80
	add_child(music)
	tension = AudioStreamPlayer.new()
	tension.stream = Sfx.tension()
	tension.volume_db = -80
	add_child(tension)
	music.play()
	tension.play()
	var voices := DisplayServer.tts_get_voices_for_language("tr") if _tts_ok() else PackedStringArray()
	if voices.size() > 0:
		tts_voice = voices[0]


func _tts_ok() -> bool:
	return ProjectSettings.get_setting("audio/general/text_to_speech", false) and DisplayServer.get_name() != "headless"


func narration_available() -> bool:
	return tts_voice != ""


## Türkçe anlatım: ayarlarda açıksa ve cihazda Türkçe ses varsa okunur
func narrate(text: String) -> bool:
	if not GameState.settings.get("narration", false) or tts_voice == "":
		return false
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, tts_voice, 80)
	return true


func surface_at(p: Vector3) -> String:
	var w: World = main.world
	if main.in_cave:
		return "water" if main._in_flood else "stone"
	if World.river_dist(p.x, p.z) < 3.6 or w.in_groundwater(p.x, p.z):
		return "water"
	if w.lake_r > 0.0 and Vector2(p.x, p.z).distance_to(w.lake_center) < w.lake_r:
		return "water"
	var dug := w.base_height_at(p.x, p.z) - w.height_at(p.x, p.z)
	if Vector2(p.x, p.z).distance_to(World.DESERT) < World.DESERT_R:
		return "sand"
	if absf(dug) > 0.05 or Vector2(p.x, p.z).distance_to(World.RUIN_CENTER) < 9.0:
		return "gravel"
	return "grass"


func _process(delta: float) -> void:
	var pl: Player = main.player
	if pl == null:
		return
	# ayak sesleri: yerdeyken ve yürürken adım temposunda
	var sp := Vector2(pl.velocity.x, pl.velocity.z).length()
	if pl.is_on_floor() and sp > 0.6 and not pl.driving and not pl.frozen:
		_step_acc += delta * sp
		if _step_acc >= 1.35:
			_step_acc = 0.0
			last_surface = surface_at(pl.global_position)
			_variant = (_variant + 1) % 3
			step_player.stream = steps[last_surface][_variant]
			step_player.pitch_scale = randf_range(0.92, 1.08)
			step_player.play()
	# rakip kazıları: konumsal 3D ses (mesafe ve yöne göre)
	for r in main.npcs.list:
		if r["kind"] != "rival":
			continue
		var node: Node3D = r["node"]
		if not rival_players.has(node):
			var ap := AudioStreamPlayer3D.new()
			ap.stream = main.snd["dig"]
			ap.unit_size = 6.0
			ap.max_distance = 45.0
			node.add_child(ap)
			rival_players[node] = ap
		var a: AudioStreamPlayer3D = rival_players[node]
		if r["state"] == "dig" and not main.in_cave and not a.playing and fmod(float(r["timer"]), 1.2) < delta * 2.0:
			a.play()
	# dinamik müzik: keşif teması gündüz sakin; gerilim katmanı güçlü sinyal, yeraltı, gece ve rakip yakınlığında yükselir
	var tens := 0.0
	tens = maxf(tens, clampf((main.cur_signal - 0.4) * 1.6, 0.0, 1.0))
	if main.in_cave:
		tens = maxf(tens, 0.7)
	if GameState.time_of_day < 5.5 or GameState.time_of_day > 20.5:
		tens = maxf(tens, 0.35)
	for r in main.npcs.list:
		if r["kind"] == "rival" and r["node"].global_position.distance_to(pl.global_position) < 15.0:
			tens = maxf(tens, 0.5)
	var on: bool = GameState.settings.get("music", true)
	music_target = linear_to_db(0.22 * (1.0 - tens * 0.7)) if on else -80.0
	tension_target = linear_to_db(maxf(0.0001, 0.5 * tens)) if on else -80.0
	music.volume_db = move_toward(music.volume_db, music_target, delta * 12.0)
	tension.volume_db = move_toward(tension.volume_db, tension_target, delta * 12.0)
