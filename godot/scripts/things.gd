extends Node3D
## Ce qui peuple un niveau : décors (avec obstacles), pièges à pics, étoiles propulseurs bleues,
## l'étoile du niveau, l'étoile verte cachée, et les slimes (sur les planètes et sur les plateaux).

signal star_taken(kind: String)

const DECO := {   # kind: [collision radius, height]
	"tree": [0.45, 3.0], "cactus": [0.45, 1.6], "fleur": [0.45, 0.5], "gravel": [0.45, 0.1], "halo": [0.0, 0.1],
	"orb": [0.4, 1.8], "crystal": [0.55, 1.6], "torch": [0.3, 1.8], "banner": [0.25, 2.9], "tower": [0.75, 3.4],
	"rock": [0.6, 0.5], "ship": [0.3, 1.9],
}

var level            # level.gd node
var bodies: Array = []
var rng := RandomNumberGenerator.new()
var spikes: Array = []
var pads: Array = []
var stars: Array = []
var enemies: Array = []
var _mats := {}
var had_star := false     # the level star (or the boss star) was already collected
var had_green := false
var audio = null          # audio.gd
var chime_t := 0.0


func _m(key: String, col: Color, emi := Color.BLACK, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emi != Color.BLACK:
		m.emission_enabled = true
		m.emission = emi
	_mats[key] = m
	return m


func _mesh(mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	return mi


func _cyl(rt: float, rb: float, h: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	return c


func _sph(r: float, seg := 16) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = seg / 2
	return s


static func tangent(v: Vector3, u: Vector3) -> Vector3:
	v -= u * v.dot(u)
	if v.length_squared() < 1e-6:
		v = Vector3(1, 0, 0) - u * u.x
	return v.normalized()


func _rnd_dir() -> Vector3:
	var z := rng.randf() * 2.0 - 1.0
	var t := rng.randf() * TAU
	var s := sqrt(1.0 - z * z)
	return Vector3(s * cos(t), z, s * sin(t))


func _free_dir(pl, min_a: float) -> Vector3:
	for k in 200:
		var d := _rnd_dir()
		var ok := true
		for t in pl.taken:
			if t.angle_to(d) <= min_a:
				ok = false
				break
		if ok:
			pl.taken.append(d)
			return d
	return _rnd_dir()


## Puts a node on a sphere planet, standing along `dir`.
func _place_on(n: Node3D, pl, dir: Vector3, h: float) -> void:
	n.position = pl.c + dir * (pl.r * 0.992 + h)
	n.basis = Basis(Quaternion(Vector3.UP, dir))


func build(lv, data: Dictionary, green: Dictionary, show_green: bool, had := false, had_g := false) -> void:
	level = lv
	had_star = had
	had_green = had_g
	bodies = lv.bodies
	rng.seed = int(data.get("seed", 11)) if data.get("seed") != null else 11
	# links between worlds use blue launch stars: keep their spots free first
	for ln in data.get("links", []):
		var a: int = int(ln[0])
		var b: int = int(ln[1])
		var A = bodies[a]
		var B = bodies[b]
		var pos: Vector3
		var dir: Vector3
		if A.flat:
			var at: Array = ln[2]
			pos = A.to_w(Vector3(at[0], at[1], at[2]))
			dir = A.up
		else:
			dir = (B.c - A.c).normalized()
			pos = A.c + dir * A.r * 0.992
			A.taken.append(dir)
		if not B.flat:
			B.taken.append((A.c - B.c).normalized())
		_add_pad(a, b, pos, dir)
	for i in bodies.size():
		var pl = bodies[i]
		if pl.flat:
			_flat_extras(i, pl)
		else:
			_sphere_extras(i, pl)
	_add_level_star(data)
	var lid := String(data.get("id", ""))
	if show_green and green.has(lid):
		var g: Dictionary = green[lid]
		var at: Array = g.at
		var pl = bodies[int(g.on)]
		_add_star(pl.to_w(Vector3(at[0], at[1], at[2])), pl.up if pl.flat else Vector3.UP, int(g.on), "green", null)


# ------------------------------------------------------------------ building
func _deco_node(kind: String) -> Node3D:
	var g := Node3D.new()
	match kind:
		"tree":
			g.add_child(_mesh(_cyl(0.18, 0.26, 1.4, 8), _m("trunk", Color("8a5a35")), Vector3(0, 0.7, 0)))
			g.add_child(_mesh(_cyl(0.0, 1.1, 1.8, 8), _m("leaf", Color("4fae5a")), Vector3(0, 2.0, 0)))
		"rock":
			var r := _mesh(_sph(0.55, 8), _m("rock", Color("9a92b0")), Vector3(0, 0.25, 0))
			r.scale = Vector3(1, 0.6, 1)
			g.add_child(r)
		"crystal", "orb":
			g.add_child(_mesh(_cyl(0.0, 0.35, 1.6, 6), _m("crystal", Color("bfe6ff"), Color("3a6a9a")), Vector3(0, 0.8, 0)))
		"cactus":
			g.add_child(_mesh(_cyl(0.3, 0.32, 1.5, 8), _m("cactus", Color("5aa860")), Vector3(0, 0.75, 0)))
		"tower":
			g.add_child(_mesh(_cyl(0.6, 0.75, 3.0, 8), _m("tower", Color("7d7590")), Vector3(0, 1.5, 0)))
			g.add_child(_mesh(_cyl(0.0, 0.85, 1.0, 8), _m("roof", Color("6a4aa0")), Vector3(0, 3.4, 0)))
		"torch":
			g.add_child(_mesh(_cyl(0.07, 0.09, 1.6, 6), _m("trunk", Color("8a5a35")), Vector3(0, 0.8, 0)))
			g.add_child(_mesh(_sph(0.18, 8), _m("flame", Color("ffb04a"), Color("ff7a1a")), Vector3(0, 1.7, 0)))
		"banner":
			g.add_child(_mesh(_cyl(0.05, 0.05, 2.9, 6), _m("pole", Color("5a5470")), Vector3(0, 1.45, 0)))
			var bx := BoxMesh.new()
			bx.size = Vector3(0.7, 1.0, 0.04)
			g.add_child(_mesh(bx, _m("flag", Color("8a2a4a")), Vector3(0.38, 2.3, 0)))
		"fleur":
			g.add_child(_mesh(_sph(0.15, 8), _m("petal", Color("ffd0e8"), Color("402030")), Vector3(0, 0.35, 0)))
		_:
			g.add_child(_mesh(_sph(0.2, 8), _m("misc", Color("d8d0f0")), Vector3(0, 0.2, 0)))
	return g


func _flat_extras(i: int, pl) -> void:
	var d: Dictionary = pl.data
	for dc in d.get("deco", []):
		var kind := String(dc[0])
		if kind == "mark":
			continue
		var p := Vector3(dc[1], dc[3], dc[2])
		var n := _deco_node(kind)
		n.position = p
		n.rotation.y = rng.randf() * TAU
		pl.node.add_child(n)
		var rh: Array = DECO.get(kind, [0.4, 1.0])
		if rh[0] > 0.0:
			pl.obs.append({"p": pl.to_w(p), "l": p, "r": rh[0], "h": rh[1]})
	# timed spikes: [x, z, w, d, period, phase]
	for sp in d.get("spikes", []):
		var x: float = sp[0]
		var z: float = sp[1]
		var top: float = pl.ground_under(Vector3(x, 1e4, z))
		var grp := Node3D.new()
		var nx := maxi(1, int(round(float(sp[2]) / 0.55)))
		var nz := maxi(1, int(round(float(sp[3]) / 0.55)))
		var steel := _m("steel", Color("c8cce0"), Color.BLACK, 0.25, 0.8)
		for a in nx:
			for b in nz:
				grp.add_child(_mesh(_cyl(0.0, 0.12, 0.55, 6), steel, Vector3(-sp[2] / 2.0 + (a + 0.5) * sp[2] / nx, 0.27, -sp[3] / 2.0 + (b + 0.5) * sp[3] / nz)))
		var plate := BoxMesh.new()
		plate.size = Vector3(sp[2], 0.06, sp[3])
		pl.node.add_child(_mesh(plate, _m("plate", Color("2e2838")), Vector3(x, top + 0.03, z)))
		grp.position = Vector3(x, top - 0.6, z)
		pl.node.add_child(grp)
		spikes.append({"pi": i, "x": x, "z": z, "w": sp[2], "d": sp[3], "top": top, "per": sp[4], "ph": sp[5], "node": grp, "lv": -0.6})
	# slimes walking back and forth on a platform: {s, a:[x,z], b:[x,z], sp}
	for w in d.get("walk", []):
		var sh = pl.shapes[int(w.s)]
		var n := _slime()
		pl.node.add_child(n)
		enemies.append({"walk": true, "pi": i, "s": sh, "a": w.a, "b": w.b, "sp": float(w.get("sp", 1.3)), "u": rng.randf() * 4.0, "node": n, "state": 0, "t": 0.0, "vel": Vector3.ZERO, "ph": rng.randf() * 6.0})


func _sphere_extras(i: int, pl) -> void:
	var dk := String(pl.data.get("deco", "rock")) if pl.data.get("deco") != null else "rock"
	for k in int(pl.data.get("n", 0)):
		var dir := _free_dir(pl, 0.42 * 7.0 / pl.r)
		var n := _deco_node(dk)
		_place_on(n, pl, dir, 0.0)
		n.rotate_object_local(Vector3.UP, rng.randf() * TAU)
		add_child(n)
		var rh: Array = DECO.get(dk, [0.4, 1.0])
		pl.obs.append({"p": n.position, "r": rh[0], "h": rh[1]})
	for k in pl.en:
		var dir := _free_dir(pl, 0.35 * 7.0 / pl.r)
		var n := _slime()
		add_child(n)
		var head := tangent(_rnd_dir(), dir)
		enemies.append({"walk": false, "pi": i, "dir": dir, "head": head, "node": n, "state": 0, "t": 0.0, "vel": Vector3.ZERO, "ph": k * 1.7})


func _slime() -> Node3D:
	var g := Node3D.new()
	var inner := Node3D.new()
	inner.name = "inner"
	inner.position = Vector3(0, 0.42, 0)
	g.add_child(inner)
	var b := _mesh(_sph(0.45, 16), _m("slime", Color(0.55, 0.85, 0.6, 1.0), Color(0.05, 0.15, 0.08), 0.3))
	b.scale = Vector3(1, 0.85, 1)
	inner.add_child(b)
	for sx in [-1, 1]:
		inner.add_child(_mesh(_sph(0.07, 8), _m("eye", Color("1e2238")), Vector3(0.14 * sx, 0.08, -0.38)))
	return g


func _add_pad(a: int, b: int, pos: Vector3, dir: Vector3) -> void:
	var g := Node3D.new()
	g.position = pos
	g.basis = Basis(Quaternion(Vector3.UP, dir))
	var ring := Node3D.new()
	ring.position = Vector3(0, 1.05, 0)
	g.add_child(ring)
	var mat := _m("pad", Color("5ff0ff"), Color("1890b0"), 0.35, 0.3)
	for k in 5:  # a five-branch star outline lying flat
		var arm := BoxMesh.new()
		arm.size = Vector3(0.18, 0.1, 1.2)
		var mi := _mesh(arm, mat)
		mi.rotation.y = k * TAU / 5.0
		mi.position = Vector3(sin(k * TAU / 5.0), 0, cos(k * TAU / 5.0)) * 0.55
		ring.add_child(mi)
	add_child(g)
	pads.append({"pi": a, "to": b, "pos": pos, "up": dir, "node": g, "ring": ring})


func _star_node(kind: String) -> Node3D:
	var holder := Node3D.new()
	var col := Color("5dff7a")
	var emi := Color("14803a")
	if kind == "star":
		col = Color("ffd84a")
		emi = Color("b08010")
	elif kind == "purple":
		col = Color("c45cff")
		emi = Color("6a1a9a")
	var mat := _m("star_" + kind, col, emi, 0.35, 0.2)
	if (kind == "green" and had_green) or (kind != "green" and had_star):
		mat = _m("ghost", Color(0.7, 0.8, 1.0, 0.45), Color(0.15, 0.2, 0.4), 0.3, 0.1)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pm := PrismMesh.new()
	pm.size = Vector3(1.0, 1.0, 0.35)
	var m1 := _mesh(pm, mat)
	var pm2 := PrismMesh.new()
	pm2.size = Vector3(1.0, 1.0, 0.35)
	var m2 := _mesh(pm2, mat)
	m2.rotation.z = PI
	m2.position = Vector3(0, -0.22, 0)
	var spin := Node3D.new()
	spin.name = "spin"
	spin.add_child(m1)
	spin.add_child(m2)
	spin.scale = Vector3.ONE * (0.6 if kind == "green" else 1.5)
	holder.add_child(spin)
	return holder


func _add_star(pos: Vector3, up: Vector3, pi: int, kind: String, lock) -> void:
	var n := _star_node(kind)
	n.position = pos
	n.basis = Basis(Quaternion(Vector3.UP, up))
	add_child(n)
	if lock != null:
		n.visible = false
	stars.append({"node": n, "pi": pi, "kind": kind, "lock": lock, "got": false})


func _add_level_star(data: Dictionary) -> void:
	var S = data.get("star", null)
	if not (S is Dictionary):
		return
	var on := int(S.get("on", 0))
	var pl = bodies[on]
	var lock = on if S.get("clear", false) else null
	if pl.flat:
		var at: Array = S.get("at", [0, 0, 0])
		_add_star(pl.to_w(Vector3(at[0], at[1], at[2])), pl.up, on, "star", lock)
	else:
		var dir := _free_dir(pl, 0.5 * 7.0 / pl.r)
		var h := float(S.get("h", 1.5)) if S.get("h") != null else 1.5
		_add_star(pl.c + dir * (pl.r * 0.992 + h), dir, on, "star", lock)


# ------------------------------------------------------------------ living
func tick(dt: float, alba) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var ctl: bool = alba.controls and alba.flight == null
	var center: Vector3 = alba.pos + alba.up * 0.8
	var attacking: bool = alba.spin_t > 0.0 or alba.pound != null or alba.pound_hit > 0.0
	var flat_t: float = level.flat_t

	# spikes: rest, tremble, shoot up, stay, go down
	for sp in spikes:
		var pl = bodies[sp.pi]
		var u := fmod(flat_t / float(sp.per) + float(sp.ph), 1.0)
		var lv := -0.6
		if u < 0.55:
			lv = -0.6
		elif u < 0.7:
			lv = -0.44 + sin(flat_t * 40.0) * 0.015
		elif u < 0.73:
			lv = -0.44 + 0.44 * (u - 0.7) / 0.03
		elif u < 0.9:
			lv = 0.0
		else:
			lv = -0.6 * (u - 0.9) / 0.1
		if audio and alba.planet == sp.pi and pl.to_w(Vector3(sp.x, sp.top, sp.z)).distance_to(alba.pos) < 14.0:
			if lv > -0.5 and sp.lv <= -0.5 and u < 0.7:
				audio.fx("grind")
			elif lv >= 0.0 and sp.lv < 0.0:
				audio.fx("clang")
		sp.lv = lv
		sp.node.position.y = sp.top + lv
		if lv > -0.15 and alba.planet == sp.pi and ctl:
			var lp: Vector3 = pl.to_l(alba.pos)
			if absf(lp.x - sp.x) < sp.w / 2.0 + 0.15 and absf(lp.z - sp.z) < sp.d / 2.0 + 0.15 and lp.y < sp.top + 0.75 and lp.y > sp.top - 0.4:
				alba.hit(-alba.facing)

	# launch stars: spin inside one to fly to the linked world
	for pd in pads:
		pd.ring.rotation.y += dt * 1.5
		if ctl and alba.spin_t > 0.0 and alba.cool <= 0.0 and alba.planet == pd.pi:
			var dv: Vector3 = alba.pos - pd.pos
			var hh := dv.dot(alba.up)
			dv -= alba.up * hh
			if dv.length() < 1.5 and hh > -0.6 and hh < 3.0:
				alba.launch(bodies, pd.to)
				if audio:
					audio.beep(300, 1200, 0.6, "sine", 0.12)
				break

	# stars
	for s in stars:
		if s.got:
			continue
		var n: Node3D = s.node
		n.get_node("spin").rotation.y += dt * 2.0
		if s.lock != null:
			var left := false
			for e in enemies:
				if e.pi == s.lock and not e.walk and e.state == 0:
					left = true
			if left:
				continue
			s.lock = null
			n.visible = true
		if ctl and n.global_position.distance_to(center) < (1.9 if alba.spin_t > 0.0 else 1.35):
			s.got = true
			n.visible = false
			star_taken.emit(s.kind)
			continue
		# fairy chimes near the green star
		if s.kind == "green" and audio:
			chime_t -= dt
			var gd := n.global_position.distance_to(center)
			if gd < 16.0 and chime_t <= 0.0:
				chime_t = 0.6 + randf() * 0.6
				audio.fairy(1.0 - gd / 16.0)

	# slimes
	for e in enemies:
		var n: Node3D = e.node
		var pl = bodies[e.pi]
		if e.state == 1:   # knocked away, shrinking
			e.t += dt
			n.position += e.vel * dt
			n.get_node("inner").rotation.x += dt * 14.0
			n.scale = Vector3.ONE * maxf(0.01, 1.0 - e.t / 1.3)
			if e.t > 1.3:
				e.state = 2
				n.visible = false
			continue
		if e.state == 2:
			continue
		var wp: Vector3
		var eup: Vector3
		if e.walk:
			e.u += dt
			var a: Array = e.a
			var b: Array = e.b
			var L := maxf(0.001, Vector2(b[0] - a[0], b[1] - a[1]).length())
			var w: float = e.sp * PI / L
			var k: float = (1.0 - cos(e.u * w)) / 2.0
			var sg := 1.0 if sin(e.u * w) >= 0.0 else -1.0
			var sh = e.s
			n.position = Vector3(a[0] + (b[0] - a[0]) * k + sh.off.x, sh.s_top(), a[1] + (b[1] - a[1]) * k + sh.off.z)
			n.rotation.y = atan2(-(b[0] - a[0]) * sg, -(b[1] - a[1]) * sg)
			eup = pl.up
			wp = n.global_position + eup * 0.42
		else:
			var head: Vector3 = e.head.rotated(e.dir, (randf() - 0.5) * dt * 3.0)
			head = tangent(head, e.dir)
			var nd: Vector3 = (e.dir + head * (1.5 * dt / pl.r)).normalized()
			var np: Vector3 = pl.c + nd * pl.r * 0.992
			var blocked := false
			for o in pl.obs:
				if o.p.distance_to(np) < o.r + 0.45:
					blocked = true
			for pd in pads:
				if pd.pi == e.pi and pd.pos.distance_to(np) < 1.6:
					blocked = true
			if blocked:
				head = -head
			else:
				head = Quaternion(e.dir, nd) * head
				e.dir = nd
			e.head = head
			n.position = pl.c + e.dir * pl.r * 0.992
			n.basis = Basis.looking_at(e.head, e.dir)
			eup = e.dir
			wp = n.position + eup * 0.42
		n.get_node("inner").position.y = 0.42 + absf(sin(now * 7.0 + e.ph)) * 0.12
		if e.pi != alba.planet or not ctl:
			continue
		var dd := wp.distance_to(center)
		if attacking and dd < 2.1:
			e.state = 1
			if audio:
				audio.beep(200, 900, 0.25, "square", 0.08)
			e.t = 0.0
			var away: Vector3 = wp - alba.pos
			away -= eup * away.dot(eup)
			if away.length_squared() < 1e-6:
				away = alba.facing
			if e.walk:
				var gp := n.global_position
				n.get_parent().remove_child(n)
				add_child(n)
				n.global_position = gp
			e.vel = away.normalized() * 10.0 + eup * 9.0
		elif dd < 1.0 and alba.hurt <= 0.0:
			var aw: Vector3 = alba.pos - wp
			aw -= alba.up * aw.dot(alba.up)
			if aw.length_squared() < 1e-6:
				aw = -alba.facing
			alba.hit(aw.normalized())
