extends Node3D
## Construit un niveau à partir des données exportées du jeu navigateur (levels/levels.json)
## et fait vivre ce qui bouge (plateformes mobiles, barres tournantes).

const Bodies := preload("res://scripts/bodies.gd")

const THEMES := {
	"prairie": [0x6aa848, 0x6a4a2a], "cosmos": [0x7f8cff, 0x23285e], "fort": [0x8d859e, 0x4a4358],
	"jardin": [0x7ed957, 0x9a6a3e], "givre": [0xe6f4ff, 0x8fb8e0], "braise": [0x8a7480, 0x3a2a30],
	"ceil": [0xc9a6ff, 0x6a4aa0], "mover": [0xffd86a, 0xb0862a], "ice": [0xbfeaff, 0x6fa8d8], "hub": [0xa4adc3, 0x6a7290],
}

var data: Dictionary
var bodies: Array = []
var flat_t := 0.0
var _mats := {}


static func hex(c: int) -> Color:
	return Color.hex((c << 8) | 0xff)


func _mat(key: String, col: int, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = hex(col)
	m.roughness = rough
	m.metallic = metal
	_mats[key] = m
	return m


func build(d: Dictionary) -> void:
	data = d
	var theme_default := "hub" if d.get("hub", false) else String(d.get("galaxy", "jardin"))
	for pd in d.get("planets", []):
		if pd.get("flat", false):
			var fb = Bodies.FlatBody.new(pd)
			if pd.get("theme") == null:
				fb.theme = theme_default
			bodies.append(fb)
			_build_flat(fb)
		else:
			var sb = Bodies.SphereBody.new(pd)
			bodies.append(sb)
			_build_sphere(sb)
	_build_star_marker()


func _theme_cols(k: String) -> Array:
	return THEMES.get(k, THEMES["jardin"])


func _build_flat(fb) -> void:
	var g := Node3D.new()
	g.transform = Transform3D(fb.basis, fb.c)
	add_child(g)
	fb.node = g
	for s in fb.shapes:
		var k: String = "ice" if s.ice else ("mover" if not s.move.is_empty() else fb.theme)
		var cols := _theme_cols(k)
		var top_m := _mat(k + "0", cols[0], 0.18 if k == "ice" else 0.85, 0.25 if k == "ice" else 0.0)
		var side_m := _mat(k + "1", cols[1])
		var m := MeshInstance3D.new()
		var cap := MeshInstance3D.new()
		if s.kind == "box":
			var bm := BoxMesh.new()
			bm.size = Vector3(s.w, s.h, s.d)
			bm.material = side_m
			m.mesh = bm
			var tm := BoxMesh.new()
			tm.size = Vector3(s.w + 0.02, 0.08, s.d + 0.02)
			tm.material = top_m
			cap.mesh = tm
		else:
			var cm := CylinderMesh.new()
			cm.top_radius = s.r
			cm.bottom_radius = s.r * 0.94
			cm.height = s.h
			cm.radial_segments = maxi(12, int(round(s.r * 7.0)))
			cm.material = side_m
			m.mesh = cm
			var tc := CylinderMesh.new()
			tc.top_radius = s.r + 0.01
			tc.bottom_radius = s.r + 0.01
			tc.height = 0.08
			tc.radial_segments = cm.radial_segments
			tc.material = top_m
			cap.mesh = tc
			if s.move.is_empty() and s.r >= 1.2:
				var cone := MeshInstance3D.new()
				var co := CylinderMesh.new()
				co.top_radius = s.r * 0.85
				co.bottom_radius = 0.0
				co.height = s.r * 1.2
				co.radial_segments = 7
				co.material = side_m
				cone.mesh = co
				cone.position = Vector3(0, -s.h / 2.0 - s.r * 0.6, 0)
				m.add_child(cone)
		cap.position = Vector3(0, s.h / 2.0 - 0.03, 0)
		m.add_child(cap)
		m.position = Vector3(s.x, s.top - s.h / 2.0, s.z)
		s.base = m.position
		m.position += s.off
		g.add_child(m)
		s.mesh = m
	var bar_m := StandardMaterial3D.new()
	bar_m.albedo_color = hex(0xff6a8a)
	bar_m.emission_enabled = true
	bar_m.emission = hex(0x7a1838)
	for b in fb.bars:
		var bg := Node3D.new()
		bg.position = Vector3(b.x, b.y, b.z)
		g.add_child(bg)
		var bar := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.17
		cy.bottom_radius = 0.17
		cy.height = b.length * 2.0
		cy.material = bar_m
		bar.mesh = cy
		bar.rotation.z = PI / 2.0
		bg.add_child(bar)
		b.node = bg


func _build_sphere(sb) -> void:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = sb.r
	sm.height = sb.r * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = hex(int(sb.cols[0])) if sb.cols.size() > 0 else Color(0.6, 0.7, 0.9)
	mat.roughness = 0.9
	var emi = sb.data.get("emi", null)
	if emi != null:
		mat.emission_enabled = true
		mat.emission = hex(int(emi))
		mat.emission_energy_multiplier = 0.6
	sm.material = mat
	m.mesh = sm
	m.position = sb.c
	add_child(m)
	sb.node = m


func _build_star_marker() -> void:
	var st = data.get("star", null)
	if not (st is Dictionary):
		return
	var pl = bodies[int(st.get("on", 0))]
	var at: Array = st.get("at", [0, 0, 0])
	var p := Vector3(at[0], at[1], at[2])
	var star := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.9, 0.9, 0.3)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.85, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1, 0.75, 0.1)
	pm.material = mat
	star.mesh = pm
	star.name = "Star"
	add_child(star)
	star.global_position = pl.to_w(p + Vector3(0, 1.2, 0)) if pl.flat else p


func tick(dt: float) -> void:
	flat_t += dt
	for b in bodies:
		if b.flat:
			b.update_movers(flat_t)
			for bar in b.bars:
				bar.a += bar.sp * dt
				if bar.node:
					bar.node.rotation.y = bar.a
	var star := get_node_or_null("Star")
	if star:
		star.rotate_y(dt * 2.0)
