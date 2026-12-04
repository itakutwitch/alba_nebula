extends Node3D
## Alba Nebula (Godot) : écran titre et sauvegardes, le Comet (hub) et ses dômes, les niveaux
## exportés du jeu navigateur, les boss, et le menu pause (Entrée / Échap / Start).

const LevelScript := preload("res://scripts/level.gd")
const AlbaScript := preload("res://scripts/alba.gd")
const ThingsScript := preload("res://scripts/things.gd")
const BossScript := preload("res://scripts/bosses.gd")
const HubScript := preload("res://scripts/hub.gd")
const SaveScript := preload("res://scripts/save.gd")
const UIScript := preload("res://scripts/ui.gd")
const AudioScript := preload("res://scripts/audio.gd")

var all: Dictionary
var save                  # save.gd
var ui                    # ui.gd
var audio                 # audio.gd
var was_flying := false
var level                 # level.gd node
var level_id := ""
var alba                  # alba.gd node
var things                # things.gd node
var boss = null           # bosses.gd node, in boss levels
var hub = null            # hub.gd node, on the Comet
var state := "title"      # title | play
var toast: Label
var toast_t := 0.0
var fade: ColorRect
var hearts: Label
var hearts_t := 0.0
var boss_bar: Label
var cp_body = null        # checkpoint world reached in this level
var busy := 0.0           # a death, a star or a trip is being played out
var after_busy := ""      # respawn | star | warp | fadein
var warp_to := ""
var warp_from := ""       # galaxy to come back to on the Comet
var warped := false
var dome_open := false
var menu_cool := 0.0
var persist_t := 0.0
var talking := false
var talk_then: Callable = Callable()
var arrive_msg := ""      # what Lyra says when Alba is back on the Comet
var arrive_t := 0.0
var idle_t := 0.0
var title_root: Node3D
var title_cam: Camera3D
var title_planet: Node3D


func _ready() -> void:
	_setup_inputs()
	_setup_world()
	_setup_audio()
	save = SaveScript.new()
	save.load_all()
	_apply_volume("m", save.settings.m)
	_apply_volume("s", save.settings.s)
	var f := FileAccess.open("res://levels/levels.json", FileAccess.READ)
	all = JSON.parse_string(f.get_as_text())
	alba = Node3D.new()
	alba.set_script(AlbaScript)
	alba.name = "Alba"
	add_child(alba)
	audio = Node.new()
	audio.set_script(AudioScript)
	add_child(audio)
	alba.audio = audio
	alba.fell_in_void.connect(_on_void)
	alba.died.connect(_on_died)
	alba.hurt_taken.connect(func(): hearts_t = 3.0)
	_setup_hud()
	ui = CanvasLayer.new()
	ui.set_script(UIScript)
	add_child(ui)
	ui.build(save)
	ui.slot_chosen.connect(_on_slot)
	ui.mission_chosen.connect(_on_mission)
	ui.dome_closed.connect(_on_dome_closed)
	ui.resume.connect(_on_resume)
	ui.to_hub.connect(_on_pause_hub)
	ui.to_title.connect(_on_pause_title)
	ui.volume.connect(_apply_volume)
	ui.talk_closed.connect(_on_talk_closed)
	_setup_title_scene()
	show_title()


func _setup_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(fade)
	hearts = Label.new()
	hearts.position = Vector2(24, 20)
	hearts.add_theme_font_size_override("font_size", 26)
	hearts.add_theme_color_override("font_color", Color("ff8fb1"))
	hearts.add_theme_constant_override("outline_size", 6)
	hearts.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.2))
	cl.add_child(hearts)
	toast = Label.new()
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.offset_left = -260
	toast.offset_right = 260
	toast.offset_top = 90
	toast.offset_bottom = 150
	toast.add_theme_font_size_override("font_size", 40)
	toast.add_theme_color_override("font_color", Color("ffe27a"))
	toast.add_theme_constant_override("outline_size", 8)
	toast.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.2))
	cl.add_child(toast)
	boss_bar = Label.new()
	boss_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	boss_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_bar.offset_left = -240
	boss_bar.offset_right = 240
	boss_bar.offset_top = -80
	boss_bar.offset_bottom = -30
	boss_bar.add_theme_font_size_override("font_size", 26)
	boss_bar.add_theme_color_override("font_color", Color("f0e6ff"))
	boss_bar.add_theme_constant_override("outline_size", 6)
	boss_bar.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.2))
	cl.add_child(boss_bar)


# ------------------------------------------------------------------ title screen
func _setup_title_scene() -> void:
	title_root = Node3D.new()
	add_child(title_root)
	title_planet = Node3D.new()
	title_planet.position = Vector3(26, -14, -80)
	title_root.add_child(title_planet)
	var sm := SphereMesh.new()
	sm.radius = 30.0
	sm.height = 60.0
	sm.radial_segments = 64
	sm.rings = 32
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color("8f8cff")
	pm.emission_enabled = true
	pm.emission = Color("23285e")
	pm.roughness = 0.9
	sm.material = pm
	var p := MeshInstance3D.new()
	p.mesh = sm
	title_planet.add_child(p)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 40.0
	tm.outer_radius = 48.0
	tm.rings = 96
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.85, 0.8, 1.0, 0.45)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.emission_enabled = true
	rm.emission = Color("4a3a80")
	tm.material = rm
	ring.mesh = tm
	ring.scale = Vector3(1, 0.05, 1)
	ring.rotation = Vector3(0.35, 0, 0.25)
	title_planet.add_child(ring)
	var moon := MeshInstance3D.new()
	var mm := SphereMesh.new()
	mm.radius = 3.0
	mm.height = 6.0
	var moonm := StandardMaterial3D.new()
	moonm.albedo_color = Color("e6f4ff")
	mm.material = moonm
	moon.mesh = mm
	moon.position = Vector3(-30, 22, -70)
	title_root.add_child(moon)
	title_cam = Camera3D.new()
	title_cam.fov = 60.0
	title_cam.far = 1000.0
	title_root.add_child(title_cam)


func show_title() -> void:
	state = "title"
	audio.stop()
	audio.duck(false)
	get_tree().paused = false
	if level:
		level.queue_free()
		level = null
	boss = null
	hub = null
	things = null
	busy = 0.0
	fade.color.a = 0.0
	dome_open = false
	alba.visible = false
	alba.controls = false
	title_root.visible = true
	title_cam.current = true
	ui.close_pause()
	ui.dome.visible = false
	ui.show_title(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_slot(i: int) -> void:
	var is_new: bool = save.play(i)
	ui.show_title(false)
	title_root.visible = false
	alba.visible = true
	alba.camera.current = true
	_enter("hub", "")
	if is_new:
		_face_deck(Vector3(0, 0, -1.2))
		arrive_msg = "intro"
		arrive_t = 1.0
	save.persist()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ levels
func load_level(id: String) -> void:
	if level:
		level.queue_free()
	level_id = id
	alba.fly_t = 0.0
	was_flying = false
	level = Node3D.new()
	level.set_script(LevelScript)
	level.name = "Level"
	add_child(level)
	level.build(all["levels"][id])
	alba.level = level
	alba.bodies = level.bodies
	things = Node3D.new()
	things.set_script(ThingsScript)
	level.add_child(things)
	var d: Dictionary = level.data
	var had := false
	if d.get("galaxy") != null and d.get("mission") != null:
		had = save.has(String(d.galaxy), int(d.mission))
	things.build(level, d, all.get("green", {}), save.has("fort", 2), had, save.cur.green.has(id))
	things.star_taken.connect(_on_star)
	things.audio = audio
	boss = null
	if d.get("boss") is Dictionary:
		boss = Node3D.new()
		boss.set_script(BossScript)
		level.add_child(boss)
		boss.build(things, level, d)
		boss.audio = audio
	hub = null
	if d.get("hub", false):
		hub = Node3D.new()
		hub.set_script(HubScript)
		hub.build(level.bodies[0], save)
	cp_body = null
	busy = 0.0
	fade.color.a = 0.0
	_spawn()


func _enter(id: String, back_from: String) -> void:
	state = "play"
	load_level(id)
	audio.duck(false)
	audio.track(String(level.data.get("music", "valse")))
	if hub and back_from != "":
		_face_deck(hub.arrival(back_from))
	hearts_t = 3.0


## Puts Alba on the Comet's deck, turned toward its middle.
func _face_deck(p: Vector3) -> void:
	alba.place(0, p)
	var f := Vector3(0, p.y, 4) - p
	f.y = 0.0
	if f.length_squared() > 0.01:
		alba.facing = f.normalized()
		alba.cam_f = alba.facing
		alba.camera.global_position = alba.pos + alba.up * 4.0 - alba.cam_f * 7.0


func _spawn() -> void:
	alba.hp = 3
	alba.dead = false
	alba.controls = true
	alba.hurt = 0.0
	alba.flight = null
	if cp_body != null:
		var B = level.bodies[cp_body]
		if B.flat:
			var la = B.land if B.land != null else [0, 0, 0]
			alba.place(cp_body, Vector3(la[0], la[1], la[2]))
		else:
			var dir := Vector3.UP
			for ln in level.data.get("links", []):
				if int(ln[1]) == cp_body:
					dir = (level.bodies[int(ln[0])].c - B.c).normalized()
			alba.place(cp_body, B.c + dir * B.r * 0.992)
		return
	var sp = level.data.get("spawn")
	if sp is Dictionary:
		var at: Array = sp.get("at", [0, 0, 0])
		alba.place(int(sp.get("on", 0)), Vector3(at[0], at[1], at[2]))
	elif sp is Array:
		alba.place(0, Vector3(sp[0], sp[1], sp[2]))
	else:
		alba.place(0, Vector3.ZERO)


func warp(id: String, back_from: String) -> void:
	audio.beep(220, 1800, 1.0, "sine", 0.12)
	busy = 1.0
	after_busy = "warp"
	warp_to = id
	warp_from = back_from
	warped = false
	alba.controls = false
	alba.vt = Vector3.ZERO


func _on_void() -> void:
	if hub and not alba.last_safe.is_empty():
		var ls: Dictionary = alba.last_safe
		alba.planet = ls.pi
		alba.pos = ls.pos
		alba.change_up(ls.up)
		alba.vt = Vector3.ZERO
		alba.vr = 0.0
		alba.grounded = true
	elif not alba.dead:
		_on_died("void")


func _on_died(_cause: String) -> void:
	alba.dead = true
	alba.controls = false
	if busy <= 0.0:
		audio.beep(440, 220, 0.7, "triangle", 0.1)
		busy = 2.2
		after_busy = "respawn"


func _on_star(kind: String) -> void:
	audio.duck(true, 0.3)
	audio.fx("jingle")
	alba.controls = false
	alba.vt = Vector3.ZERO
	var d: Dictionary = level.data
	if kind == "green":
		if save.add_green(level_id) and save.green_got() >= 9:
			arrive_msg = "green"
	elif d.get("galaxy") != null and d.get("mission") != null:
		if save.add_star(String(d.galaxy), int(d.mission)) and int(d.mission) == 2:
			var next_msg := {"jardin": "givre", "givre": "fort", "fort": "scope"}
			arrive_msg = String(next_msg.get(String(d.galaxy), ""))
	save.persist()
	toast.text = "Étoile obtenue !"
	toast_t = 2.4
	busy = 3.2
	after_busy = "star"


# ------------------------------------------------------------------ menus
func _can_pause() -> bool:
	return state == "play" and busy <= 0.0 and not dome_open and not talking and alba.flight == null and not alba.dead


## Opens the dialogue box; `then` runs once it is closed.
func talk(pages: Array, who := "Lyra", then := Callable(), at := Vector3.INF) -> void:
	talking = true
	talk_then = then
	audio.beep(660, 880, 0.12, "sine", 0.06)
	alba.controls = false
	alba.vt = Vector3.ZERO
	var target: Vector3 = at
	if at == Vector3.INF and hub:
		target = hub.lyra.global_position
	if hub and who == "Lyra":
		hub.lyra.talking = true
	if target != Vector3.INF:
		var f: Vector3 = target - alba.pos
		f -= alba.up * f.dot(alba.up)
		if f.length_squared() > 0.01:
			alba.facing = f.normalized()
	ui.open_talk(pages, who)


func _on_talk_closed() -> void:
	talking = false
	if hub:
		hub.lyra.talking = false
	menu_cool = 0.3
	if talk_then.is_valid():
		var t := talk_then
		talk_then = Callable()
		t.call()


func _arrival_talk(kind: String) -> void:
	match kind:
		"intro":
			talk(["Oh, enfin tu es réveillée. Je suis Lyra, et je t'ai trouvée flottante dans l'espace, toute seule…",
				"Alors je t'ai amenée ici. C'est mon vaisseau, le Comet ! Il est un peu cassé, mais c'est tout ce que j'ai…",
				"Dis-moi, tu pourrais m'aider ? Il faut récupérer du carburant !",
				"Va dans le dôme vert, là-bas. Tu y trouveras certainement quelque chose !"])
		"givre":
			talk(["Grâce à ton courage, une nouvelle nébuleuse est accessible. Fais attention à toi."])
		"fort":
			talk(["Tu as vaincu la Reine Taupe ! Le dernier dôme s'est ouvert, tout en haut du Comet. Il mène à une forteresse… Fais très attention à toi."])
		"scope":
			talk(["Tu as vaincu le Chevalier d'Ombre ! Le Comet a assez de carburant pour repartir… Tu vois le vieux télescope, à la proue ? On dit qu'il s'éveille à la lumière des étoiles vertes, cachées une par niveau. Va lui jeter un œil !"])
		"green":
			talk(["Les neuf étoiles vertes ! Tu les as toutes trouvées… Regarde la proue : le vieux télescope s'est mis à briller. Va voir ce qu'il montre !"])


func _use_scope() -> void:
	var at := Vector3(0, 0, 30)
	if save.green_got() < 9:
		if save.has("fort", 2):
			var n: int = save.green_got()
			talk(["Le télescope reste tout sombre… Il ne s'allume qu'à la lumière des étoiles vertes.",
				"On raconte qu'il y en a une dans chaque niveau, depuis que le Chevalier est tombé. Elles flottent là où personne n'ose aller : au-dessus du vide, ou tout là-haut dans le ciel.",
				"Il faudra du courage… et tes meilleurs sauts. Tends l'oreille : près d'elles, on entend tinter de petites clochettes.",
				("Tu en as déjà trouvé %d sur 9. Continue !" % n) if n > 0 else "Tu n'en as encore trouvé aucune. Bonne chasse !"], "Lyra", Callable(), at)
		else:
			talk(["Ce vieux télescope ne montre que des étoiles très lointaines… Reviens plus tard, qui sait ?"], "Lyra", Callable(), at)
		return
	talk(["Quoi ?! Une constellation que je n'avais jamais vue… Elle dessine un chemin qui monte jusqu'aux étoiles.",
		"C'est très haut, et le chemin a l'air dangereux. Accroche-toi bien, Alba !"], "Lyra", func(): warp("cosmos:0", ""), at)


func _key_name(action: String) -> String:
	for ev in InputMap.action_get_events(action):
		var ke := ev as InputEventKey
		if ke:
			var k: Key = DisplayServer.keyboard_get_keycode_from_physical(ke.physical_keycode)
			return "[" + OS.get_keycode_string(k) + "]"
	return "[?]"


func _pad_name(action: String) -> String:
	var names := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_START: "Start", JOY_BUTTON_BACK: "Select"}
	for ev in InputMap.action_get_events(action):
		var jb := ev as InputEventJoypadButton
		if jb:
			return "[" + String(names.get(jb.button_index, "bouton %d" % jb.button_index)) + "]"
		var jm := ev as InputEventJoypadMotion
		if jm and jm.axis == JOY_AXIS_TRIGGER_LEFT:
			return "[LT]"
	return "[?]"


func _read_guide() -> void:
	var C := func(a: String) -> String: return _key_name(a) + " au clavier, " + _pad_name(a) + " à la manette"
	var mv := " ".join([_key_name("move_forward"), _key_name("move_left"), _key_name("move_back"), _key_name("move_right")])
	var cr := _key_name("crouch") + " / " + _pad_name("crouch")
	talk(["Un petit carnet tout corné… « Petit guide de la voyageuse des étoiles ». Quelqu'un a griffonné dans les marges.",
		"Se déplacer : " + mv + " (ou les flèches) au clavier, le stick gauche à la manette. Regarder autour de soi : la souris, ou le stick droit. Recentrer la caméra derrière toi : " + C.call("cam") + ".",
		"Sauter, parler, lire : " + C.call("jump") + ". Tournoyer : " + C.call("spin") + ". S'accroupir : " + C.call("crouch") + ". Menu pause : " + C.call("pause") + ".",
		"Le tournoiement fait tomber les slimes, active les étoiles propulseurs, et en l'air il te redonne un petit élan vers le haut. Une seule fois par saut !",
		"Double et triple saut : en courant, saute de nouveau juste au moment où tu touches le sol. Le deuxième saut monte plus haut, et le troisième encore plus.",
		"Saut en longueur : en pleine course, accroupis-toi " + cr + " puis saute aussitôt. Tu files très loin, mais tout près du sol.",
		"Saut arrière : à l'arrêt, reste accroupi et saute. Alba fait un salto en arrière, très haut.",
		"Salto latéral : en courant, repars d'un coup dans l'autre sens et saute pendant qu'Alba dérape. Un bond très haut, en tournant.",
		"Charge au sol : en plein saut, appuie sur " + cr + ". Alba fait une galipette, puis fonce droit vers le sol. Parfait pour viser un atterrissage… et pour écraser les slimes !",
		"Prise de rebord : si tu tombes contre le bord d'une plateforme, Alba s'y agrippe. Saute ou pousse vers le mur pour te hisser ; accroupis-toi ou tire en arrière pour lâcher prise.",
		"Note dans la marge : « Tournoyer tout en haut d'un saut, c'est le secret pour aller toujours un peu plus haut… ou un peu plus loin. »"],
		"Petit guide", Callable(), Vector3(-11.8, 0, -4.4))


func _on_mission(g: String, i: int) -> void:
	dome_open = false
	warp(g + ":" + str(i), "")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_dome_closed() -> void:
	dome_open = false
	menu_cool = 0.3
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_resume() -> void:
	ui.close_pause()
	audio.duck(false, 0.6)
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_pause_hub() -> void:
	_on_resume()
	var g = level.data.get("galaxy")
	warp("hub", String(g) if g != null else "")


func _on_pause_title() -> void:
	save.persist()
	show_title()


func _setup_audio() -> void:
	for nm in ["Music", "SFX"]:
		if AudioServer.get_bus_index(nm) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, nm)
			AudioServer.set_bus_send(i, "Master")


func _apply_volume(kind: String, v: float) -> void:
	if kind == "s" and audio and state == "play":
		audio.beep(660, 880, 0.12, "sine", 0.08)
	var i := AudioServer.get_bus_index("Music" if kind == "m" else "SFX")
	if i >= 0:
		AudioServer.set_bus_mute(i, v <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


# ------------------------------------------------------------------ loop
func _physics_process(delta: float) -> void:
	if state != "play" or level == null:
		return
	level.tick(delta)
	save.cur.time = float(save.cur.time) + delta
	persist_t += delta
	if persist_t > 5.0:
		persist_t = 0.0
		save.persist()
	if hub:
		hub.tick(delta, alba)
		# the feather's flight has its own music
		var flying: bool = alba.fly_t > 0.0
		if flying and not was_flying:
			audio.track("envol")
			audio.beep(440, 1760, 0.6, "sine", 0.1)
		elif was_flying and not flying:
			audio.track("valse")
			audio.beep(880, 440, 0.4, "sine", 0.06)
		was_flying = flying
	if arrive_msg != "" and busy <= 0.0 and hub and not talking:
		arrive_t -= delta
		if arrive_t <= 0.0:
			var m := arrive_msg
			arrive_msg = ""
			_arrival_talk(m)
	# in front of an open dome, the jump button opens the choice of stars
	if menu_cool > 0.0:
		menu_cool -= delta
		if menu_cool <= 0.0 and busy <= 0.0:
			alba.controls = true
	if hub and not dome_open and not talking and menu_cool <= 0.0 and busy <= 0.0 and alba.controls and alba.grounded \
			and Input.is_action_just_pressed("jump"):
		var g: String = hub.dome_at(alba.pos)
		var lyra_ok: bool = hub.lyra.can_talk(alba.pos, alba.facing)
		if hub.near_feather(alba.pos):
			alba.fly_t = 40.0
			alba.grounded = false
			alba.vr = 9.0
		elif hub.near_book(alba.pos) and not lyra_ok:
			_read_guide()
		elif g != "":
			dome_open = true
			alba.controls = false
			alba.vt = Vector3.ZERO
			ui.open_dome(g)
			audio.beep(500, 1000, 0.3, "sine", 0.08)
		elif hub.near_scope(alba.pos, alba.facing) and not lyra_ok:
			_use_scope()
		elif lyra_ok:
			talk(["Bienvenue sur mon vaisseau !"])
	if busy > 0.0 and after_busy == "star":
		alba._animate(delta, 0.0)       # Alba rises away with her star
	else:
		alba.step(delta)
	things.tick(delta, alba)
	if boss:
		boss.tick(delta, alba)
	# checkpoints: reaching a checkpoint world
	if level.data.get("cps", false) and alba.grounded and not alba.dead:
		var B = level.bodies[alba.planet]
		if B.flat and B.cp:
			cp_body = alba.planet
	if alba.grounded and Input.get_vector("move_left", "move_right", "move_back", "move_forward").length() < 0.1:
		idle_t += delta
	else:
		idle_t = 0.0
	if busy > 0.0:
		_busy_step(delta)


func _busy_step(delta: float) -> void:
	busy -= delta
	match after_busy:
		"respawn":
			fade.color.a = clampf((2.2 - busy) / 0.6, 0.0, 1.0) if busy > 0.6 else clampf(busy / 0.6, 0.0, 1.0)
			if busy <= 0.6 and alba.dead:
				var on_boss: bool = boss != null and not boss.done and alba.planet == boss.pi
				save.cur.lives = int(save.cur.lives) - 1
				if save.cur.lives <= 0:
					save.cur.lives = 4
					cp_body = null
				elif on_boss:
					cp_body = boss.pi
				save.persist()
				_spawn()
				if boss:
					boss.reset()
				hearts_t = 3.0
		"star":
			alba.pos += alba.up * delta * clampf(3.2 - busy - 1.6, 0.0, 9.0) * 8.0
			fade.color.a = clampf((1.2 - busy) / 0.6, 0.0, 1.0)
			if busy <= 0.0:
				var g = level.data.get("galaxy")
				_enter("hub", String(g) if g != null else "")
				fade.color.a = 1.0
				busy = 0.6
				after_busy = "fadein"
				arrive_t = 0.8
				return
		"warp":
			fade.color.a = clampf(1.0 - absf(busy - 0.5) / 0.5, 0.0, 1.0)
			if busy <= 0.5 and not warped:
				warped = true
				_enter(warp_to, warp_from)
				busy = 0.5
				after_busy = "warp"
				warped = true
		"fadein":
			fade.color.a = clampf(busy / 0.6, 0.0, 1.0)
	if busy <= 0.0:
		busy = 0.0
		fade.color.a = 0.0


func _process(delta: float) -> void:
	if state == "title":
		title_planet.rotation.y += delta * 0.05
		title_cam.rotation.y = sin(Time.get_ticks_msec() / 9000.0) * 0.05
		return
	alba.update_camera(delta)
	toast_t -= delta
	toast.modulate.a = clampf(toast_t * 2.0, 0.0, 1.0)
	hearts_t -= delta
	hearts.text = "♥".repeat(alba.hp) + "♡".repeat(3 - alba.hp) + "   × " + str(save.cur.lives) + "     ★ " + str(save.total_got())
	var vis := maxf(hearts_t, idle_t - 3.0)
	hearts.modulate.a = clampf(vis * 2.0, 0.0, 1.0)
	boss_bar.visible = boss != null and boss.show_bar()
	if boss_bar.visible:
		boss_bar.text = boss.title + "   " + "◆".repeat(maxi(0, boss.hp)) + "◇".repeat(3 - maxi(0, boss.hp))


func _unhandled_input(event: InputEvent) -> void:
	if state != "play":
		return
	if event is InputEventMouseButton and event.is_pressed() and not dome_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("pause") and _can_pause():
		get_tree().paused = true
		ui.open_pause(hub != null)
		audio.duck(true)
		audio.beep(520, 780, 0.12, "sine", 0.05)
		get_viewport().set_input_as_handled()


## Actions clavier + manette (ajoutées en code pour ne pas alourdir project.godot).
## Touches « physiques » : W A S D devient Z Q S D tout seul sur un clavier AZERTY.
func _setup_inputs() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "spin": [KEY_E, KEY_SHIFT], "crouch": [KEY_C, KEY_CTRL],
		"cam": [KEY_Q], "pause": [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE],
	}
	var pad := {"jump": JOY_BUTTON_A, "spin": JOY_BUTTON_X, "cam": JOY_BUTTON_LEFT_SHOULDER, "pause": JOY_BUTTON_START}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
		if pad.has(action):
			var jb := InputEventJoypadButton.new()
			jb.button_index = pad[action]
			InputMap.action_add_event(action, jb)
	var axes := {"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
		"crouch": [JOY_AXIS_TRIGGER_LEFT, 1.0]}
	for action in axes:
		var jm := InputEventJoypadMotion.new()
		jm.axis = axes[action][0]
		jm.axis_value = axes[action][1]
		InputMap.action_add_event(action, jm)
	InputMap.action_set_deadzone("crouch", 0.5)


func _setup_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.03, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.85)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var dot := SphereMesh.new()
	dot.radius = 0.6
	dot.height = 1.2
	dot.radial_segments = 6
	dot.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 1, 0.92)
	dot.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dot
	mm.instance_count = 500
	for i in mm.instance_count:
		var p := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * rng.randf_range(400.0, 700.0)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.5, 1.6)), p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
