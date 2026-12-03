extends Node3D
## Lyra, la gardienne du Comet : même silhouette qu'Alba, en tenue de ciel nocturne avec une
## petite lune au-dessus de l'épaule. Elle se tourne vers Alba, parle, et rit quand Alba tournoie près d'elle.

var body: Node3D
var arms: Array = []
var moon: MeshInstance3D
var amuse := 0.0
var talking := false
var yaw := PI


func _mat(col: Color, rough := 0.7, emi := Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if emi != Color.BLACK:
		m.emission_enabled = true
		m.emission = emi
	return m


func _mi(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func build() -> void:
	body = Node3D.new()
	add_child(body)
	var night := _mat(Color("1e2a5a"), 0.6, Color("0a1030"))
	var hood := _mat(Color("2a3670"), 0.8)
	var skin := _mat(Color(1.0, 0.88, 0.8), 0.6)
	var hair := _mat(Color("3a4a8a"), 0.6)
	var dark := _mat(Color(0.2, 0.22, 0.35), 0.4)
	var star := _mat(Color.WHITE, 0.5, Color("fff2c0"))
	var gold := _mat(Color("ffe27a"), 0.5, Color("9a7a10"))
	var dm := CylinderMesh.new()
	dm.top_radius = 0.18
	dm.bottom_radius = 0.42
	dm.height = 0.75
	_mi(dm, night, Vector3(0, 0.55, 0), body)
	var hm := SphereMesh.new()
	hm.radius = 0.3
	hm.height = 0.58
	_mi(hm, skin, Vector3(0, 1.17, 0), body)
	var hd := SphereMesh.new()
	hd.radius = 0.36
	hd.height = 0.66
	var hood_m := _mi(hd, hood, Vector3(0, 1.24, 0.07), body)
	hood_m.scale = Vector3(1, 1, 0.9)
	var hr := CapsuleMesh.new()
	hr.radius = 0.22
	hr.height = 0.9
	var hair_m := _mi(hr, hair, Vector3(0, 0.95, 0.2), body)
	hair_m.rotation.x = 0.15
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var dot := SphereMesh.new()
	dot.radius = 0.014
	dot.height = 0.028
	dot.radial_segments = 6
	dot.rings = 3
	for i in 30:   # stars sprinkled on the dress and the hood
		var y := rng.randf_range(0.25, 0.9)
		var r := lerpf(0.42, 0.18, (y - 0.17) / 0.75) + 0.006
		var a := rng.randf() * TAU
		_mi(dot, gold if i % 4 == 0 else star, Vector3(sin(a) * r, y, cos(a) * r), body)
	for i in 18:
		var th := rng.randf() * PI * 0.45
		var ph := rng.randf() * TAU
		_mi(dot, gold if i % 3 == 0 else star, Vector3(0, 1.24, 0.07) + Vector3(sin(th) * sin(ph), cos(th), sin(th) * cos(ph)) * 0.365, body)
	for sx in [-1, 1]:
		var em := PrismMesh.new()
		em.size = Vector3(0.18, 0.22, 0.1)
		var ear := _mi(em, hood, Vector3(0.2 * sx, 1.58, 0.05), body)
		ear.rotation.z = -0.35 * sx
		var ey := SphereMesh.new()
		ey.radius = 0.05
		ey.height = 0.1
		_mi(ey, dark, Vector3(0.1 * sx, 1.17, -0.27), body)
		var arm_root := Node3D.new()
		arm_root.position = Vector3(0.2 * sx, 0.85, 0)
		body.add_child(arm_root)
		var am := CapsuleMesh.new()
		am.radius = 0.06
		am.height = 0.42
		_mi(am, night, Vector3(0, -0.18, 0), arm_root)
		arms.append(arm_root)
		var fm := CapsuleMesh.new()
		fm.radius = 0.07
		fm.height = 0.3
		_mi(fm, skin, Vector3(0.11 * sx, 0.1, 0), body)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.06
	tm.outer_radius = 0.12
	moon = _mi(tm, gold, Vector3(0.38, 1.75, 0), body)
	moon.rotation.x = PI / 2.0


func tick(dt: float, alba_pos: Vector3, alba_spinning: bool) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var d := alba_pos - global_position
	d.y = 0.0
	var dist := d.length()
	var want := PI
	if dist < 6.0 and dist > 0.01:
		want = atan2(-d.x, -d.z)    # the model looks along -Z
	yaw += wrapf(want - yaw, -PI, PI) * minf(1.0, dt * 4.0)
	rotation.y = yaw
	body.scale.y = 1.0 + 0.02 * sin(now * 2.2)
	arms[0].rotation.z = -0.3 - 0.05 * sin(now * 2.2)
	arms[1].rotation.z = 0.3 + 0.05 * sin(now * 2.2)
	if talking:
		arms[1].rotation.z = 0.8 + 0.15 * sin(now * 5.0)
	if alba_spinning and dist < 2.2 and not talking:
		amuse = 1.8
	if amuse > 0.0:   # giggles: little hops, hand over her mouth
		amuse -= dt
		var a := minf(1.0, minf(amuse / 0.4, (1.8 - amuse) / 0.15))
		body.position.y = absf(sin(now * 9.0)) * 0.05 * a
		body.rotation.z = sin(now * 4.5) * 0.07 * a
		arms[1].rotation.x = -2.1 * a
	else:
		body.position.y = 0.0
		body.rotation.z = 0.0
		arms[1].rotation.x = 0.0
	moon.position.y = 1.75 + sin(now * 1.6) * 0.06
	moon.rotation.z = now * 0.8


## True when Alba stands close and faces Lyra.
func can_talk(alba_pos: Vector3, facing: Vector3) -> bool:
	var d := global_position - alba_pos
	d.y = 0.0
	if d.length() > 2.2 or d.length() < 0.01:
		return false
	var f := facing
	f.y = 0.0
	return f.normalized().dot(d.normalized()) > 0.2
