extends Node3D
## Alba Nebula (Godot) : charge les niveaux exportés du jeu navigateur et y place Alba.
## Étape 1 du portage : déplacements, sauts et caméra. Pour tester, on peut changer de niveau :
##   Tab / Maj+Tab (ou Select à la manette) = niveau suivant / précédent, R = revenir au départ.

const LevelScript := preload("res://scripts/level.gd")
const AlbaScript := preload("res://scripts/alba.gd")
const ThingsScript := preload("res://scripts/things.gd")
const BossScript := preload("res://scripts/bosses.gd")

var all: Dictionary
var ids: Array = []
var index := 1               # start on the first garden level
var level   # level.gd node
var alba    # alba.gd node
var things   # things.gd node
var boss = null   # bosses.gd node, in boss levels
var boss_bar: Label
var label: Label
var label_t := 0.0
var toast: Label
var toast_t := 0.0
var fade: ColorRect
var hearts: Label
var hearts_t := 0.0
var lives := 4
var cp_body = null          # checkpoint world reached in this level
var busy := 0.0             # a death or a star is being played out
var after_busy := ""        # "respawn" | "next"


func _ready() -> void:
	_setup_inputs()
	_setup_world()
	var f := FileAccess.open("res://levels/levels.json", FileAccess.READ)
	all = JSON.parse_string(f.get_as_text())
	ids = all["levels"].keys()
	alba = Node3D.new()
	alba.set_script(AlbaScript)
	alba.name = "Alba"
	add_child(alba)
	alba.fell_in_void.connect(_on_void)
	alba.died.connect(_on_died)
	alba.hurt_taken.connect(func(): hearts_t = 3.0)
	var cl := CanvasLayer.new()
	add_child(cl)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(fade)
	label = Label.new()
	label.position = Vector2(24, 18)
	label.add_theme_font_size_override("font_size", 22)
	cl.add_child(label)
	hearts = Label.new()
	hearts.position = Vector2(24, 56)
	hearts.add_theme_font_size_override("font_size", 26)
	hearts.add_theme_color_override("font_color", Color("ff8fb1"))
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
	load_level(ids[index])


func load_level(id: String) -> void:
	if level:
		level.queue_free()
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
	things.build(level, level.data, all.get("green", {}), true)
	things.star_taken.connect(_on_star)
	boss = null
	if level.data.get("boss") is Dictionary:
		boss = Node3D.new()
		boss.set_script(BossScript)
		level.add_child(boss)
		boss.build(things, level, level.data)
	cp_body = null
	busy = 0.0
	fade.color.a = 0.0
	_spawn()
	label.text = String(all["levels"][id].get("name", id))
	label_t = 3.0


func _spawn() -> void:
	alba.hp = 3
	alba.dead = false
	alba.controls = true
	alba.hurt = 0.0
	alba.flight = null
	if cp_body != null:
		var B = level.bodies[cp_body]
		var la = B.land if B.land != null else [0, 0, 0]
		alba.place(cp_body, Vector3(la[0], la[1], la[2]))
		return
	var sp = level.data.get("spawn")
	if sp is Dictionary:
		var at: Array = sp.get("at", [0, 0, 0])
		alba.place(int(sp.get("on", 0)), Vector3(at[0], at[1], at[2]))
	elif sp is Array:
		alba.place(0, Vector3(sp[0], sp[1], sp[2]))
	else:
		alba.place(0, Vector3.ZERO)


func _on_void() -> void:
	if level.data.get("hub", false) and not alba.last_safe.is_empty():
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
		busy = 2.2
		after_busy = "respawn"


func _on_star(kind: String) -> void:
	alba.controls = false
	alba.vt = Vector3.ZERO
	toast.text = "Étoile obtenue !"
	toast_t = 2.4
	busy = 3.2
	after_busy = "next"


func _physics_process(delta: float) -> void:
	level.tick(delta)
	if busy > 0.0 and after_busy == "next":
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
	if busy > 0.0:
		busy -= delta
		if after_busy == "respawn":
			fade.color.a = clampf((2.2 - busy) / 0.6, 0.0, 1.0) if busy > 0.6 else clampf(busy / 0.6, 0.0, 1.0)
			if busy <= 0.6 and alba.dead:
				if lives <= 1:
					lives = 4
					cp_body = null
				else:
					lives -= 1
				_spawn()
				if boss:
					boss.reset()
				hearts_t = 3.0
		elif after_busy == "next":
			alba.pos += alba.up * delta * clampf(3.2 - busy - 1.6, 0.0, 9.0) * 8.0
			fade.color.a = clampf((1.2 - busy) / 0.6, 0.0, 1.0)
			if busy <= 0.0:
				index = (index + 1) % ids.size()
				load_level(ids[index])
		if busy <= 0.0:
			fade.color.a = 0.0


func _process(delta: float) -> void:
	alba.update_camera(delta)
	if label_t > 0.0:
		label_t -= delta
		label.modulate.a = clampf(label_t, 0.0, 1.0)
	toast_t -= delta
	toast.modulate.a = clampf(toast_t * 2.0, 0.0, 1.0)
	hearts_t -= delta
	hearts.text = "♥".repeat(alba.hp) + "♡".repeat(3 - alba.hp) + "   × " + str(lives)
	hearts.modulate.a = clampf(hearts_t, 0.0, 1.0)
	boss_bar.visible = boss != null and boss.show_bar()
	if boss_bar.visible:
		boss_bar.text = boss.title + "   " + "◆".repeat(maxi(0, boss.hp)) + "◇".repeat(3 - maxi(0, boss.hp))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event.is_action_pressed("next_level"):
		var back := Input.is_key_pressed(KEY_SHIFT)
		index = (index + (ids.size() - 1 if back else 1)) % ids.size()
		load_level(ids[index])
	if event.is_action_pressed("respawn"):
		_spawn()


## Actions clavier + manette (ajoutées en code pour ne pas alourdir project.godot).
## Touches « physiques » : W A S D devient Z Q S D tout seul sur un clavier AZERTY.
func _setup_inputs() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "spin": [KEY_E, KEY_SHIFT], "crouch": [KEY_C, KEY_CTRL],
		"cam": [KEY_Q], "next_level": [KEY_TAB], "respawn": [KEY_R],
	}
	var pad := {"jump": JOY_BUTTON_A, "spin": JOY_BUTTON_X, "cam": JOY_BUTTON_LEFT_SHOULDER, "next_level": JOY_BUTTON_BACK}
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
