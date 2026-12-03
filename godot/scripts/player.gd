extends CharacterBody3D
## Alba (forme provisoire) : marche autour des planètes avec une gravité sphérique.
## La planète la plus proche attire Alba ; la caméra la suit en restant "au-dessus" d'elle.

const GRAVITY := 26.0
const JUMP := 11.0
const SPEED := 7.2

var planets: Array = []
var up := Vector3.UP
var vertical := 0.0          # speed along "up"
var facing := Vector3.FORWARD
var cam_pivot: Node3D
var camera: Camera3D
var body_mesh: MeshInstance3D


func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.4
	col.shape = cap
	col.position = Vector3(0, 0.7, 0)
	add_child(col)

	body_mesh = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.35
	cm.height = 1.4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.96, 0.95, 0.98)
	cm.material = mat
	body_mesh.mesh = cm
	body_mesh.position = Vector3(0, 0.7, 0)
	add_child(body_mesh)

	cam_pivot = Node3D.new()
	cam_pivot.top_level = true
	add_child(cam_pivot)
	camera = Camera3D.new()
	camera.position = Vector3(0, 3.5, 8.5)
	camera.rotation_degrees = Vector3(-18, 0, 0)
	cam_pivot.add_child(camera)
	camera.current = true


func _closest_planet() -> Dictionary:
	var best := {}
	var bd := INF
	for p in planets:
		var d: float = global_position.distance_to(p.center) - p.radius
		if d < bd:
			bd = d
			best = p
	return best


func _physics_process(delta: float) -> void:
	var p := _closest_planet()
	if p.is_empty():
		return
	var new_up: Vector3 = (global_position - p.center).normalized()
	up = up.slerp(new_up, clamp(delta * 10.0, 0.0, 1.0)).normalized()
	up_direction = up

	# camera-relative input on the tangent plane
	var cam_fwd := -cam_pivot.global_basis.z
	cam_fwd = (cam_fwd - up * cam_fwd.dot(up)).normalized()
	var cam_right := cam_fwd.cross(up).normalized()
	var input := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var want := (cam_fwd * input.y + cam_right * input.x) * SPEED

	if is_on_floor():
		vertical = -1.0   # small pull so Alba hugs the curve of the planet
		if Input.is_action_just_pressed("jump"):
			vertical = JUMP
	else:
		vertical -= GRAVITY * delta

	velocity = want + up * vertical
	move_and_slide()

	# keep Alba upright on the planet and turned toward where she walks
	if want.length() > 0.1:
		facing = facing.slerp(want.normalized(), clamp(delta * 12.0, 0.0, 1.0))
	facing = (facing - up * facing.dot(up)).normalized()
	if facing.length() < 0.01:
		facing = cam_fwd
	global_basis = Basis.looking_at(facing, up)

	# camera: follows behind, slowly turning to match the local "up"
	cam_pivot.global_position = cam_pivot.global_position.lerp(global_position, clamp(delta * 8.0, 0.0, 1.0))
	var target := Basis.looking_at(cam_fwd if cam_fwd.length() > 0.01 else facing, up)
	cam_pivot.global_basis = cam_pivot.global_basis.slerp(target.orthonormalized(), clamp(delta * 5.0, 0.0, 1.0)).orthonormalized()

	# fell into the void: back to the start
	if global_position.length() > 120.0:
		global_position = Vector3(0, 8.5, 0)
		vertical = 0.0
