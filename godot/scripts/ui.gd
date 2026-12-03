extends CanvasLayer
## Les menus : écran titre (3 fichiers, copie, effacement), choix des étoiles d'un dôme,
## menu pause (Entrée / Start). Tout se joue à la souris, au clavier ou à la manette.

signal slot_chosen(i: int)
signal mission_chosen(g: String, i: int)
signal dome_closed
signal resume
signal to_hub
signal to_title
signal volume(kind: String, v: float)
signal talk_closed
signal talk_page(p: int)

const GALS := {
	"jardin": {"name": "Galaxie du Jardin", "missions": [
		["Le sentier des nuages", "Des îles flottantes au-dessus du vide jusqu'à la planète Dune."],
		["La lune Perchée", "Grimpe le jardin suspendu, puis attrape la petite lune."],
		["Le Grand Slime", "Traverse le pont renversé, puis affronte le Grand Slime qui garde la dernière étoile."]]},
	"givre": {"name": "Galaxie du Givre", "missions": [
		["Le pic de cristal", "Glace, plateforme mobile et pont glissant, puis la planète Givre."],
		["Le Caillou perdu", "L'escalier de glace mène au petit Caillou, gardé par des slimes."],
		["La Reine Taupe", "Traverse la forge, puis affronte la Reine Taupe sur son grand terrier glacé."]]},
	"fort": {"name": "La Forteresse", "missions": [
		["Les remparts", "Longe les remparts hérissés de pièges jusqu'au donjon flottant."],
		["La cour renversée", "Marche au plafond de la cour pour éviter les pièges, puis grimpe jusqu'à l'étoile."],
		["Le Chevalier d’Ombre", "Escalade la grande tour par ses corniches, puis affronte le Chevalier d'Ombre à son sommet."]]},
}

const Save := preload("res://scripts/save.gd")

var save                  # save.gd
var title: Control
var slots_box: VBoxContainer
var msg_box: HBoxContainer
var mode := {"m": "pick"}   # pick | copy {src} | confirm {what, i, src}
var dome: Control
var dome_title: Label
var dome_list: VBoxContainer
var dome_g := ""
var pause: Control
var p_info: Label
var p_hub: Button
var p_vol := {}
var talk: Control
var talk_name: Label
var talk_text: Label
var t_pages: Array = []
var t_p := 0
var t_i := 0.0
var t_speed := 38.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 5


# ------------------------------------------------------------------ styling
func _style(bg: Color, border: Color, radius := 14, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s


func _btn(text: String, tint := Color("2a2f5a"), size := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", _style(Color(tint, 0.85), Color(1, 1, 1, 0.15)))
	b.add_theme_stylebox_override("hover", _style(Color(tint.lightened(0.15), 0.95), Color(1, 1, 1, 0.5)))
	b.add_theme_stylebox_override("focus", _style(Color(tint.lightened(0.2), 0.95), Color("ffe27a")))
	b.add_theme_stylebox_override("pressed", _style(Color(tint.darkened(0.2), 0.95), Color("ffe27a")))
	b.add_theme_stylebox_override("disabled", _style(Color(0.15, 0.15, 0.22, 0.7), Color(1, 1, 1, 0.08)))
	b.add_theme_color_override("font_color", Color("f2efff"))
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.6, 0.7))
	return b


func _label(text: String, size := 22, col := Color("f2efff")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.16))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _panel(width: float) -> Array:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var pan := PanelContainer.new()
	pan.custom_minimum_size = Vector2(width, 0)
	pan.add_theme_stylebox_override("panel", _style(Color(0.07, 0.07, 0.18, 0.88), Color(0.7, 0.75, 1.0, 0.35), 20, 26))
	center.add_child(pan)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	pan.add_child(box)
	root.visible = false
	return [root, box]


func build(sv) -> void:
	save = sv
	# ---- title screen
	title = Control.new()
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(title)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.offset_left = -300
	col.offset_right = 300
	col.offset_top = -250
	col.offset_bottom = 250
	col.add_theme_constant_override("separation", 14)
	title.add_child(col)
	var t := _label("Alba Nebula", 64, Color("fff2c0"))
	col.add_child(t)
	col.add_child(_label("Choisis un fichier", 20, Color("c6c8ff")))
	slots_box = VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 10)
	col.add_child(slots_box)
	msg_box = HBoxContainer.new()
	msg_box.alignment = BoxContainer.ALIGNMENT_CENTER
	msg_box.add_theme_constant_override("separation", 10)
	col.add_child(msg_box)
	# ---- dome
	var d := _panel(620)
	dome = d[0]
	dome_title = _label("", 30, Color("fff2c0"))
	d[1].add_child(dome_title)
	dome_list = VBoxContainer.new()
	dome_list.add_theme_constant_override("separation", 10)
	d[1].add_child(dome_list)
	var back := _btn("Retour", Color("3a3f6a"), 20)
	back.pressed.connect(close_dome)
	d[1].add_child(back)
	# ---- pause
	var p := _panel(460)
	pause = p[0]
	p[1].add_child(_label("Pause", 34, Color("fff2c0")))
	p_info = _label("", 20, Color("c6c8ff"))
	p[1].add_child(p_info)
	var r := _btn("Reprendre")
	r.name = "resume"
	r.pressed.connect(func(): resume.emit())
	p[1].add_child(r)
	p_hub = _btn("Retour sur le Comet", Color("1f5a9a"))
	p_hub.pressed.connect(func(): to_hub.emit())
	p[1].add_child(p_hub)
	for kind in ["m", "s"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lab := _label("", 20)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var minus := _btn("−", Color("2a2f5a"), 22)
		var plus := _btn("+", Color("2a2f5a"), 22)
		minus.custom_minimum_size = Vector2(52, 0)
		plus.custom_minimum_size = Vector2(52, 0)
		minus.pressed.connect(func(): _vol(kind, -0.1))
		plus.pressed.connect(func(): _vol(kind, 0.1))
		row.add_child(minus)
		row.add_child(lab)
		row.add_child(plus)
		p[1].add_child(row)
		p_vol[kind] = lab
	var ti := _btn("Menu principal", Color("9a2a4a"))
	ti.pressed.connect(func(): to_title.emit())
	p[1].add_child(ti)
	_vol_text()
	# ---- dialogue box at the bottom of the screen
	talk = Control.new()
	talk.set_anchors_preset(Control.PRESET_FULL_RECT)
	talk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(talk)
	var tp := PanelContainer.new()
	tp.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tp.offset_left = -420
	tp.offset_right = 420
	tp.offset_top = -210
	tp.offset_bottom = -30
	tp.add_theme_stylebox_override("panel", _style(Color(0.07, 0.07, 0.18, 0.9), Color(0.7, 0.75, 1.0, 0.4), 20, 24))
	talk.add_child(tp)
	var tb := VBoxContainer.new()
	tp.add_child(tb)
	talk_name = _label("Lyra", 22, Color("ffe27a"))
	talk_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tb.add_child(talk_name)
	talk_text = Label.new()
	talk_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	talk_text.custom_minimum_size = Vector2(780, 100)
	talk_text.add_theme_font_size_override("font_size", 22)
	talk_text.add_theme_color_override("font_color", Color("f2efff"))
	tb.add_child(talk_text)
	talk.visible = false


# ------------------------------------------------------------------ dialogue
func open_talk(pages: Array, who := "Lyra", speed := 38.0) -> void:
	t_pages = pages
	t_p = 0
	t_speed = speed
	talk_name.text = who
	talk.visible = true
	_show_page()


func _show_page() -> void:
	t_i = 0.0
	talk_text.text = String(t_pages[t_p])
	talk_text.visible_characters = 0
	talk_page.emit(t_p)


func close_talk() -> void:
	if not talk.visible:
		return
	talk.visible = false
	talk_closed.emit()


func _advance() -> void:
	if t_i < talk_text.text.length():
		t_i = talk_text.text.length()
		talk_text.visible_characters = -1
		return
	t_p += 1
	if t_p >= t_pages.size():
		close_talk()
	else:
		_show_page()


func _process(delta: float) -> void:
	if talk and talk.visible and not get_tree().paused:
		t_i = minf(talk_text.text.length(), t_i + delta * t_speed)
		talk_text.visible_characters = int(t_i)


# ------------------------------------------------------------------ title
func show_title(on: bool) -> void:
	title.visible = on
	if on:
		mode = {"m": "pick"}
		_render_slots()


func _render_slots() -> void:
	for c in slots_box.get_children():
		c.queue_free()
	for c in msg_box.get_children():
		c.queue_free()
	var first: Button = null
	for i in 3:
		var sv = save.slots[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var info := "Nouvelle partie"
		if sv != null:
			info = "★ %d / %d   ·   %s" % [Save.stars_of(sv), Save.TOTAL, Save.fmt_time(sv.time)]
		var tint := Color("2a2f5a")
		if mode.m == "copy":
			tint = Color("6a5a1a") if i == mode.src else Color("1f5a9a")
		var m := _btn("Fichier %d      %s" % [i + 1, info], tint, 22)
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m.custom_minimum_size = Vector2(0, 58)
		m.pressed.connect(_slot_click.bind(i))
		if mode.m == "confirm":
			m.disabled = true
		row.add_child(m)
		if sv != null and mode.m == "pick":
			var cp := _btn("Copier", Color("2a2f5a"), 18)
			cp.pressed.connect(_set_mode.bind({"m": "copy", "src": i}))
			var er := _btn("Effacer", Color("9a2a4a"), 18)
			er.pressed.connect(_set_mode.bind({"m": "confirm", "what": "del", "i": i}))
			row.add_child(cp)
			row.add_child(er)
		slots_box.add_child(row)
		if first == null and not m.disabled:
			first = m
	if mode.m == "copy":
		msg_box.add_child(_label("Copier le fichier %d vers quel fichier ?" % (mode.src + 1), 20))
		var c := _btn("Annuler", Color("3a3f6a"), 18)
		c.pressed.connect(_set_mode.bind({"m": "pick"}))
		msg_box.add_child(c)
	elif mode.m == "confirm":
		var txt := "Effacer le fichier %d ? Cette action est définitive." % (mode.i + 1)
		if mode.what == "copy":
			txt = "Remplacer le fichier %d par une copie du fichier %d ?" % [mode.i + 1, mode.src + 1]
		var box := VBoxContainer.new()
		box.add_child(_label(txt, 20))
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 10)
		var ok := _btn("Oui, effacer" if mode.what == "del" else "Oui, remplacer", Color("9a2a4a"), 18)
		ok.pressed.connect(_confirm)
		var no := _btn("Annuler", Color("3a3f6a"), 18)
		no.pressed.connect(_set_mode.bind({"m": "pick"}))
		h.add_child(ok)
		h.add_child(no)
		box.add_child(h)
		msg_box.add_child(box)
		first = no
	if first:
		first.call_deferred("grab_focus")


func _set_mode(m: Dictionary) -> void:
	mode = m
	_render_slots()


func _pick_mission(g: String, i: int) -> void:
	dome.visible = false
	mission_chosen.emit(g, i)


static func _wrap(text: String, n: int) -> String:
	var out := ""
	var line := ""
	for w in text.split(" "):
		if line.length() + w.length() + 1 > n and line != "":
			out += line + "\n"
			line = w
		else:
			line = w if line == "" else line + " " + w
	return out + line


func _slot_click(i: int) -> void:
	if mode.m == "copy":
		if i == mode.src:
			mode = {"m": "pick"}
		elif save.slots[i] != null:
			mode = {"m": "confirm", "what": "copy", "src": mode.src, "i": i}
		else:
			save.copy(mode.src, i)
			mode = {"m": "pick"}
		_render_slots()
		return
	if mode.m == "confirm":
		return
	slot_chosen.emit(i)


func _confirm() -> void:
	if mode.what == "del":
		save.erase(mode.i)
	else:
		save.copy(mode.src, mode.i)
	mode = {"m": "pick"}
	_render_slots()


# ------------------------------------------------------------------ dome
func open_dome(g: String) -> void:
	dome_g = g
	var G: Dictionary = GALS[g]
	dome_title.text = G.name
	for c in dome_list.get_children():
		c.queue_free()
	var first: Button = null
	for i in 3:
		var M: Array = G.missions[i]
		var got: bool = save.has(g, i)
		var locked: bool = i > 0 and not save.has(g, i - 1)
		var mark := "☆"
		if got:
			mark = "★"
		var text := "%s  Étoile %d · %s\n%s" % [mark, i + 1, "???" if locked else M[0], ("Récupère d'abord l'étoile %d." % i) if locked else _wrap(M[1], 58)]
		var tint := Color("2a2f5a")
		if got:
			tint = Color("4a2a7a") if i == 2 else Color("5a4a1a")
		var b := _btn(text, tint, 19)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(560, 0)
		b.disabled = locked
		b.pressed.connect(_pick_mission.bind(g, i))
		dome_list.add_child(b)
		if first == null and not locked:
			first = b
	dome.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if first:
		first.call_deferred("grab_focus")


func close_dome() -> void:
	if not dome.visible:
		return
	dome.visible = false
	dome_closed.emit()


# ------------------------------------------------------------------ pause
func open_pause(in_hub: bool) -> void:
	p_info.text = "★ %d   ·   ✦ %d / %d   ·   %s" % [save.total_got(), save.green_got(), Save.GREEN_N, Save.fmt_time(save.cur.time)]
	p_hub.visible = not in_hub
	pause.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause.find_child("resume", true, false).call_deferred("grab_focus")


func close_pause() -> void:
	pause.visible = false


func _vol(kind: String, d: float) -> void:
	save.settings[kind] = clampf(snappedf(save.settings[kind] + d, 0.1), 0.0, 1.0)
	save.write_settings()
	_vol_text()
	volume.emit(kind, save.settings[kind])


func _vol_text() -> void:
	if save == null:
		return
	p_vol.m.text = "Musique  %d %%" % int(round(save.settings.m * 100))
	p_vol.s.text = "Effets  %d %%" % int(round(save.settings.s * 100))


func _unhandled_input(event: InputEvent) -> void:
	if talk.visible and not pause.visible and (event.is_action_pressed("jump") or event.is_action_pressed("ui_accept") or event.is_action_pressed("spin")):
		_advance()
		get_viewport().set_input_as_handled()
		return
	if dome.visible and event.is_action_pressed("ui_cancel"):
		close_dome()
		get_viewport().set_input_as_handled()
	elif pause.visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		resume.emit()
		get_viewport().set_input_as_handled()
