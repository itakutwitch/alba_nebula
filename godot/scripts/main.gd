extends Node3D
## Prototype d'Alba Nebula : une petite planète, Alba (forme provisoire), une étoile à attraper.
## Toute la scène est construite en code pour rester simple à lire et à modifier.

const PlayerScript := preload("res://scripts/player.gd")

var planets: Array[Dictionary] = []   # {center: Vector3, radius: float}
var star: Node3D
var player: CharacterBody3D


func _ready() -> void:
	_setup_inputs()
	_setup_world()
	_add_planet(Vector3.ZERO, 8.0, Color(0.55, 0.8, 0.45))
	_add_planet(Vector3(0, 6, -26), 5.0, Color(0.6, 0.7, 0.95))
	_add_star(Vector3(0, 6, -26) + Vector3(0, 5.0 + 1.2, 0))

	player = CharacterBody3D.new()
	player.set_script(PlayerScript)
	player.name = "Alba"
	add_child(player)
	player.global_position = Vector3(0, 8.5, 0)
	player.planets = planets


func _process(delta: float) -> void:
	if star:
		star.rotate_y(delta * 2.0)
		if player and player.global_position.distance_to(star.global_position) < 1.6:
			star.queue_free()
			star = null
			print("Étoile obtenue !")


## Actions clavier + manette (ajoutées en code pour ne pas alourdir project.godot).
## Touches « physiques » : W A S D devient Z Q S D tout seul sur un clavier AZERTY.
func _setup_inputs() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "spin": [KEY_E, KEY_SHIFT], "crouch": [KEY_C, KEY_CTRL],
	}
	var pad := {"jump": JOY_BUTTON_A, "spin": JOY_BUTTON_X}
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
	# left stick
	var axes := {"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0]}
	for action in axes:
		var jm := InputEventJoypadMotion.new()
		jm.axis = axes[action][0]
		jm.axis_value = axes[action][1]
		InputMap.action_add_event(action, jm)


func _setup_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.03, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.8)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	# a few far stars in the sky
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var dot := SphereMesh.new()
	dot.radius = 0.25
	dot.height = 0.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 1, 0.9)
	dot.material = mat
	for i in 200:
		var m := MeshInstance3D.new()
		m.mesh = dot
		m.position = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * 180.0
		add_child(m)


func _add_planet(center: Vector3, radius: float, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	sm.material = mat
	mesh.mesh = sm
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	body.add_child(col)
	add_child(body)
	planets.append({"center": center, "radius": radius})


func _add_star(pos: Vector3) -> void:
	star = Node3D.new()
	var m := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(1.0, 1.0, 0.35)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.85, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1, 0.75, 0.1)
	pm.material = mat
	m.mesh = pm
	star.add_child(m)
	add_child(star)
	star.global_position = pos
