extends RefCounted
## Les 3 fichiers de sauvegarde et les réglages (volumes), comme dans le jeu navigateur.
## Un fichier : {got: {jardin: [0, 1], ...}, green: ["jardin:0", ...], time: secondes, lives: 4}

const PATH := "user://alba_slots.json"
const SET_PATH := "user://alba_settings.json"
const TOTAL := 10          # 9 étoiles des galaxies + l'étoile de la Voie des Astres
const GREEN_N := 9

var slots: Array = [null, null, null]
var slot := 0
var cur: Dictionary = {}
var settings := {"m": 1.0, "s": 1.0}


static func blank() -> Dictionary:
	return {"got": {}, "green": [], "time": 0.0, "lives": 4}


static func _clean(v) -> Variant:
	if not (v is Dictionary) or not (v.get("got") is Dictionary):
		return null
	var o := blank()
	for g in v.got:
		var arr: Array = []
		if v.got[g] is Array:
			for x in v.got[g]:
				arr.append(int(x))
		o.got[String(g)] = arr
	if v.get("green") is Array:
		for x in v.green:
			o.green.append(String(x))
	o.time = float(v.get("time", 0.0))
	o.lives = int(v.get("lives", 4))
	if o.lives <= 0:
		o.lives = 4
	return o


func load_all() -> void:
	if FileAccess.file_exists(PATH):
		var f := FileAccess.open(PATH, FileAccess.READ)
		var v = JSON.parse_string(f.get_as_text())
		if v is Array:
			for i in 3:
				slots[i] = _clean(v[i]) if i < v.size() else null
	if FileAccess.file_exists(SET_PATH):
		var f := FileAccess.open(SET_PATH, FileAccess.READ)
		var v = JSON.parse_string(f.get_as_text())
		if v is Dictionary:
			settings.m = clampf(float(v.get("m", 1.0)), 0.0, 1.0)
			settings.s = clampf(float(v.get("s", 1.0)), 0.0, 1.0)


func write() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(slots))


func write_settings() -> void:
	var f := FileAccess.open(SET_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings))


## Opens a file; returns true when it is a new game.
func play(i: int) -> bool:
	slot = i
	var is_new: bool = slots[i] == null
	cur = blank() if is_new else (slots[i] as Dictionary).duplicate(true)
	return is_new


func persist() -> void:
	if cur.is_empty():
		return
	slots[slot] = cur.duplicate(true)
	write()


func copy(src: int, dst: int) -> void:
	slots[dst] = (slots[src] as Dictionary).duplicate(true) if slots[src] != null else null
	write()


func erase(i: int) -> void:
	slots[i] = null
	write()


func has(g: String, i: int) -> bool:
	return got_in(g).has(i)


func got_in(g: String) -> Array:
	return cur.got.get(g, [])


func add_star(g: String, i: int) -> bool:
	if has(g, i):
		return false
	if not cur.got.has(g):
		cur.got[g] = []
	cur.got[g].append(i)
	return true


func add_green(id: String) -> bool:
	if cur.green.has(id):
		return false
	cur.green.append(id)
	return true


static func stars_of(sv: Dictionary) -> int:
	var n := 0
	for g in sv.got:
		n += (sv.got[g] as Array).size()
	return n


func total_got() -> int:
	return stars_of(cur)


func green_got() -> int:
	return cur.green.size()


static func fmt_time(t: float) -> String:
	var s := int(t)
	return "%d:%02d" % [s / 60, s % 60]
