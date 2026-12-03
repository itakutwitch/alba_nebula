extends RefCounted
## Les mondes du jeu, repris tels quels du jeu navigateur :
## - FlatBody : un plateau (repère local tournable) fait de formes simples, disques "D" et pavés "B",
##   dont certaines bougent (aller-retour sinusoïdal sur un axe).
## - SphereBody : une planète ronde qui attire vers son centre.
## Toute la physique d'Alba sur un plateau se fait dans le repère local du plateau.


class Shape:
	var kind := "disc"
	var x := 0.0
	var z := 0.0
	var w := 1.0
	var d := 1.0
	var r := 1.0
	var top := 0.0
	var h := 1.2
	var move: Dictionary = {}      # {ax:"x"|"y"|"z", amp, per, ph}
	var ice := false
	var bounce := 0.0
	var off := Vector3.ZERO        # current offset of a moving shape
	var d_off := Vector3.ZERO      # offset change during the last frame (carries Alba along)
	var mesh: Node3D
	var base := Vector3.ZERO

	static func from_dict(s: Dictionary) -> Shape:
		var o := Shape.new()
		o.kind = s.get("kind", "disc")
		o.x = s.get("x", 0.0)
		o.z = s.get("z", 0.0)
		o.w = s.get("w", 1.0)
		o.d = s.get("d", 1.0)
		o.r = s.get("r", 1.0)
		o.top = s.get("top", 0.0)
		o.h = s.get("h", 1.2)
		var mv = s.get("move", null)
		if mv is Dictionary:
			o.move = mv
		o.ice = bool(s.get("ice", false))
		var b = s.get("bounce", 0.0)
		o.bounce = float(b) if (b is float or b is int) else 0.0
		return o

	func s_top() -> float:
		return top + off.y

	func in_foot(px: float, pz: float, m: float) -> bool:
		var cx := x + off.x
		var cz := z + off.z
		if kind == "disc":
			return Vector2(px - cx, pz - cz).length() < r + m
		return absf(px - cx) < w / 2.0 + m and absf(pz - cz) < d / 2.0 + m

	## Returns [] when (px,pz) is clear of the shape widened by m, else [nx, nz, depth] to push it out.
	func push_out(px: float, pz: float, m: float) -> Array:
		var cx := x + off.x
		var cz := z + off.z
		if kind == "disc":
			var dx := px - cx
			var dz := pz - cz
			var l := Vector2(dx, dz).length()
			if l >= r + m:
				return []
			if l < 1e-4:
				dx = 1.0
				dz = 0.0
				l = 1.0
			return [dx / l, dz / l, r + m - l]
		var hw := w / 2.0
		var hd := d / 2.0
		var lx := px - cx
		var lz := pz - cz
		var qx := clampf(lx, -hw, hw)
		var qz := clampf(lz, -hd, hd)
		var ex := lx - qx
		var ez := lz - qz
		var el := Vector2(ex, ez).length()
		if el > 1e-5:
			return [ex / el, ez / el, m - el] if el < m else []
		var ox := hw - absf(lx)
		var oz := hd - absf(lz)
		if ox < oz:
			return [signf(lx) if lx != 0.0 else 1.0, 0.0, ox + m]
		return [0.0, signf(lz) if lz != 0.0 else 1.0, oz + m]

	func mover_offset(t: float) -> Vector3:
		var o := Vector3.ZERO
		if move.is_empty():
			return o
		var v: float = sin(t * TAU / float(move.get("per", 4.0)) + float(move.get("ph", 0.0))) * float(move.get("amp", 0.0))
		match String(move.get("ax", "x")):
			"x": o.x = v
			"y": o.y = v
			"z": o.z = v
		return o


class Bar:
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var length := 2.0
	var sp := 1.0
	var a := 0.0
	var node: Node3D


class FlatBody:
	var flat := true
	var name := ""
	var theme := "jardin"
	var c := Vector3.ZERO
	var basis := Basis.IDENTITY
	var inv := Basis.IDENTITY
	var up := Vector3.UP
	var range_ := 8.0
	var shapes: Array = []
	var bars: Array = []
	var min_top := 0.0
	var box := {}
	var land = null
	var cp := false
	var data: Dictionary
	var node: Node3D
	var obs: Array = []          # round obstacles {p: world pos, l: local pos, r, h}

	func _init(dd: Dictionary) -> void:
		data = dd
		name = dd.get("name", "")
		theme = dd.get("theme", "jardin") if dd.get("theme") != null else "jardin"
		var cc: Array = dd.get("c", [0, 0, 0])
		c = Vector3(cc[0], cc[1], cc[2])
		var rot = dd.get("rot", null)
		if rot is Array:
			# same as three.js Euler "XYZ": R = Rx * Ry * Rz
			basis = Basis(Vector3.RIGHT, rot[0]) * Basis(Vector3.UP, rot[1]) * Basis(Vector3.BACK, rot[2])
		inv = basis.inverse()
		up = (basis * Vector3.UP).normalized()
		var rg = dd.get("range", null)
		range_ = float(rg) if rg != null else 8.0
		land = dd.get("land", null)
		cp = bool(dd.get("cp", false))
		var x0 := 1e9
		var x1 := -1e9
		var z0 := 1e9
		var z1 := -1e9
		var y1 := -1e9
		var mt := 1e9
		for s in dd.get("shapes", []):
			var o := Shape.from_dict(s)
			o.off = o.mover_offset(0.0)
			shapes.append(o)
			var amp: float = float(o.move.get("amp", 0.0)) if not o.move.is_empty() else 0.0
			var ex := (o.r if o.kind == "disc" else o.w / 2.0) + amp
			var ez := (o.r if o.kind == "disc" else o.d / 2.0) + amp
			var ay := amp if String(o.move.get("ax", "")) == "y" else 0.0
			x0 = minf(x0, o.x - ex)
			x1 = maxf(x1, o.x + ex)
			z0 = minf(z0, o.z - ez)
			z1 = maxf(z1, o.z + ez)
			y1 = maxf(y1, o.top + ay)
			mt = minf(mt, o.top - ay)
		box = {"x0": x0, "x1": x1, "z0": z0, "z1": z1, "y1": y1}
		min_top = mt
		for b in dd.get("bars", []):
			var br := Bar.new()
			br.x = b.get("x", 0.0)
			br.y = b.get("y", 0.0)
			br.z = b.get("z", 0.0)
			br.length = b.get("len", 2.0)
			br.sp = b.get("sp", 1.0)
			bars.append(br)

	func to_l(p: Vector3) -> Vector3:
		return inv * (p - c)

	func to_w(l: Vector3) -> Vector3:
		return basis * l + c

	func up_at(_p: Vector3) -> Vector3:
		return up

	## Distance used to decide which world pulls Alba while she is in the air.
	func zone_d(p: Vector3) -> float:
		var l := to_l(p)
		var best := 1e9
		for s in shapes:
			var t: float = s.s_top()
			if l.y >= t - 0.3 and l.y - t < range_ and s.in_foot(l.x, l.z, 0.2):
				best = minf(best, maxf(0.0, l.y - t))
		if best < 1e9:
			return best
		if l.x > box.x0 - 3 and l.x < box.x1 + 3 and l.z > box.z0 - 3 and l.z < box.z1 + 3 and l.y > min_top - 14 and l.y < box.y1 + 8:
			return 9.0
		return 1e9

	func ground_under(l: Vector3) -> float:
		var top := -1e9
		for s in shapes:
			var t: float = s.s_top()
			if t <= l.y + 0.05 and t > top and s.in_foot(l.x, l.z, 0.0):
				top = t
		return top

	func update_movers(t: float) -> void:
		for s in shapes:
			if s.move.is_empty():
				continue
			var o: Vector3 = s.mover_offset(t)
			s.d_off = o - s.off
			s.off = o
			if s.mesh:
				s.mesh.position = s.base + s.off


class SphereBody:
	var flat := false
	var name := ""
	var key := ""
	var c := Vector3.ZERO
	var r := 5.0
	var range_ := 8.0
	var cols: Array = []
	var en := 0
	var data: Dictionary
	var node: Node3D
	var obs: Array = []          # round obstacles {p: world pos, r, h}
	var taken: Array = []        # directions already used on the surface

	func _init(dd: Dictionary) -> void:
		data = dd
		name = dd.get("name", "")
		key = dd.get("key", "")
		var cc: Array = dd.get("c", [0, 0, 0])
		c = Vector3(cc[0], cc[1], cc[2])
		r = dd.get("r", 5.0)
		var rg = dd.get("range", null)
		range_ = float(rg) if rg != null else 8.0
		cols = dd.get("cols", [])
		en = int(dd.get("en", 0))

	func up_at(p: Vector3) -> Vector3:
		return (p - c).normalized()

	func zone_d(p: Vector3) -> float:
		var sd := p.distance_to(c) - r
		return sd if sd < range_ else 1e9
