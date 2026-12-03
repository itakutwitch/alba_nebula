extends Node3D
## Le Comet, le vaisseau de Lyra qui sert de hub : coque, mât, cabine, télescope, fontaine,
## fleur rebondissante, jardin flottant, coin lecture, lampes, et les trois dômes des galaxies.
## Devant un dôme ouvert, le bouton de saut ouvre le choix des 3 étoiles.

const DOME_R := 3.3
const GAL := {
	"jardin": {"c": Vector3(-28.5, 0, 6), "col": Color("7dff9a"), "emi": Color("1d8a40")},
	"givre": {"c": Vector3(28.5, 0, 6), "col": Color("9fd8ff"), "emi": Color("2a70a8")},
	"fort": {"c": Vector3(0, 3.6, -38), "col": Color("d06aff"), "emi": Color("4a1060")},
}

var pl              # the deck (flat body 0 of the hub)
var save            # save.gd
var domes: Array = []
var spinners: Array = []     # [node, speed]
var lyra                     # npc.gd
var feather: Node3D = null
const NpcScript := preload("res://scripts/npc.gd")
var _mats := {}


func _m(key: String, col: Color, emi := Color.BLACK, rough := 0.8, metal := 0.12, alpha := 1.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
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
	_mats[key] = m
	return m


func _add(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _cyl(rt: float, rb: float, h: float, seg := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	return c


func _sph(r: float, seg := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = maxi(4, seg / 2)
	return s


func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _torus(r: float, w: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = r - w
	t.outer_radius = r + w
	t.rings = 64
	t.ring_segments = 6
	return t


func _obs(x: float, z: float, r: float, h: float, y := 0.0) -> void:
	pl.obs.append({"p": pl.to_w(Vector3(x, y, z)), "l": Vector3(x, y, z), "r": r, "h": h})


func _star_mesh(col: Color, emi: Color, s: float) -> Node3D:
	var n := Node3D.new()
	for k in 2:
		var pm := PrismMesh.new()
		pm.size = Vector3(1.0, 1.0, 0.35)
		var mi := _add(pm, _m("st" + col.to_html(), col, emi, 0.35, 0.2), Vector3(0, -0.22 * k, 0), n)
		mi.rotation.z = PI * k
	n.scale = Vector3.ONE * s
	return n


func is_locked(g: String) -> bool:
	return (g == "givre" and not save.has("jardin", 2)) or (g == "fort" and not save.has("givre", 2))


func build(body, sv) -> void:
	pl = body
	save = sv
	pl.node.add_child(self)
	var metal := _m("metal", Color("a4adc3"))
	var metal2 := _m("metal2", Color("9aa6c4"))
	var dark := _m("dark", Color("5a6480"))
	var glow := _m("glow", Color("3fe0ff"), Color("1aa8c8"), 0.4, 0.0)
	var lamp := _m("lamp", Color("fff2b0"), Color("ffc040"), 0.5, 0.0)
	# hull under the deck and the trim around it
	var hull := _add(_sph(16.0, 32), metal2, Vector3(0, -1.15, 0))
	hull.scale = Vector3(1, 0.45, 1)
	_add(_cyl(2.0, 0.0, 4.5, 10), _m("keel", Color("7c86a6")), Vector3(0, -9.5, 0))
	_add(_torus(16.0, 0.18), glow, Vector3(0, 0.02, 0))
	for rr in [12.55, 9.35]:
		_add(_torus(rr, 0.15), _m("inlay" + str(rr), Color("7fd8ff") if rr > 10.0 else Color("c6a8ff"), Color.BLACK, 1.0, 0.0, 0.5), Vector3(0, 0.02, 0))
	# lookout with the telescope at the bow
	_add(_cyl(5.0, 0.0, 4.0, 36), metal2, Vector3(0, -3.0, 28.5))
	_add(_torus(5.0, 0.14), glow, Vector3(0, 0.02, 28.5))
	var scope := Node3D.new()
	scope.position = Vector3(0, 0, 30)
	add_child(scope)
	_add(_cyl(0.12, 0.25, 1.3, 8), dark, Vector3(0, 0.65, 0), scope)
	var tube := _add(_cyl(0.22, 0.32, 2.2, 12), _m("tube", Color("c9a6ff")), Vector3(0, 1.55, 0.3), scope)
	tube.rotation.x = 0.9
	_obs(0, 30, 0.55, 2.4)
	# mast with a glowing star on top
	_add(_cyl(0.28, 0.42, 9.0, 8), _m("mast", Color("8a94b0")), Vector3(6, 4.5, -11.5))
	var top := _star_mesh(Color("ffe27a"), Color("ffb000"), 1.1)
	top.position = Vector3(6, 9.5, -11.5)
	add_child(top)
	spinners.append([top, 1.2])
	_add(_box(5.5, 0.16, 0.16), _m("mast", Color("8a94b0")), Vector3(6, 8.7, -11.5))
	for x in [-2.6, 2.6]:
		_add(_sph(0.24, 8), lamp, Vector3(6 + x, 8.4, -11.5))
	_obs(6, -11.5, 0.5, 9.0)
	_add(_torus(1.6, 0.07), _m("gold", Color("ffd23f"), Color("b08000")), Vector3(6, 7.72, -11.5))
	# pilot cabin
	var cab := _add(_sph(2.2, 18), _m("cabin", Color("9fe8ff"), Color("0a3040"), 0.1, 0.2, 0.35), Vector3(-8, 0, -10.5))
	(cab.mesh as SphereMesh).is_hemisphere = true
	(cab.mesh as SphereMesh).height = 2.2
	_add(_torus(2.2, 0.16), _m("rim", Color("9aa3bd")), Vector3(-8, 0.05, -10.5))
	_add(_box(1.2, 0.6, 0.5), dark, Vector3(-8, 0.3, -10.5))
	_obs(-8, -10.5, 2.25, 2.2)
	# lamps around the edge
	for k in 14:
		var a := k / 14.0 * TAU + 0.2
		if sin(a) > 0.93:
			continue
		var x := cos(a) * 14.6
		var z := sin(a) * 14.6
		if absf(x) < 3.4 and z < 0.0:
			continue
		if absf(z - 6.0) < 3.2 and absf(x) > 11.0:
			continue
		_add(_cyl(0.08, 0.1, 1.6, 6), dark, Vector3(x, 0.8, z))
		_add(_sph(0.22, 8), lamp, Vector3(x, 1.7, z))
		_obs(x, z, 0.3, 1.9)
	# crates
	var crates := [[10.4, -6], [11.3, -5], [10.2, -4.6], [-11, 2.5], [-11.6, 3.6]]
	for i in crates.size():
		var c: Array = crates[i]
		var b := _add(_box(0.8, 0.8, 0.8), _m("crate" + str(i % 2), Color("8a94b0") if i % 2 else Color("9aa3bd")), Vector3(c[0], 0.4, c[1]))
		b.rotation.y = i * 0.4
		_obs(c[0], c[1], 0.6, 0.8)
	# engines at the stern
	for k in [-1, 0, 1]:
		var e := _add(_cyl(1.4, 1.8, 4.0, 12), _m("engine", Color("6a7390")), Vector3(k * 4, 1.2, -46))
		e.rotation.x = PI / 2.0
		var fl0 := _add(_sph(1.2, 12), _m("flame", Color("ffb347"), Color("ff7a1a"), 0.6, 0.0), Vector3(k * 4, 1.2, -48.1))
		fl0.scale = Vector3(1, 1, 0.3)
	# under the side platforms, the upper deck and the dome platforms
	for sd in [-1, 1]:
		_add(_cyl(6.5, 0.0, 5.0, 40), metal2, Vector3(sd * 28.5, -3.5, 6))
		_add(_torus(6.5, 0.14), glow, Vector3(sd * 28.5, 0.02, 6))
	_add(_cyl(6.5, 0.0, 6.0, 40), metal2, Vector3(0, -0.4, -38))
	_add(_torus(6.5, 0.14), _m("pglow", Color("d06aff"), Color("6a20a0"), 0.4, 0.0), Vector3(0, 3.62, -38))
	for sd in [-1, 1]:
		for k in 5:
			var w := _add(_cyl(0.35, 0.35, 0.05, 12), lamp, Vector3(sd * 5.52, 1.2, -18.5 - k * 2.8))
			w.rotation.z = PI / 2.0
	# the climb around the mast: glowing rims on the steps
	for k in 6:
		var a := deg_to_rad([90, 150, 210, 270, 330, 30][k])
		_add(_torus(0.8, 0.05), glow, Vector3(6 + 3.2 * cos(a), 1.1 * (k + 1), -11.5 + 3.2 * sin(a)))
	# bouncy flower
	var fl := Node3D.new()
	fl.position = Vector3(-9, 0, 10)
	add_child(fl)
	for i in 8:
		var a := i / 8.0 * TAU
		var p := _add(_sph(0.55, 10), _m("petal", Color("ff9ecf"), Color("5a1a38")), Vector3(cos(a) * 0.95, 0.32, sin(a) * 0.95), fl)
		p.scale = Vector3(1, 0.35, 0.6)
		p.rotation.y = -a
	_add(_cyl(0.6, 0.6, 0.12, 20), _m("heart", Color("ffd23f"), Color("8a6400")), Vector3(0, 0.38, 0), fl)
	# floating garden: cone under the island, bench and lantern
	_add(_cyl(3.0, 0.0, 3.6, 9), _m("soil", Color("8a6a4a")), Vector3(-10, 3.3, 18.5))
	var bench := Node3D.new()
	bench.position = Vector3(-10.3, 6.5, 20.8)
	bench.rotation.y = PI
	add_child(bench)
	var wood := _m("wood", Color("b07a4a"))
	_add(_box(1.8, 0.12, 0.55), wood, Vector3(0, 0.45, 0), bench)
	_add(_box(1.8, 0.5, 0.1), wood, Vector3(0, 0.8, 0.25), bench)
	pl.obs.append({"p": pl.to_w(Vector3(-10.3, 6.5, 20.8)), "l": Vector3(-10.3, 6.5, 20.8), "r": 0.9, "h": 1.0})
	_add(_cyl(0.06, 0.08, 2.2, 6), dark, Vector3(-12.6, 7.6, 19.4))
	_add(_sph(0.26, 10), lamp, Vector3(-12.6, 8.8, 19.4))
	pl.obs.append({"p": pl.to_w(Vector3(-12.6, 6.5, 19.4)), "l": Vector3(-12.6, 6.5, 19.4), "r": 0.25, "h": 2.4})
	# star fountain
	_add(_cyl(1.25, 1.25, 0.04, 24), _m("water", Color("7fd8ff"), Color("1a6a9a"), 0.1, 0.0, 0.8), Vector3(9, 0.62, 10))
	var fs := _star_mesh(Color("ffd23f"), Color("8a6400"), 0.6)
	fs.position = Vector3(9, 1.6, 10)
	add_child(fs)
	spinners.append([fs, 1.0])
	# reading nook
	_add(_cyl(1.8, 1.8, 0.02, 28), _m("rug", Color("c6a8ff"), Color.BLACK, 1.0, 0.0), Vector3(-9.5, 0.02, -3))
	for cu in [[-10.4, -2.4, Color("ff8fb1")], [-8.7, -2.2, Color("7fd8ff")]]:
		var cm := _add(_sph(0.45, 12), _m("cush" + str(cu[0]), cu[2]), Vector3(cu[0], 0.2, cu[1]))
		cm.scale = Vector3(1, 0.45, 1)
	var shelf := Node3D.new()
	shelf.position = Vector3(-11.8, 0, -4.4)
	shelf.rotation.y = 0.9
	add_child(shelf)
	_add(_box(1.6, 2.0, 0.5), wood, Vector3(0, 1, 0), shelf)
	var bc := [Color("ff8fb1"), Color("7fd8ff"), Color("ffd23f"), Color("b7f08a"), Color("c6a8ff"), Color("ffb347")]
	for r in 3:
		for i in 5:
			_add(_box(0.18, 0.42, 0.36), _m("book" + str((i + r * 2) % 6), bc[(i + r * 2) % 6]), Vector3(-0.6 + i * 0.28, 0.42 + r * 0.6, 0.12), shelf)
	_obs(-11.8, -4.4, 0.9, 2.0)
	_add(_cyl(0.05, 0.12, 0.9, 6), dark, Vector3(-8, 0.45, -4.4))
	_add(_sph(0.22, 10), lamp, Vector3(-8, 0.9, -4.4))
	_obs(-8, -4.4, 0.2, 1.0)
	# string lights from the mast
	var pc := [Color("ff8fb1"), Color("ffd23f"), Color("7fd8ff"), Color("b7f08a"), Color("c6a8ff")]
	var lines := [[Vector3(6, 8.6, -11.5), Vector3(-8, 2.2, -10.5)], [Vector3(6, 8.6, -11.5), Vector3(2.2, 1.2, 15)], [Vector3(6, 8.6, -11.5), Vector3(14, 1.7, -3)]]
	for j in lines.size():
		var A: Vector3 = lines[j][0]
		var B: Vector3 = lines[j][1]
		for i in range(1, 16):
			var u := i / 16.0
			var p := A.lerp(B, u) - Vector3(0, sin(u * PI) * 1.2, 0)
			var col: Color = pc[(i + j) % 5]
			_add(_sph(0.1, 6), _m("bulb" + str((i + j) % 5), col, col * 0.6, 0.5, 0.0), p)
	# the telescope wakes up once the 9 green stars are found
	if save.green_got() >= 9:
		_add(_sph(0.24, 10), _m("lens", Color.WHITE, Color("9fd8ff"), 0.3, 0.0), Vector3(0, 2.25, 30.8))
		_add(_torus(1.12, 0.12), _m("halo", Color("9fd8ff"), Color("3fa0ff"), 0.5, 0.0, 0.55), Vector3(0, 0.06, 30))
	# Lyra
	lyra = Node3D.new()
	lyra.set_script(NpcScript)
	lyra.position = Vector3(0, 0, 2.5)
	add_child(lyra)
	lyra.build()
	_obs(0, 2.5, 0.45, 2.0)
	# the brown feather, on the floating garden, after the secret level
	if save.has("cosmos", 0):
		feather = Node3D.new()
		feather.position = Vector3(-9.2, 7.9, 17.6)
		add_child(feather)
		var vane := _add(_sph(0.5, 12), _m("vane", Color("8a5a34"), Color("2a1608"), 0.7, 0.0), Vector3.ZERO, feather)
		vane.scale = Vector3(0.45, 1.8, 0.08)
		_add(_cyl(0.018, 0.03, 1.9, 6), _m("rach", Color("e8d0a8")), Vector3(0, -0.05, 0), feather)
		_add(_sph(0.9, 16), _m("fglow", Color("ffd9a0"), Color("806040"), 1.0, 0.0, 0.12), Vector3.ZERO, feather)
		feather.rotation.z = 0.4
	# the three domes
	for g in GAL:
		_build_dome(g)


func _build_dome(g: String) -> void:
	var G: Dictionary = GAL[g]
	var c: Vector3 = G.c
	var locked := is_locked(g)
	var door := Vector3(0, c.y, 6) - c
	door.y = 0.0
	door = door.normalized()
	var shell := SphereMesh.new()
	shell.radius = DOME_R
	shell.height = DOME_R
	shell.is_hemisphere = true
	shell.radial_segments = 40
	shell.rings = 14
	if locked:
		_add(shell, _m("veil", Color("5a6382"), Color.BLACK, 0.55, 0.35), c)
		_add(_torus(DOME_R * 0.72, 0.07), _m("band", Color("3a4262")), c + Vector3(0, DOME_R * 0.69, 0))
	else:
		_add(shell, _m("glass" + g, G.col, G.emi, 0.1, 0.2, 0.3), c)
	_add(_torus(DOME_R, 0.2), _m("rim", Color("9aa3bd")), c + Vector3(0, 0.1, 0))
	_add(_cyl(DOME_R - 0.1, DOME_R - 0.1, 0.02, 40), _m("floor" + g, G.col, Color.BLACK, 1.0, 0.0, 0.18), c + Vector3(0, 0.03, 0))
	_add(_cyl(0.5, 0.7, 0.6, 12), _m("ped", Color("6a7390")), c + Vector3(0, 0.3, 0))
	# hologram: a spinning spiral galaxy and its 3 stars (gold or purple when collected)
	var holo := Node3D.new()
	holo.position = c + Vector3(0, 1.6, 0)
	add_child(holo)
	spinners.append([holo, 0.6])
	var dotc: Color = Color("8890a8") if locked else G.col
	for arm in 3:
		for k in 14:
			var t := k / 14.0
			var a := arm / 3.0 * TAU + t * 3.2
			_add(_sph(0.07 + 0.05 * (1.0 - t), 6), _m("dot" + dotc.to_html() + str(k), dotc, dotc * 0.7, 0.5, 0.0, 0.85 - 0.5 * t), Vector3(cos(a) * (0.2 + t * 1.4), sin(k) * 0.05, sin(a) * (0.2 + t * 1.4)), holo)
	for i in 3:
		var a := i / 3.0 * TAU
		var got: bool = save.has(g, i)
		var sm: Node3D
		if got and i == 2:
			sm = _star_mesh(Color("b784ff"), Color("4a1890"), 0.45)
		elif got:
			sm = _star_mesh(Color("ffd23f"), Color("8a6400"), 0.45)
		else:
			sm = _star_mesh(Color(0.75, 0.85, 1.0), Color(0.1, 0.15, 0.3), 0.45)
		sm.position = Vector3(cos(a) * 1.9, 0.5, sin(a) * 1.9)
		holo.add_child(sm)
	domes.append({"g": g, "c": c, "door": door, "locked": locked})


## The galaxy whose open dome Alba stands in (or just in front of), or "".
func dome_at(world_pos: Vector3) -> String:
	var lp: Vector3 = pl.to_l(world_pos)
	for d in domes:
		if d.locked:
			continue
		var c: Vector3 = d.c
		if absf(lp.y - c.y) < 1.5 and Vector2(lp.x - c.x, lp.z - c.z).length() < DOME_R + 0.6:
			return d.g
	return ""


## Where Alba comes back on the Comet after a galaxy: just in front of its dome.
func arrival(g: String) -> Vector3:
	for d in domes:
		if d.g == g:
			return d.c + d.door * (DOME_R + 1.6)
	return Vector3(0, 0, -1.2)


func tick(dt: float, alba) -> void:
	for s in spinners:
		s[0].rotation.y += dt * s[1]
	lyra.tick(dt, alba.pos, alba.spin_t > 0.0)
	if feather:
		feather.visible = alba.fly_t <= 0.0
		feather.rotation.y += dt * 1.2
		feather.position.y = 7.9 + sin(Time.get_ticks_msec() / 600.0) * 0.12


func near_feather(p: Vector3) -> bool:
	return feather != null and feather.visible and pl.to_l(p).distance_to(feather.position) < 2.4


func near_book(p: Vector3) -> bool:
	var lp: Vector3 = pl.to_l(p)
	return absf(lp.y) < 0.6 and Vector2(lp.x + 11.8, lp.z + 4.4).length() < 2.6


func near_scope(p: Vector3, facing: Vector3) -> bool:
	var lp: Vector3 = pl.to_l(p)
	var d := Vector2(-lp.x, 30.0 - lp.z)
	if absf(lp.y) > 1.0 or d.length() > 2.6 or d.length() < 0.1:
		return false
	return Vector2(facing.x, facing.z).normalized().dot(d.normalized()) > 0.3
