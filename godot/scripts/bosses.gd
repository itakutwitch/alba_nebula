extends Node3D
## Les trois boss, portés du jeu navigateur :
##   Grand Slime (Jardin) : 3 bonds avec onde de choc, puis il ramollit -> tournoiement.
##   Reine Taupe (Givre) : nage sous la neige, jaillit 3 fois comme un dauphin, puis reste étourdie.
##   Chevalier d'Ombre (Forteresse) : 3 coups d'épée, puis une charge ; sonné s'il percute un mur.
## Chaque boss a 3 points de vie et libère une étoile violette.

signal defeated

var things            # things.gd node (gives the purple star)
var lv                # level.gd node
var pl                # the world the boss lives on
var pi := 0
var kind := "slime"
var title := ""
var hp := 3
var state := "wait"
var t := 0.0
var sq := 0.0
var sqv := 0.0
var spin_hit := false
var hit_t := 0.0
var done := false
var made: Array = []      # nodes to free on reset
var audio = null          # audio.gd

# shared parts
var g: Node3D
var inner: Node3D
var skin: StandardMaterial3D
var dizzy: Node3D
var bp := Vector3.ZERO    # flat bosses: local position on their world

# slime
const R := 2.2
var soft := 0.0
var hops := 0
var from := Vector3.ZERO
var to := Vector3.ZERO
var wave := -1.0
var ring: MeshInstance3D
var ring_m: StandardMaterial3D
var shell: MeshInstance3D
var shell_m: StandardMaterial3D

# mole
var dir := Vector3.UP
var a := Vector3.UP
var b := Vector3.UP
var fwd := Vector3.FORWARD
var leaps := 0
var mound: MeshInstance3D

# knight
const LIM := 9.1
var swings := 0
var struck := false
var walk := 0.0
var kdir := Vector3(0, 0, -1)
var legs: Array = []
var arms: Array = []
var torso: Node3D
var wedge_m: StandardMaterial3D
var lane: MeshInstance3D
var lane_m: StandardMaterial3D


# ------------------------------------------------------------------ helpers
func _m(col: Color, emi := Color.BLACK, rough := 0.7, metal := 0.0, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col, alpha)
	m.roughness = rough
	m.metallic = metal
	if emi != Color.BLACK:
		m.emission_enabled = true
		m.emission = emi
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _mesh(mesh: Mesh, mat: Material, pos := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if parent:
		parent.add_child(mi)
	return mi


func _sph(r: float, seg := 20) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = seg / 2
	return s


func _box(x: float, y: float, z: float) -> BoxMesh:
	var bx := BoxMesh.new()
	bx.size = Vector3(x, y, z)
	return bx


func _cyl(rt: float, rb: float, h: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	return c


static func tangent(v: Vector3, u: Vector3) -> Vector3:
	v -= u * v.dot(u)
	if v.length_squared() < 1e-6:
		v = Vector3(1, 0, 0) - u * u.x
	return v.normalized()


func _dizzy_ring(parent: Node3D, y: float) -> Node3D:
	var d := Node3D.new()
	d.position = Vector3(0, y, 0)
	var m := _m(Color("fff2b0"), Color("a08020"))
	for k in 4:
		var s := _mesh(_sph(0.14, 8), m, Vector3(cos(k * TAU / 4.0), 0, sin(k * TAU / 4.0)) * 0.9, d)
		s.scale = Vector3(1, 0.5, 1)
	d.visible = false
	parent.add_child(d)
	return d


func _sfx(f1: float, f2: float, d: float, type: String, v: float) -> void:
	if audio:
		audio.beep(f1, f2, d, type, v)


func _bounce(nw: Vector3, s: float, up_s: float, alba) -> void:
	alba.vt = nw * s
	alba.vr = up_s
	alba.grounded = false


func _start_intro(alba, target: Vector3) -> void:
	state = "intro"
	t = 0.0
	alba.controls = false
	alba.vt = Vector3.ZERO
	alba.spin_t = 0.0
	if audio:
		audio.duck(true)
	var f: Vector3 = target - alba.pos
	f -= alba.up * f.dot(alba.up)
	if f.length_squared() > 1e-4:
		alba.facing = f.normalized()
		alba.cam_f = f.normalized()


func _end_intro(alba) -> void:
	t = 0.0
	if audio:
		audio.track("finale" if kind == "knight" else "boss")
		audio.duck(false)
	if not alba.dead:
		alba.controls = true


func _release_star(world_pos: Vector3, up: Vector3) -> void:
	done = true
	g.visible = false
	if audio:
		audio.track(String(lv.data.get("music", "epique")))
		audio.beep(200, 1200, 0.8, "sine", 0.12)
		audio.beep(900, 1800, 0.5, "sine", 0.1, 0.2)
	things._add_star(world_pos, up, pi, "purple", null)
	defeated.emit()


# ------------------------------------------------------------------ build
func build(things_node, level_node, data: Dictionary) -> void:
	things = things_node
	lv = level_node
	var bd: Dictionary = data.boss
	pi = int(bd.get("on", 0))
	pl = lv.bodies[pi]
	if bd.get("mole", false):
		kind = "mole"
		title = "Reine Taupe"
	elif bd.get("knight", false):
		kind = "knight"
		title = "Chevalier d’Ombre"
	else:
		kind = "slime"
		title = "Grand Slime"
	var at: Array = bd.get("at", [0, 0, 0])
	bp = Vector3(at[0], 0, at[2])
	_make()


func reset() -> void:
	if done:
		return
	for n in made:
		if is_instance_valid(n):
			n.queue_free()
	made.clear()
	if audio:
		audio.track(String(lv.data.get("music", "epique")))
		audio.duck(false)
	hp = 3
	state = "wait"
	t = 0.0
	sq = 0.0
	sqv = 0.0
	soft = 0.0
	hops = 0
	wave = -1.0
	leaps = 0
	swings = 0
	struck = false
	legs.clear()
	arms.clear()
	var bd: Dictionary = lv.data.boss
	var at: Array = bd.get("at", [0, 0, 0])
	bp = Vector3(at[0], 0, at[2])
	_make()


func _make() -> void:
	g = Node3D.new()
	inner = Node3D.new()
	g.add_child(inner)
	made.append(g)
	match kind:
		"slime":
			_make_slime()
		"mole":
			_make_mole()
		"knight":
			_make_knight()


func _make_slime() -> void:
	pl.node.add_child(g)
	g.visible = false
	skin = _m(Color("6ad86a"), Color("1a5a10"), 0.3)
	var body := _mesh(_sph(R, 28), skin, Vector3(0, R * 0.8, 0), inner)
	body.scale = Vector3(1, 0.8, 1)
	shell_m = _m(Color("c8ffd0"), Color.BLACK, 0.1, 0.2, 0.72)
	shell = _mesh(_sph(R * 1.08, 28), shell_m, Vector3(0, R * 0.82, 0), inner)
	shell.scale = Vector3(1, 0.82, 1)
	var eye := _m(Color.WHITE)
	var pupil := _m(Color("1e2238"))
	for sx in [-1, 1]:
		var e := _mesh(_sph(0.34, 12), eye, Vector3(0.62 * sx, R * 1.05, R * 0.82), inner)
		_mesh(_sph(0.16, 10), pupil, Vector3(0, 0, 0.24), e)
		var brow := _mesh(_box(0.6, 0.12, 0.12), pupil, Vector3(0.62 * sx, R * 1.38, R * 0.78), inner)
		brow.rotation.z = -0.35 * sx
	var crown := _mesh(_cyl(0.5, 0.7, 0.5, 5), _m(Color("ffd84a"), Color("806010"), 0.3, 0.6), Vector3(0, R * 1.62, 0), inner)
	crown.name = "crown"
	dizzy = _dizzy_ring(inner, R * 1.9)
	ring_m = _m(Color("eaffd8"), Color("5a8a40"), 0.6, 0.0, 0.0)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.93
	tm.outer_radius = 1.0
	tm.rings = 48
	ring = _mesh(tm, ring_m)
	pl.node.add_child(ring)
	made.append(ring)


func _make_mole() -> void:
	add_child(g)
	g.visible = false
	skin = _m(Color("8a7aa0"), Color("120a20"), 0.85)
	var body := _mesh(_sph(1.5, 24), skin, Vector3(0, 1.3, 0), inner)
	body.scale = Vector3(1, 1.05, 1.25)
	var belly := _mesh(_sph(1.1, 18), _m(Color("e8dcf0")), Vector3(0, 1.1, 0.75), inner)
	belly.scale = Vector3(1, 1, 0.6)
	_mesh(_sph(0.28, 12), _m(Color("ff8ab0"), Color("401020")), Vector3(0, 1.75, 1.85), inner)
	var eyem := _m(Color("1e2238"))
	for sx in [-1, 1]:
		var e := _mesh(_sph(0.13, 10), eyem, Vector3(0.5 * sx, 2.15, 1.45), inner)
		e.scale = Vector3(1, 1.25, 1)
		var paw := _mesh(_sph(0.45, 12), _m(Color("f0c8d8")), Vector3(1.15 * sx, 0.6, 1.2), inner)
		paw.scale = Vector3(1.2, 0.5, 1)
		arms.append(paw)
	var crown := _mesh(_cyl(0.45, 0.6, 0.45, 5), _m(Color("bfe6ff"), Color("3a6a9a"), 0.2, 0.4), Vector3(0, 2.85, 0.1), inner)
	crown.name = "crown"
	dizzy = _dizzy_ring(inner, 3.4)
	mound = _mesh(_sph(1.0, 16), _m(Color("f4f8ff"), Color("303848"), 0.9))
	mound.visible = false
	add_child(mound)
	made.append(mound)


func _make_knight() -> void:
	pl.node.add_child(g)
	g.position = bp
	g.rotation.y = PI
	skin = _m(Color("2a2638"), Color("0a0814"), 0.35, 0.7)
	var dark := _m(Color("16141e"), Color.BLACK, 0.6, 0.4)
	torso = Node3D.new()
	torso.position = Vector3(0, 1.5, 0)
	inner.add_child(torso)
	var chest := _mesh(_box(1.3, 1.2, 0.8), skin, Vector3(0, 0.55, 0), torso)
	chest.rotation.y = 0.0
	_mesh(_sph(0.48, 16), skin, Vector3(0, 1.55, 0), torso)          # helm
	var crest := _mesh(_box(0.12, 0.5, 0.7), _m(Color("6a2a8a"), Color("2a0a3a")), Vector3(0, 2.05, 0), torso)
	crest.name = "crest"
	var eyem := _m(Color("e08aff"), Color("c45cff"))
	for sx in [-1, 1]:
		_mesh(_box(0.16, 0.06, 0.05), eyem, Vector3(0.16 * sx, 1.58, 0.44), torso)
		var arm := Node3D.new()
		arm.position = Vector3(0.82 * sx, 1.0, 0)
		torso.add_child(arm)
		_mesh(_box(0.32, 1.1, 0.32), skin, Vector3(0, -0.5, 0), arm)
		_mesh(_sph(0.3, 10), dark, Vector3.ZERO, arm)
		arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(0.32 * sx, 1.5, 0)
		inner.add_child(leg)
		_mesh(_box(0.38, 1.4, 0.42), dark, Vector3(0, -0.75, 0.04), leg)
		legs.append(leg)
	# the sword, held in the right hand, pointing forward
	var sword := Node3D.new()
	sword.position = Vector3(0, -1.05, 0.1)
	arms[1].add_child(sword)
	_mesh(_box(0.12, 0.12, 0.5), dark, Vector3(0, 0, 0), sword)
	_mesh(_box(0.12, 0.06, 2.0), _m(Color("c8cce0"), Color("201830"), 0.2, 0.9), Vector3(0, 0, 1.2), sword)
	dizzy = _dizzy_ring(inner, 4.0)
	# soft warning shapes: a wedge before a swing, a lane before a charge
	wedge_m = _m(Color("ff6a8a"), Color("80203a"), 1.0, 0.0, 0.0)
	var wedge := _mesh(_cyl(3.2, 3.2, 0.02, 24), wedge_m, Vector3(0, 0.07, 1.6), g)
	wedge.scale = Vector3(0.6, 1, 0.55)
	lane_m = _m(Color("ff6a8a"), Color("80203a"), 1.0, 0.0, 0.0)
	lane = _mesh(_box(1.4, 0.02, 1.0), lane_m)
	lane.visible = false
	pl.node.add_child(lane)
	made.append(lane)


# ------------------------------------------------------------------ living
func tick(dt: float, alba) -> void:
	if done or g == null:
		return
	t += dt
	sqv += (-sq * 120.0 - sqv * 10.0) * dt
	sq += sqv * dt
	hit_t = maxf(0.0, hit_t - dt)
	if dizzy:
		dizzy.rotation.y += dt * 3.0
	match kind:
		"slime":
			_slime(dt, alba)
		"mole":
			_mole(dt, alba)
		"knight":
			_knight(dt, alba)
	if alba.spin_t <= 0.0:
		spin_hit = false


func _ctl(alba) -> bool:
	return alba.controls and alba.flight == null and not alba.dead


func show_bar() -> bool:
	return not done and state != "wait" and state != "intro"


# ---------------------------------------------------------------- Grand Slime
func _slime(dt: float, alba) -> void:
	var here: bool = alba.planet == pi
	var ctl := _ctl(alba)
	var lp: Vector3 = pl.to_l(alba.pos)
	var dx := lp.x - bp.x
	var dz := lp.z - bp.z
	var dist := Vector2(dx, dz).length()
	var fast := 3 - hp
	var now := Time.get_ticks_msec() / 1000.0
	shell_m.albedo_color.a = 0.72 * (1.0 - soft)
	shell.visible = soft < 0.98
	dizzy.visible = state == "soft"
	skin.emission = Color("7a3a10") if hit_t > 0.0 else Color("1a5a10")
	if state != "hop" and state != "dying" and here and dist > 0.1:
		var d := wrapf(atan2(dx, dz) - g.rotation.y, -PI, PI)
		g.rotation.y += d * minf(1.0, dt * (0.5 if state == "soft" else 3.0))
	var breathe := 0.06 * sin(now * 5.0) if state == "soft" else 0.03 * sin(now * 3.0)
	inner.scale = Vector3(1.0 - sq * 0.5 + breathe, 1.0 + sq - breathe, 1.0 - sq * 0.5 + breathe)
	g.position = bp

	match state:
		"wait":
			if here and alba.grounded and ctl:
				_start_intro(alba, pl.to_w(Vector3(bp.x, 0, bp.z)))
				g.visible = true
				bp.y = 16.0
			return
		"intro":
			if t < 1.0:
				bp.y = 16.0 * (1.0 - t * t)
			elif bp.y != 0.0:
				bp.y = 0.0
				sq = -0.4
				sqv = 0.0
				wave = 0.0
			inner.scale *= 1.25 if (t > 1.5 and t < 2.6) else 1.0
			if t > 3.4:
				state = "idle"
				_end_intro(alba)
			g.position = bp
			return
		"idle":
			soft = maxf(0.0, soft - dt * 3.0)
			if t > 1.1 - fast * 0.2 and ctl and here:
				state = "hop"
				t = 0.0
				from = bp
				var step := Vector3(dx, 0, dz)
				if step.length() > 5.5:
					step = step.normalized() * 5.5
				to = from + step
				to.y = 0.0
				if Vector2(to.x, to.z).length() > 8.5:
					var v := Vector2(to.x, to.z).normalized() * 8.5
					to = Vector3(v.x, 0, v.y)
				hops += 1
				sq = 0.3
				sqv = 0.0
		"hop":
			var D := 0.9 - fast * 0.08
			var u := minf(1.0, t / D)
			bp = from.lerp(to, u)
			bp.y = sin(u * PI) * 3.2
			if u >= 1.0:
				bp.y = 0.0
				sq = -0.35
				sqv = 0.0
				wave = 0.0
				t = 0.0
				state = "tired" if hops >= 3 else "idle"
		"tired":
			inner.rotation.z = sin(now * 28.0) * 0.035 * minf(1.0, t / 0.3)
			if t > 1.3:
				inner.rotation.z = 0.0
				state = "soft"
				t = 0.0
				soft = 1.0
				sq = -0.25
				sqv = 0.0
		"soft":
			soft = 1.0
			if t > 3.6 - fast * 0.5:
				state = "harden"
				t = 0.0
		"harden":
			soft = maxf(0.0, 1.0 - t / 0.6)
			if t > 0.6:
				state = "idle"
				t = 0.0
				hops = 0
		"ouch":
			soft = maxf(0.0, soft - dt * 0.8)
			inner.rotation.z = sin(now * 30.0) * 0.06 * (1.0 - minf(1.0, t))
			if t > 1.1:
				inner.rotation.z = 0.0
				t = 0.0
				state = "dying" if hp <= 0 else "harden"
		"dying":
			var k := minf(1.0, t / 1.4)
			inner.scale *= 1.0 + k * 0.35 + 0.05 * sin(now * 18.0) * k
			inner.rotation.y += dt * k * 6.0
			if t > 1.4:
				ring.visible = false
				_release_star(pl.to_w(Vector3(bp.x, R * 0.8, bp.z)), pl.up)
				return
	g.position = bp

	# shockwave ring when it lands: jump over it
	if wave >= 0.0:
		wave += dt
		var ring_r := R + wave * 9.0
		var op := maxf(0.0, 1.0 - wave / 0.85)
		ring_m.albedo_color.a = op * 0.8
		ring.scale = Vector3(ring_r, 1.0 + op * 0.6, ring_r)
		ring.position = Vector3(bp.x, 0.12, bp.z)
		if here and ctl and op > 0.0 and lp.y < 0.6 and absf(dist - ring_r) < 0.55:
			alba.hit((pl.basis * Vector3(dx, 0, dz)).normalized())
		if op <= 0.0:
			wave = -1.0
			ring_m.albedo_color.a = 0.0
	if not here or not ctl or state == "dying":
		return
	var by := bp.y
	var top := by + R * 1.6
	var n := Vector3(dx, 0, dz)
	if n.length_squared() < 1e-6:
		n = Vector3(0, 0, -1)
	n = n.normalized()
	var nw: Vector3 = pl.basis * n
	# body contact
	if dist < R + 0.35 and lp.y < top and lp.y + 1.4 > by:
		if state != "idle" and state != "hop":
			lp.x = bp.x + n.x * (R + 0.35)
			lp.z = bp.z + n.z * (R + 0.35)
			alba.pos = pl.to_w(lp)
			var into: float = alba.vt.dot(nw)
			if into < 0.0:
				alba.vt -= nw * into
		elif alba.spin_t <= 0.0:
			alba.hit(nw)
	# spin attack
	if alba.spin_t > 0.0 and dist < R + 1.5 and lp.y < top + 0.5 and not spin_hit:
		spin_hit = true
		if state == "soft":
			hp -= 1
			_sfx(700, 180, 0.4, "triangle", 0.12)
			state = "ouch"
			t = 0.0
			hit_t = 0.5
			sq = 0.35
			sqv = 0.0
			_bounce(nw, 7.0, 7.0, alba)
		else:
			_bounce(nw, 8.0, 5.0, alba)   # hard skin: Alba bounces off
			_sfx(1500, 1100, 0.15, "square", 0.07)


# ---------------------------------------------------------------- Reine Taupe
func _mole_at(d: Vector3, h: float, fw: Vector3, pitch: float) -> void:
	var f := tangent(fw, d)
	var x := d.cross(f).normalized()
	g.basis = Basis(x, d, f)
	g.position = pl.c + d * (pl.r * 0.992 + h)
	inner.rotation.x = -pitch


func _mound(on: bool, d: Vector3) -> void:
	mound.visible = on
	if on:
		var now := Time.get_ticks_msec() / 1000.0
		mound.position = pl.c + d * pl.r * 0.95
		mound.basis = Basis(Quaternion(Vector3.UP, d))
		var s := 1.0 + 0.08 * sin(now * 16.0)
		mound.scale = Vector3(1.3 * s, 0.5 * s + 0.1 * absf(sin(now * 9.0)), 1.6 * s)


func _rot(v: Vector3, axis: Vector3, ang: float) -> Vector3:
	if axis.length_squared() < 1e-8:
		return v
	return v.rotated(axis.normalized(), ang).normalized()


func _mole(dt: float, alba) -> void:
	var here: bool = alba.planet == pi
	var ctl := _ctl(alba)
	var a_dir: Vector3 = (alba.pos - pl.c).normalized()
	var fast := 3 - hp
	var now := Time.get_ticks_msec() / 1000.0
	dizzy.visible = state == "dazed"
	skin.emission = Color("5a1030") if hit_t > 0.0 else Color("120a20")
	inner.scale = Vector3(1.0 - sq * 0.4, 1.0 + sq, 1.0 - sq * 0.4)
	for i in arms.size():
		arms[i].rotation.x = -0.9 if state == "leap" else (0.3 * sin(now * 4.0 + i) if state == "dazed" else sin(now * 3.0 + i * 2.0) * 0.15)
	var to_alba: Vector3 = alba.pos - g.position

	match state:
		"wait":
			if here and alba.grounded and ctl:
				var f := tangent(alba.facing, a_dir)
				var ax := a_dir.cross(f)
				a = _rot(a_dir, ax, 12.0 / pl.r)
				b = _rot(a_dir, ax, 6.8 / pl.r)
				_start_intro(alba, pl.c + b * pl.r)
			return
		"intro":
			if t < 1.4:
				_mound(true, a)
			elif t < 2.5:
				_mound(false, a)
				g.visible = true
				var u := (t - 1.4) / 1.1
				_mole_at(a.slerp(b, u), -2.5 + 5.5 * sin(u * PI) + (2.5 * (u - 0.5) * 2.0 if u > 0.5 else 0.0), b - a, -cos(u * PI) * 0.9)
			else:
				_mole_at(b, 0.0, alba.pos - (pl.c + b * pl.r), 0.0)
				if t < 2.6:
					sq = -0.35
					sqv = 0.0
			dir = b
			if t > 4.4:
				fwd = alba.pos - (pl.c + b * pl.r)
				state = "dive"
				_end_intro(alba)
			return
		"dive":
			var u := minf(1.0, t / 0.6)
			_mole_at(dir, -2.6 * u, fwd if t > 0.0 else to_alba, 0.6 * u)
			if u >= 1.0:
				g.visible = false
				state = "swim"
				t = 0.0
			return
		"swim":
			if not here or not ctl:
				_mound(false, dir)
				return
			var sp: float = (6.0 + fast * 1.4) / pl.r
			var ang := dir.angle_to(a_dir)
			_mound(true, dir)
			if ang > sp * dt:
				dir = _rot(dir, dir.cross(a_dir), sp * dt)
			if ang * pl.r < 5.2 or t > 2.6:
				_mound(false, dir)
				state = "leap"
				t = 0.0
				a = dir
				var ax := a.cross(a_dir)
				if ax.length_squared() < 1e-8:
					ax = tangent(Vector3(1, 0, 0), a).cross(a)
				var reach := maxf(ang * pl.r + 1.8, 4.5)
				b = _rot(a, ax, reach / pl.r)
				fwd = (pl.c + b * pl.r) - (pl.c + a * pl.r)
				g.visible = true
			return
		"leap":
			var D := 1.15 - fast * 0.08
			var u := minf(1.0, t / D)
			var d := a.slerp(b, u)
			var h := -2.6 + 7.4 * sin(u * PI)
			dir = d
			_mole_at(d, h, fwd, -cos(u * PI) * 1.05)
			inner.rotation.z = sin(u * PI) * 0.15
			if here and ctl and h > -1.2:
				var c := g.position + d * 1.2
				var dd := c.distance_to(alba.pos + alba.up * 0.8)
				if dd < 2.1:
					var away: Vector3 = alba.pos - c
					away -= alba.up * away.dot(alba.up)
					if away.length_squared() < 1e-6:
						away = -alba.facing
					away = away.normalized()
					if alba.spin_t > 0.0:
						_bounce(away, 8.0, 6.0, alba)   # spinning only pushes her away
					else:
						alba.hit(away)
			if u >= 1.0:
				leaps += 1
				inner.rotation.z = 0.0
				t = 0.0
				if leaps >= 3:
					state = "flop"
					sq = -0.4
					sqv = 0.0
				else:
					g.visible = false
					state = "swim"
			return
		"flop":
			var u := minf(1.0, t / 0.45)
			_mole_at(b, sin(u * PI) * 1.2, fwd, -0.9 * (1.0 - u) + 0.25 * u)
			if u >= 1.0:
				state = "dazed"
				t = 0.0
				sq = -0.3
				sqv = 0.0
			return
		"dazed":
			_mole_at(b, 0.0, fwd, 0.25 + 0.05 * sin(now * 3.0))
			inner.rotation.z = sin(now * 2.4) * 0.12
			if here and ctl:
				var c := g.position + b * 1.2
				var dd := c.distance_to(alba.pos)
				var n: Vector3 = alba.pos - c
				n -= alba.up * n.dot(alba.up)
				if n.length_squared() < 1e-6:
					n = -alba.facing
				n = n.normalized()
				if dd < 2.4 and alba.spin_t > 0.0 and not spin_hit:
					spin_hit = true
					hp -= 1
					_sfx(700, 180, 0.4, "triangle", 0.12)
			_sfx(700, 180, 0.4, "triangle", 0.12)
					state = "ouch"
					t = 0.0
					hit_t = 0.5
					sq = 0.35
					sqv = 0.0
					inner.rotation.z = 0.0
					_bounce(n, 7.0, 7.0, alba)
					return
				elif dd < 2.1:
					var into: float = alba.vt.dot(n)
					if into < 0.0:
						alba.vt -= n * into
					alba.pos += n * (2.1 - dd) * 0.5
			if t > 4.2 - fast * 0.4:
				inner.rotation.z = 0.0
				leaps = 0
				state = "dive"
				t = 0.0
			return
		"ouch":
			_mole_at(b, sin(minf(1.0, t / 0.5) * PI) * 0.8, fwd, 0.0)
			inner.rotation.z = sin(now * 30.0) * 0.08 * (1.0 - minf(1.0, t))
			if t > 1.1:
				inner.rotation.z = 0.0
				t = 0.0
				leaps = 0
				state = "dying" if hp <= 0 else "dive"
			return
		"dying":
			var k := minf(1.0, t / 1.4)
			_mole_at(b, k * 0.8, fwd, 0.0)
			inner.scale *= 1.0 + k * 0.35 + 0.05 * sin(now * 18.0) * k
			inner.rotation.y += dt * k * 6.0
			if t > 1.4:
				_release_star(pl.c + b * (pl.r + 1.6), b)
			return


# ---------------------------------------------------------------- Chevalier d'Ombre
func _face(dx: float, dz: float, k: float, dt: float) -> void:
	var d := wrapf(atan2(dx, dz) - g.rotation.y, -PI, PI)
	g.rotation.y += d * minf(1.0, dt * k)


func _walk_anim(sp: float, dt: float) -> void:
	walk += dt * sp
	legs[0].rotation.x = sin(walk) * 0.6
	legs[1].rotation.x = -sin(walk) * 0.6
	inner.position.y = absf(sin(walk)) * 0.06


func _stand() -> void:
	for l in legs:
		l.rotation.x *= 0.85
	inner.position.y *= 0.85


func _knight(dt: float, alba) -> void:
	var here: bool = alba.planet == pi
	var ctl := _ctl(alba)
	var lp: Vector3 = pl.to_l(alba.pos)
	var dx := lp.x - bp.x
	var dz := lp.z - bp.z
	var dist := Vector2(dx, dz).length()
	var fast := 3 - hp
	var now := Time.get_ticks_msec() / 1000.0
	var r_arm: Node3D = arms[1]
	dizzy.visible = state == "stun"
	skin.emission = Color("4a1030") if hit_t > 0.0 else Color("0a0814")
	inner.scale = Vector3(1.0 - sq * 0.3, 1.0 + sq, 1.0 - sq * 0.3)
	var fw := Vector3(sin(g.rotation.y), 0, cos(g.rotation.y))

	match state:
		"wait":
			if here and alba.grounded and ctl:
				_start_intro(alba, pl.to_w(bp))
				g.rotation.y = PI
			return
		"intro":
			if t < 1.2:
				g.rotation.y += (0.0 - g.rotation.y) * minf(1.0, dt * 3.0)
			elif t < 2.2:
				r_arm.rotation.x = -2.9 * sin((t - 1.2) * PI / 2.0)
			else:
				if not struck:
					struck = true
					sq = -0.3
					sqv = 0.0
				r_arm.rotation.x += (-0.5 - r_arm.rotation.x) * minf(1.0, dt * 10.0)
			if t > 3.6:
				struck = false
				state = "idle"
				_end_intro(alba)
			return
		"idle":
			_stand()
			r_arm.rotation.x += (-0.5 - r_arm.rotation.x) * minf(1.0, dt * 6.0)
			if here:
				_face(dx, dz, 4.0, dt)
			if t > 1.0 - fast * 0.2 and ctl and here:
				state = "approach"
				t = 0.0
				swings = 0
		"approach":
			if here:
				_face(dx, dz, 5.0, dt)
			var sp := 3.4 + fast * 0.6
			if dist > 2.3:
				_walk_anim(9.0, dt)
				var k := minf(sp * dt, dist - 2.3)
				bp.x += dx / dist * k
				bp.z += dz / dist * k
			else:
				_stand()
			if dist <= 2.4 or t > 2.2:
				state = "wind"
				t = 0.0
		"wind":
			_stand()
			if here:
				_face(dx, dz, 2.5, dt)
			var W := 0.55 - fast * 0.06
			var u := minf(1.0, t / W)
			r_arm.rotation.x = -0.5 - 2.4 * u
			r_arm.rotation.z = 0.4 * u
			wedge_m.albedo_color.a = 0.28 * u
			if u >= 1.0:
				state = "swing"
				t = 0.0
		"swing":
			var u := minf(1.0, t / 0.18)
			r_arm.rotation.x = -2.9 + 2.2 * u
			r_arm.rotation.z = 0.4 - 0.8 * u
			wedge_m.albedo_color.a = 0.28 * (1.0 - u)
			if u >= 1.0 and not struck:
				struck = true
				var ahead := dx * fw.x + dz * fw.z
				if here and ctl and dist < 3.2 and ahead > dist * 0.25 and lp.y < 1.3:
					alba.hit((pl.basis * Vector3(dx, 0, dz)).normalized())
			if t > 0.5:
				struck = false
				swings += 1
				r_arm.rotation.z = 0.0
				state = "prep" if swings >= 3 else "approach"
				t = 0.0
		"prep":
			_stand()
			r_arm.rotation.x += (-1.3 - r_arm.rotation.x) * minf(1.0, dt * 6.0)
			torso.rotation.x = 0.35 * minf(1.0, t / 0.4)
			var P := 1.15 - fast * 0.15
			if t < P * 0.7 and here and dist > 0.01:
				_face(dx, dz, 6.0, dt)
				kdir = Vector3(dx, 0, dz).normalized()
			var L := 20.0
			lane.visible = true
			lane.scale = Vector3(1, 1, L)
			lane.position = Vector3(bp.x + kdir.x * L / 2.0, 0.06, bp.z + kdir.z * L / 2.0)
			lane.rotation.y = atan2(kdir.x, kdir.z)
			lane_m.albedo_color.a = 0.22 * minf(1.0, t / 0.5)
			if t > P:
				state = "charge"
				t = 0.0
				lane_m.albedo_color.a = 0.0
		"charge":
			_walk_anim(18.0, dt)
			var sp := 13.0 + fast * 2.0
			bp.x += kdir.x * sp * dt
			bp.z += kdir.z * sp * dt
			if here and ctl and dist < 1.5 and lp.y < 2.4:
				alba.hit((pl.basis * Vector3(dx, 0, dz)).normalized())
			if absf(bp.x) > LIM or absf(bp.z) > LIM:   # slams into the wall: stunned
				bp.x = clampf(bp.x, -LIM, LIM)
				bp.z = clampf(bp.z, -LIM, LIM)
				state = "stun"
				t = 0.0
				sq = -0.35
				sqv = 0.0
				bp.x -= kdir.x * 0.6
				bp.z -= kdir.z * 0.6
		"stun":
			torso.rotation.x = 0.25 + 0.08 * sin(now * 3.0)
			inner.rotation.z = sin(now * 2.6) * 0.08
			r_arm.rotation.x += (-0.3 - r_arm.rotation.x) * minf(1.0, dt * 4.0)
			for l in legs:
				l.rotation.x *= 0.9
			if t > 3.8 - fast * 0.4:
				state = "recover"
				t = 0.0
				inner.rotation.z = 0.0
		"ouch":
			torso.rotation.x = -0.3 * sin(minf(1.0, t / 0.6) * PI)
			inner.rotation.z = sin(now * 30.0) * 0.06 * (1.0 - minf(1.0, t))
			if t > 1.1:
				inner.rotation.z = 0.0
				t = 0.0
				state = "dying" if hp <= 0 else "recover"
		"recover":
			torso.rotation.x *= 0.9
			_stand()
			if t > 0.7:
				torso.rotation.x = 0.0
				state = "idle"
				t = 0.0
		"dying":
			var k := minf(1.0, t / 1.6)
			inner.rotation.z = sin(now * 24.0) * 0.08 * k
			torso.rotation.x = -0.4 * k
			if t > 1.6:
				lane.visible = false
				_release_star(pl.to_w(Vector3(0, 1.6, 0)), pl.up)
			g.position = bp
			return
	g.position = bp
	if state != "prep":
		lane_m.albedo_color.a = maxf(0.0, lane_m.albedo_color.a - dt * 2.0)
	if state != "wind" and state != "swing":
		wedge_m.albedo_color.a = maxf(0.0, wedge_m.albedo_color.a - dt * 2.0)
	if state != "prep" and state != "stun" and state != "ouch" and state != "recover":
		torso.rotation.x *= 0.8
	if not here or not ctl:
		return
	var n := Vector3(dx, 0, dz)
	if n.length_squared() < 1e-6:
		n = Vector3(0, 0, -1)
	n = n.normalized()
	var nw: Vector3 = pl.basis * n
	# body: solid; spinning into him only hurts him when he is stunned
	if dist < 1.25 and lp.y < 2.8:
		lp.x = bp.x + n.x * 1.25
		lp.z = bp.z + n.z * 1.25
		alba.pos = pl.to_w(lp)
		var into: float = alba.vt.dot(nw)
		if into < 0.0:
			alba.vt -= nw * into
	if alba.spin_t > 0.0 and dist < 2.5 and lp.y < 3.0 and not spin_hit:
		spin_hit = true
		if state == "stun":
			hp -= 1
			_sfx(700, 180, 0.4, "triangle", 0.12)
			state = "ouch"
			t = 0.0
			hit_t = 0.5
			sq = 0.3
			sqv = 0.0
			_bounce(nw, 7.0, 7.0, alba)
		else:
			_bounce(nw, 8.0, 6.0, alba)
			_sfx(1500, 1100, 0.15, "square", 0.07)
