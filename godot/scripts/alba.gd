extends Node3D
## Alba : déplacements, sauts et caméra, portés fidèlement depuis le jeu navigateur.
## La physique est "maison" (comme dans le navigateur) : gravité vers la planète la plus proche,
## ou vers le "bas" d'un plateau plat, avec des collisions analytiques sur les formes D et B.

const Bodies := preload("res://scripts/bodies.gd")

const G := 26.0
const JUMP := 11.0
const SPEED := 7.2
const R := 0.3          # body radius for walls
const HEAD := 1.45      # head height (ceilings)

signal fell_in_void
signal hurt_taken
signal died(cause: String)

var level                 # the level node (holds `bodies` and `flat_t`)
var bodies: Array = []

# --- state (same names as the browser version, in snake_case)
var pos := Vector3.ZERO
var vt := Vector3.ZERO     # tangent velocity
var vr := 0.0              # speed along "up"
var planet := 0
var grounded := true
var up := Vector3.UP
var s_up := Vector3.UP     # smoothed up, for the camera
var facing := Vector3(0, 0, 1)
var cam_f := Vector3(0, 0, 1)
var pitch := 0.42
var jump_buf := 0.0
var spin_buf := 0.0
var spin_t := 0.0
var spin_cd := 0.0
var air_spun := false
var jump_n := 0
var land_t := 9.0
var long_j := false
var flip := 0.0
var flip_dir := 0
var side_f := 0
var side_a := 0.0
var skid_t := 0.0
var skid_dir := Vector3.ZERO
var crouch := false
var crouch_s := 1.0
var sq := 0.0
var sqv := 0.0
var pound = null           # {t}
var pound_hit := 0.0
var cr_prev := false
var ledge = null           # {s, top, nx, nz, hx, hz, t, climb}
var ledge_cd := 0.0
var g_s = null             # shape Alba stands on
var hurt := 0.0
var recenter := 0.0
var step_off := 0.0
var walk := 0.0
var last_safe := {}
var controls := true
var hp := 3
var cool := 0.0
var flight = null          # flying between worlds on a launch star
var dead := false
var fly_t := 0.0          # free flight with the brown feather (Comet only)
var wings: Node3D
var audio = null           # audio.gd

# --- visuals
var model: Node3D          # turned toward `facing`
var pivot: Node3D          # flips and spins around the waist
var body: Node3D
var arms: Array = []
var feet: Array = []
var camera: Camera3D


func _ready() -> void:
	_build_model()
	camera = Camera3D.new()
	camera.fov = 60.0
	camera.far = 1000.0
	camera.top_level = true
	add_child(camera)
	camera.current = true


# ------------------------------------------------------------------ helpers
static func tangent(v: Vector3, u: Vector3) -> Vector3:
	v -= u * v.dot(u)
	if v.length_squared() < 1e-6:
		v = Vector3(1, 0, 0) - u * u.x
	return v.normalized()


func change_up(nu: Vector3) -> void:
	var q: Quaternion
	if up.dot(nu) < -0.999:
		q = Quaternion(tangent(cam_f, up), PI)
	elif up.dot(nu) > 0.999999:
		up = nu
		return
	else:
		q = Quaternion(up, nu)
	cam_f = q * cam_f
	facing = q * facing
	up = nu


func place(on: int, local_or_world: Vector3) -> void:
	planet = on
	var pl = bodies[on]
	if pl.flat:
		pos = pl.to_w(local_or_world)
	else:
		pos = local_or_world
	up = pl.up_at(pos)
	s_up = up
	vt = Vector3.ZERO
	vr = 0.0
	grounded = true
	g_s = null
	ledge = null
	pound = null
	facing = tangent(Vector3(0, 0, 1), up)
	cam_f = facing
	pitch = 0.42
	last_safe = {"pi": on, "pos": pos, "up": up}
	camera.global_position = pos + up * 4.0 - cam_f * 7.0


func _land() -> void:
	var imp := -vr
	if vr < 0.0:
		vr = 0.0
	if not grounded:
		var k := clampf(maxf(0.0, imp) / 16.0, 0.0, 1.0)
		sq = -0.05 - 0.1 * k
		sqv = 0.0
		land_t = 0.0
		long_j = false
		flip_dir = 0
		side_f = 0
	grounded = true
	air_spun = false


## Hit by a slime, a bar or spikes: knocked back, loses a heart.
func hit(away: Vector3) -> void:
	if hurt > 0.0 or dead:
		return
	take_hit(away)
	hp = maxi(0, hp - 1)
	if hp <= 0:
		dead = true
		vr = 10.0
		vt = Vector3.ZERO
		died.emit("hp")


func launch(all_bodies: Array, to: int) -> void:
	var B = all_bodies[to]
	var A = all_bodies[planet]
	var p0 := pos
	var land_dir: Vector3 = B.up if B.flat else (A.c - B.c).normalized()
	var p2: Vector3
	if B.flat:
		var la = B.land if B.land != null else [0, 0, 0]
		p2 = B.to_w(Vector3(la[0], la[1], la[2]))
	else:
		p2 = B.c + land_dir * B.r * 0.992
	var line := p2 - p0
	var L := line.length()
	var perp := tangent(Vector3.UP, line.normalized())
	var p1 := (p0 + p2) * 0.5 + perp * L * 0.3
	flight = {"p0": p0, "p1": p1, "p2": p2, "t": 0.0, "dur": 1.3 + L * 0.025, "qa": Quaternion(Vector3.UP, up), "qb": Quaternion(Vector3.UP, land_dir), "to": to}
	vt = Vector3.ZERO
	vr = 0.0
	grounded = false
	ledge = null
	pound = null


func _sfx(f1: float, f2: float, d: float, type: String, v: float) -> void:
	if audio:
		audio.beep(f1, f2, d, type, v)


func take_hit(away: Vector3) -> void:
	if hurt > 0.0:
		return
	_sfx(300, 90, 0.3, "square", 0.08)
	vt = away * 9.0
	vr = 7.0
	grounded = false
	hurt = 2.0
	ledge = null
	pound = null
	hurt_taken.emit()


# ------------------------------------------------------------------ input
func _input_dir() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_back", "move_forward")


func _crouch_held() -> bool:
	return Input.is_action_pressed("crouch")


func _unhandled_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam_f = cam_f.rotated(up, -mm.relative.x * 0.006).normalized()
		pitch = clampf(pitch + mm.relative.y * 0.004, 0.08, 1.15)


# ------------------------------------------------------------------ main step
func step(dt: float) -> void:
	var ctl := controls
	if ctl and Input.is_action_just_pressed("jump"):
		jump_buf = 0.15
	if ctl and Input.is_action_just_pressed("spin"):
		spin_buf = 0.15
	if ctl and Input.is_action_just_pressed("cam"):
		recenter = 0.45
	jump_buf -= dt
	spin_buf -= dt
	spin_cd -= dt
	spin_t = maxf(0.0, spin_t - dt)
	hurt = maxf(0.0, hurt - dt)
	if pound_hit > 0.0:
		pound_hit -= dt
	if ledge_cd > 0.0:
		ledge_cd -= dt
	cool -= dt

	# flying between worlds on a launch star
	if flight != null:
		var fl: Dictionary = flight
		fl.t = minf(1.0, fl.t + dt / fl.dur)
		var u: float = fl.t
		var e := 2.0 * u * u if u < 0.5 else 1.0 - 2.0 * (1.0 - u) * (1.0 - u)
		var a := 1.0 - e
		pos = fl.p0 * (a * a) + fl.p1 * (2.0 * a * e) + fl.p2 * (e * e)
		var qa: Quaternion = fl.qa
		change_up((qa.slerp(fl.qb, u * u * (3.0 - 2.0 * u)) * Vector3.UP).normalized())
		spin_t = 0.3
		if fl.t >= 1.0:
			flight = null
			planet = fl.to
			grounded = true
			cool = 0.8
			spin_t = 0.0
			var pl0 = bodies[planet]
			if pl0.flat:
				last_safe = {"pi": planet, "pos": pos, "up": pl0.up}
		_animate(dt, 0.0)
		return

	# right stick turns the camera
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.22 or absf(ry) > 0.22:
		cam_f = cam_f.rotated(up, -rx * 0.045 * dt * 60.0).normalized()
		pitch = clampf(pitch + ry * 0.02 * dt * 60.0, 0.08, 1.15)

	# in the air, gravity switches to the world whose pull zone you are in (closest surface wins);
	# a flat world keeps its pull when you leap off its edge
	if not grounded and ledge == null:
		var cur = bodies[planet]
		var cd: float = minf(cur.zone_d(pos), 9.0 if cur.flat else 1e9)
		var best := -1
		var bd: float = minf(cd, 1e8) - 0.3
		for i in bodies.size():
			if i == planet:
				continue
			var sd: float = bodies[i].zone_d(pos)
			if sd < bd:
				bd = sd
				best = i
		if best >= 0:
			var v := vt + up * vr
			var nu: Vector3 = bodies[best].up_at(pos)
			planet = best
			vr = v.dot(nu)
			change_up(nu)
			vt = v - nu * vr
			g_s = null

	var pl = bodies[planet]
	var inp := _input_dir() if ctl else Vector2.ZERO
	var f := tangent(cam_f, up)
	var right := f.cross(up)
	var want := f * inp.y + right * inp.x
	if want.length() > 1.0:
		want = want.normalized()
	want *= SPEED
	crouch = ctl and grounded and _crouch_held()
	if crouch:
		want *= 0.35
	# free flight (feather): glides forward, left/right steers, up/down inverted like a plane, jump = faster
	if fly_t > 0.0:
		fly_t -= dt
		if not grounded and ctl:
			var fa0 := tangent(facing, up).rotated(up, -clampf(inp.x, -1.0, 1.0) * dt * 2.4)
			facing = fa0
			want = fa0 * SPEED * 1.6 * (1.5 if Input.is_action_pressed("jump") else 1.0)
			recenter = maxf(recenter, 0.06)
		else:
			want *= 1.6
	if grounded:
		land_t += dt
	var rate := 0.0
	if grounded:
		if g_s != null and g_s.ice:
			rate = 1.3
		elif crouch:
			rate = 5.0
		elif vt.dot(want) < 0.0:
			rate = 5.0
		else:
			rate = 12.0
	else:
		rate = 0.15 if long_j else (2.5 if jump_n >= 2 else 4.0)
	vt = vt.lerp(want, 1.0 - exp(-dt * rate))
	if want.length_squared() > 0.5:
		var wd := want.normalized()
		var fa := tangent(facing, up)
		var ang := fa.angle_to(wd)
		var sgn := -1.0 if fa.cross(wd).dot(up) < 0.0 else 1.0
		facing = fa.rotated(up, sgn * minf(ang, maxf(dt * 5.0, ang * (1.0 - exp(-dt * 11.0)))))

	# skid: pushing against your own momentum opens a short side-flip window
	skid_t -= dt
	if grounded and want.length_squared() > 0.5 and vt.length() > SPEED * 0.15 and vt.dot(want) < -0.2 * vt.length() * want.length():
		skid_t = 0.32
		skid_dir = want.normalized()

	# hanging from a ledge: jump or push toward the wall = climb, crouch or pull away = let go
	if ledge != null and ledge.get("climb") == null:
		ledge.t += dt
		air_spun = true
		jump_n = 0
		var n: Vector3 = pl.basis * Vector3(ledge.nx, 0, ledge.nz)
		facing = -n
		var push := want.normalized().dot(n) if want.length_squared() > 0.25 else 0.0
		var cr := ctl and _crouch_held()
		if ctl and (jump_buf > 0.0 or (push < -0.6 and ledge.t > 0.3)):
			jump_buf = 0.0
			ledge["climb"] = 0.0
		elif ctl and ((cr and not cr_prev) or (push > 0.6 and ledge.t > 0.2)):
			ledge = null
			ledge_cd = 0.45
			vr = -1.0
			cr_prev = true
			pos += n * 0.12
		jump_buf = 0.0
		spin_buf = 0.0

	# jumps
	if ctl and jump_buf > 0.0 and grounded:
		var spd := vt.length()
		var fw := tangent(facing, up)
		if crouch and spd > SPEED * 0.25:      # long jump: low and far
			_sfx(300, 900, 0.25, "triangle", 0.12)
			vr = 8.5
			vt = fw * 16.0
			long_j = true
			jump_n = 0
			flip = 0.0
			flip_dir = 0
		elif crouch:                            # backflip: very high, small hop backwards
			_sfx(330, 1300, 0.3, "triangle", 0.12)
			vr = 15.5
			vt = fw * -2.5
			jump_n = 0
			flip = 0.0
			flip_dir = -1
		elif skid_t > 0.0 and skid_dir != Vector3.ZERO:   # side flip: turn around, very high
			_sfx(350, 1350, 0.3, "triangle", 0.12)
			vr = 15.0
			vt = skid_dir * 3.5
			facing = skid_dir
			jump_n = 0
			flip = 0.0
			flip_dir = 0
			side_f = 1 if facing.cross(up).dot(cam_f) > 0.0 else -1
			side_a = 0.0
			skid_t = 0.0
		else:                                   # single, double, triple jump
			jump_n = jump_n + 1 if (land_t < 0.28 and jump_n > 0 and jump_n < 3 and spd > SPEED * 0.3) else 1
			vr = [0.0, JUMP, 13.5, 16.5][jump_n]
			_sfx([0, 380, 470, 560][jump_n], [0, 760, 1000, 1400][jump_n], 0.18 + jump_n * 0.04, "triangle", 0.15)
			flip = 0.0
			flip_dir = 1 if jump_n == 3 else 0
		grounded = false
		jump_buf = 0.0
		sq = 0.12
		sqv = 0.0

	# spin: on the ground or once per jump in the air (a little lift)
	if ctl and spin_buf > 0.0 and spin_cd <= 0.0 and (grounded or not air_spun):
		spin_buf = 0.0
		spin_t = 0.45
		spin_cd = 0.6
		_sfx(520, 1500, 0.3, "sawtooth", 0.05)
		_sfx(780, 2200, 0.3, "sine", 0.08)
		if not grounded and long_j:
			long_j = false
			var l := vt.length()
			if l > SPEED * 0.8:
				vt *= SPEED * 0.8 / l
		if not grounded:
			air_spun = true
			_sfx(260, 900, 0.15, "triangle", 0.12)
			vr = maxf(vr, 0.0) * 0.3 + 9.0
			vt *= 1.15

	# ground pound: crouch in the air
	var cr_now := ctl and _crouch_held()
	if cr_now and not cr_prev and not grounded and pound == null and ledge == null and not long_j and fly_t <= 0.0:
		pound = {"t": 0.0}
		_sfx(620, 880, 0.12, "triangle", 0.07)
		vt = Vector3.ZERO
		vr = 0.0
		spin_t = 0.0
		flip_dir = 0
		side_f = 0
	cr_prev = cr_now

	vr -= G * dt * (0.45 if (spin_t > 0.0 and vr < 0.0) else 1.0)
	if fly_t > 0.0 and not grounded:
		vr += (-clampf(inp.y, -1.0, 1.0) * 8.0 - vr) * (1.0 - exp(-dt * 3.0))
	if pound != null and not grounded:
		pound.t += dt
		vt = Vector3.ZERO
		vr = 0.0 if pound.t < 0.26 else -30.0
	if pl.flat and grounded and g_s != null and not g_s.move.is_empty():
		pos += pl.basis * g_s.d_off

	var prev := pos
	pos += vt * dt + up * vr * dt
	var mag := vt.length()
	if pl.flat:
		_flat_phys(pl, prev, dt, want, ctl)
	else:
		var d: float = pos.distance_to(pl.c)
		var nu: Vector3 = (pos - pl.c).normalized()
		change_up(nu)
		vt -= nu * vt.dot(nu)
		if vt.length_squared() > 1e-8:
			vt = vt.normalized() * mag
		var gr: float = pl.r * 0.992
		var hgt := d - gr
		for o in pl.obs:
			if hgt > o.h or o.p.distance_to(pos) > o.r + 0.3 + o.h + 0.5:
				continue
			var dv: Vector3 = pos - o.p
			dv -= up * dv.dot(up)
			var l := dv.length()
			var mn: float = o.r + 0.3
			if l < mn:
				if l < 1e-4:
					dv = -tangent(facing, up)
				else:
					dv /= l
				pos += dv * (mn - l)
				pos = pl.c + (pos - pl.c).normalized() * d
				var into := vt.dot(dv)
				if into < 0.0:
					vt -= dv * into
					var side := dv.cross(up)
					vt -= side * (into * 0.9 * (-1.0 if side.dot(want) < 0.0 else 1.0))
		change_up((pos - pl.c).normalized())
		if d <= gr or (vr <= 0.0 and d <= gr + 0.15):
			pos = pl.c + up * gr
			_land()
		else:
			grounded = false

	# ground pound impact
	if pound != null and (grounded or ledge != null):
		var ok: bool = grounded and pound.t > 0.26
		pound = null
		if ok:
			pound_hit = 0.18
			sq = 0.2
			sqv = 0.0
			land_t = 9.0
			jump_n = 0

	walk += dt * mag * 1.8
	_animate(dt, mag)


# ------------------------------------------------------------------ flat worlds
func _flat_phys(pl, prev: Vector3, dt: float, want: Vector3, ctl: bool) -> void:
	change_up(pl.up)
	vt -= pl.up * vt.dot(pl.up)
	# hanging from a ledge, or pulling herself up onto it
	if ledge != null:
		vt = Vector3.ZERO
		vr = 0.0
		g_s = null
		if ledge.get("climb") != null:
			ledge.climb += dt / 0.34
			var u: float = minf(1.0, ledge.climb)
			var upk := minf(1.0, u / 0.6)
			var inw := maxf(0.0, (u - 0.45) / 0.55)
			var lp := Vector3(ledge.hx - ledge.nx * 0.75 * inw, ledge.top - 1.45 + 1.47 * (upk * upk * (3.0 - 2.0 * upk)), ledge.hz - ledge.nz * 0.75 * inw)
			if u >= 1.0:
				lp.y = ledge.top
				g_s = ledge.s
				ledge = null
				pos = pl.to_w(lp)
				grounded = true
				land_t = 9.0
				air_spun = false
				sq = -0.08
				sqv = 0.0
				last_safe = {"pi": planet, "pos": pos, "up": pl.up}
			else:
				pos = pl.to_w(lp)
				grounded = false
			return
		pos = pl.to_w(Vector3(ledge.hx, ledge.top - 1.45, ledge.hz))
		grounded = false
		return

	var lp: Vector3 = pl.to_l(pos)
	var pp: Vector3 = pl.to_l(prev)
	# round obstacles (trees, rocks, crystals...): push out and slide around
	for o in pl.obs:
		var ol: Vector3 = o.l
		if lp.y > ol.y + o.h or lp.y + 1.4 < ol.y:
			continue
		var dx: float = lp.x - ol.x
		var dz: float = lp.z - ol.z
		var l := Vector2(dx, dz).length()
		var mn: float = o.r + 0.3
		if l < mn:
			var nx := 1.0
			var nz := 0.0
			if l > 1e-4:
				nx = dx / l
				nz = dz / l
			lp.x += nx * (mn - l)
			lp.z += nz * (mn - l)
			var n: Vector3 = pl.basis * Vector3(nx, 0, nz)
			var into := vt.dot(n)
			if into < 0.0:
				vt -= n * into
				var side := n.cross(up)
				vt -= side * (into * 0.9 * (-1.0 if side.dot(want) < 0.0 else 1.0))
	# walls and ceilings
	for s in pl.shapes:
		var top: float = s.s_top()
		var bot: float = top - s.h
		if lp.y >= top - 0.02 or lp.y + HEAD <= bot:
			continue
		var po: Array = s.push_out(lp.x, lp.z, R)
		if po.is_empty():
			continue
		var mv_slack: float = (absf(s.d_off.y) + 0.05) if not s.move.is_empty() else 0.0
		if pp.y >= top - 0.06 - mv_slack:
			continue                                  # coming from above: that's a landing
		if grounded and top - lp.y <= 0.36:
			continue                                  # small step: walk up it
		if pp.y + HEAD <= bot + 0.06 + absf(s.d_off.y) and vr > 0.0:
			lp.y = bot - HEAD                         # bonk under a ceiling
			vr = 0.0
			continue
		lp.x += po[0] * po[2]
		lp.z += po[1] * po[2]
		var n: Vector3 = pl.basis * Vector3(po[0], 0, po[1])
		var into := vt.dot(n)
		# ledge grab: falling against a wall whose top is at hand height
		if ctl and not grounded and vr < 0.0 and s.move.is_empty() and pound == null and ledge_cd <= 0.0 and ledge == null and fly_t <= 0.0 \
				and top - lp.y > 0.9 and top - lp.y < 1.75 and not _blocked_above(pl, s, top, lp.x - po[0] * 0.6, lp.z - po[1] * 0.6):
			ledge = {"s": s, "top": top, "nx": po[0], "nz": po[1], "hx": lp.x, "hz": lp.z, "t": 0.0, "climb": null}
			long_j = false
			spin_t = 0.0
			flip_dir = 0
			side_f = 0
			facing = -n
			sq = 0.1
			sqv = 0.0
		if into < 0.0:
			vt -= n * into

	# ground
	var g_top := -1e9
	var gs = null
	var snap := 0.4 if (grounded and vr <= 0.0) else (0.15 if vr <= 0.0 else 0.0)
	for s in pl.shapes:
		var t: float = s.s_top()
		if not s.in_foot(lp.x, lp.z, 0.22):
			continue
		var mv_slack: float = (absf(s.d_off.y) + 0.05) if not s.move.is_empty() else 0.0
		if lp.y <= t + snap + 1e-4 and (pp.y >= t - 0.06 - mv_slack or (grounded and t - lp.y <= 0.36)) and t > g_top:
			g_top = t
			gs = s
	if gs != null and (vr <= 0.0 or lp.y < g_top):
		var rise := g_top - lp.y
		if grounded and rise > 0.02 and rise < 0.45:
			step_off = minf(0.6, step_off + rise)
		elif grounded and rise < -0.02 and rise > -0.45:
			step_off = maxf(-0.6, step_off + rise)
		lp.y = g_top
		pos = pl.to_w(lp)
		_land()
		g_s = gs
		if gs.bounce > 0.0:
			_sfx(220, 880, 0.35, "sine", 0.1)
			vr = gs.bounce
			grounded = false
			g_s = null
			jump_n = 0
			air_spun = false
		elif gs.move.is_empty():
			last_safe = {"pi": planet, "pos": pos, "up": pl.up}
	else:
		pos = pl.to_w(lp)
		grounded = false
		g_s = null

	# rotating bars
	if ctl and hurt <= 0.0:
		for b in pl.bars:
			if not (lp.y < b.y + 0.25 and lp.y + 1.3 > b.y - 0.25):
				continue
			var dx := cos(b.a)
			var dz := -sin(b.a)
			var px: float = lp.x - b.x
			var pz: float = lp.z - b.z
			var t := clampf(px * dx + pz * dz, -b.length, b.length)
			if Vector2(px - dx * t, pz - dz * t).length() < 0.5:
				var kx: float = b.sp * pz
				var kz: float = -b.sp * px
				var kl := Vector2(kx, kz).length()
				if kl < 1e-6:
					kl = 1.0
				var pl2 := Vector2(px, pz).length()
				if pl2 < 1e-6:
					pl2 = 1.0
				hit((pl.basis * Vector3(kx / kl + px / pl2 * 0.6, 0, kz / kl + pz / pl2 * 0.6)).normalized())
				break

	# falling into the void
	if not grounded and ctl and lp.y < pl.min_top - 12.0:
		fell_in_void.emit()


func _blocked_above(pl, s, top: float, x: float, z: float) -> bool:
	for o in pl.shapes:
		if o != s and o.s_top() > top + 0.1 and o.s_top() - o.h < top + 1.6 and o.in_foot(x, z, 0.1):
			return true
	return false


# ------------------------------------------------------------------ camera
func update_camera(dt: float) -> void:
	var c := s_up.dot(up)
	if c < 0.99999:
		var ax := s_up.cross(up)
		if ax.length_squared() < 1e-8:
			ax = tangent(cam_f, up)
		s_up = s_up.rotated(ax.normalized(), acos(clampf(c, -1.0, 1.0)) * (1.0 - exp(-dt * 5.0))).normalized()
	if recenter > 0.0:
		recenter -= dt
		var wt := tangent(facing, up)
		var k := 1.0 - exp(-dt * 12.0)
		var cf0 := tangent(cam_f, up)
		var a := acos(clampf(cf0.dot(wt), -1.0, 1.0))
		if a > 1e-4:
			var sg := signf(cf0.cross(wt).dot(up))
			if sg == 0.0:
				sg = 1.0
			cam_f = cam_f.rotated(up, sg * a * k).normalized()
		pitch += (0.42 - pitch) * k
	var cf := tangent(cam_f, s_up)
	var dist := 8.0
	var target := pos + s_up * (1.0 + sin(pitch) * dist) - cf * (cos(pitch) * dist)
	camera.global_position = camera.global_position.lerp(target, 1.0 - exp(-dt * 7.0))
	var look := pos + s_up * (1.2 - step_off)
	step_off *= exp(-dt * 10.0)
	if camera.global_position.distance_to(look) > 0.01:
		camera.look_at(look, s_up)


# ------------------------------------------------------------------ model and animation
func _mat(col: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


func _build_model() -> void:
	# Placeholder Alba (smooth shapes): white dress, owl hood with little ears, long white hair.
	model = Node3D.new()
	model.top_level = true
	add_child(model)
	pivot = Node3D.new()
	pivot.position = Vector3(0, 0.8, 0)
	model.add_child(pivot)
	body = Node3D.new()
	body.position = Vector3(0, -0.8, 0)
	pivot.add_child(body)
	var white := _mat(Color(0.97, 0.96, 0.99), 0.7)
	var skin := _mat(Color(1.0, 0.88, 0.8), 0.6)
	var hood := _mat(Color(0.93, 0.92, 0.97), 0.85)
	var dark := _mat(Color(0.2, 0.22, 0.35), 0.4)
	var dress := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.18
	dm.bottom_radius = 0.42
	dm.height = 0.75
	dm.material = white
	dress.mesh = dm
	dress.position = Vector3(0, 0.55, 0)
	body.add_child(dress)
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.3
	hm.height = 0.58
	hm.material = skin
	head.mesh = hm
	head.position = Vector3(0, 1.17, 0)
	body.add_child(head)
	var hood_m := MeshInstance3D.new()
	var hd := SphereMesh.new()
	hd.radius = 0.36
	hd.height = 0.66
	hd.material = hood
	hood_m.mesh = hd
	hood_m.position = Vector3(0, 1.24, 0.07)
	hood_m.scale = Vector3(1, 1, 0.9)
	body.add_child(hood_m)
	for sx in [-1, 1]:
		var ear := MeshInstance3D.new()
		var em := PrismMesh.new()
		em.size = Vector3(0.18, 0.22, 0.1)
		em.material = hood
		ear.mesh = em
		ear.position = Vector3(0.2 * sx, 1.58, 0.05)
		ear.rotation.z = -0.35 * sx
		body.add_child(ear)
		var eye := MeshInstance3D.new()
		var ey := SphereMesh.new()
		ey.radius = 0.05
		ey.height = 0.1
		ey.material = dark
		eye.mesh = ey
		eye.position = Vector3(0.1 * sx, 1.17, -0.27)
		body.add_child(eye)
		var arm_root := Node3D.new()
		arm_root.position = Vector3(0.2 * sx, 0.85, 0)
		body.add_child(arm_root)
		var arm := MeshInstance3D.new()
		var am := CapsuleMesh.new()
		am.radius = 0.06
		am.height = 0.42
		am.material = white
		arm.mesh = am
		arm.position = Vector3(0, -0.18, 0)
		arm_root.add_child(arm)
		arms.append(arm_root)
		var foot_root := Node3D.new()
		foot_root.position = Vector3(0.11 * sx, 0.22, 0)
		body.add_child(foot_root)
		var foot := MeshInstance3D.new()
		var fm := CapsuleMesh.new()
		fm.radius = 0.07
		fm.height = 0.3
		fm.material = skin
		foot.mesh = fm
		foot.position = Vector3(0, -0.12, 0)
		foot_root.add_child(foot)
		feet.append(foot_root)
	# brown wings, shown while flying with the feather
	wings = Node3D.new()
	body.add_child(wings)
	var wm := _mat(Color("9a6a44"), 0.7)
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	for sx in [-1, 1]:
		var w := Node3D.new()
		w.position = Vector3(0.12 * sx, 1.05, 0.22)
		wings.add_child(w)
		for i in 5:
			var pm := QuadMesh.new()
			pm.size = Vector2(0.18, 0.75 - i * 0.08)
			var f := MeshInstance3D.new()
			f.mesh = pm
			f.material_override = wm
			f.position = Vector3(sx * (0.15 + i * 0.13), 0.05 - i * 0.04, 0)
			f.rotation.z = sx * (0.6 + i * 0.18)
			w.add_child(f)
	wings.visible = false
	var hair := MeshInstance3D.new()
	var hrm := CapsuleMesh.new()
	hrm.radius = 0.22
	hrm.height = 0.9
	hrm.material = white
	hair.mesh = hrm
	hair.position = Vector3(0, 0.95, 0.2)
	hair.rotation.x = 0.15
	body.add_child(hair)


func _animate(dt: float, mag: float) -> void:
	model.global_position = pos
	var fw := tangent(facing, up)
	model.global_basis = Basis.looking_at(fw, up)
	var sw := minf(1.0, mag / SPEED) * (1.0 if grounded else 0.0)
	feet[0].rotation.x = sin(walk) * 0.7 * sw
	feet[1].rotation.x = -sin(walk) * 0.7 * sw
	arms[0].rotation.x = -sin(walk) * 0.8 * sw
	arms[1].rotation.x = sin(walk) * 0.8 * sw
	pivot.position = Vector3(0, 0.8 + absf(sin(walk)) * 0.08 * sw, 0)
	pivot.rotation = Vector3.ZERO
	pivot.rotation.y = (1.0 - spin_t / 0.45) * TAU * 2.0 if spin_t > 0.0 else 0.0
	crouch_s += ((0.68 if crouch else 1.0) - crouch_s) * minf(1.0, dt * 18.0)
	sqv += (-sq * 200.0 - sqv * 24.0) * dt
	sq += sqv * dt
	var s := clampf(sq, -0.2, 0.2)
	pivot.scale = Vector3(1.0 - s * 0.45, crouch_s * (1.0 + s), 1.0 - s * 0.45)
	if flip_dir != 0 and not grounded:
		flip = minf(1.0, flip + dt / 0.75)
	var ang := 0.0
	if flip_dir != 0:
		ang = float(flip_dir) * TAU * (1.0 - pow(1.0 - flip, 2.0))
	elif long_j:
		ang = 0.75
	if pound != null:
		ang = TAU * pow(minf(1.0, pound.t / 0.26), 0.7)
	# model looks down -Z: a forward somersault turns around +X the negative way
	pivot.rotation.x = -ang
	if side_f != 0 and not grounded:
		side_a = minf(1.0, side_a + dt / 0.7)
		pivot.rotation.z = float(side_f) * TAU * (1.0 - pow(1.0 - side_a, 2.0))
	var az := 0.3
	if spin_t > 0.0:
		az = 1.3
	elif not grounded and not long_j and (jump_n == 2 or flip_dir != 0 or side_f != 0):
		az = 2.75
	if pound != null:
		az = 0.9
	if ledge != null:
		var u: float = minf(1.0, ledge.climb) if ledge.get("climb") != null else 0.0
		az = 2.95 - 1.6 * u
		feet[0].rotation.x = 0.25
		feet[1].rotation.x = -0.1
	arms[0].rotation.z = -az    # left arm (on -X) lifts outward
	arms[1].rotation.z = az
	wings.visible = fly_t > 0.0
	if wings.visible:
		var k := minf(1.0, fly_t / 4.0)
		var fl := sin(Time.get_ticks_msec() / 1000.0 * (3.0 if grounded else 11.0))
		wings.scale = Vector3.ONE * (0.35 + 0.65 * k)
		(wings.get_child(0) as Node3D).rotation.z = 0.35 + fl * 0.5
		(wings.get_child(1) as Node3D).rotation.z = -0.35 - fl * 0.5
	# soft red tint while hurt (no flashing)
	model.visible = true
