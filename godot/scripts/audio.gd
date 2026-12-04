extends Node
## Musique et sons. Les musiques et les effets longs (jingle, clochettes, pièges) sont rendus depuis
## le moteur Web Audio du jeu navigateur dans audio/*.ogg. Les petits « bips » (sauts, tournoiement,
## menus) sont synthétisés ici, comme dans le navigateur, puis gardés en cache.

const SR := 22050

var music: Array = []       # two players, for crossfades
var mvol: Array = [0.0, 0.0]
var mtarget: Array = [0.0, 0.0]
var mrate: Array = [1.0, 1.0]
var active := 0
var cur := ""
var duck_v := 1.0
var duck_target := 1.0
var duck_rate := 3.0
var held := false
var pool: Array = []
var next_p := 0
var _cache := {}
var _streams := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		add_child(p)
		music.append(p)
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		pool.append(p)


func _stream(name: String) -> AudioStream:
	if not _streams.has(name):
		_streams[name] = load("res://audio/%s.ogg" % name)
	return _streams[name]


# ------------------------------------------------------------------ music
## Switches to a track: the old one fades out, the new one fades in from its beginning.
func track(name: String) -> void:
	if name == "" or (name == cur and not held):
		return
	cur = name
	held = false
	var s := _stream(name) as AudioStreamOggVorbis
	if s == null:
		return
	s.loop = true
	mtarget[active] = 0.0
	mrate[active] = 1.0 / 0.8
	active = 1 - active
	var p: AudioStreamPlayer = music[active]
	p.stream = s
	mvol[active] = 0.0
	mtarget[active] = 1.0
	mrate[active] = 1.0 / 1.2
	p.play()


func stop(sec := 0.6) -> void:
	for i in 2:
		mtarget[i] = 0.0
		mrate[i] = 1.0 / sec
	cur = ""


## Lowers the music (pause, cutscenes, jingles), or brings it back.
func duck(on: bool, sec := -1.0) -> void:
	duck_target = 0.0 if on else 1.0
	if sec <= 0.0:
		sec = 0.35 if on else 1.5
	duck_rate = 1.0 / sec


func _process(delta: float) -> void:
	duck_v = move_toward(duck_v, duck_target, delta * duck_rate)
	for i in 2:
		mvol[i] = move_toward(mvol[i], mtarget[i], delta * mrate[i])
		var p: AudioStreamPlayer = music[i]
		var v: float = mvol[i] * duck_v
		if v <= 0.001 and mtarget[i] <= 0.0:
			if p.playing:
				p.stop()
		else:
			p.volume_db = linear_to_db(maxf(v, 0.0001))


# ------------------------------------------------------------------ sounds
func _player() -> AudioStreamPlayer:
	var p: AudioStreamPlayer = pool[next_p]
	next_p = (next_p + 1) % pool.size()
	return p


## Plays one of the rendered effects (jingle, triumph, sparkle, clang, grind, fairy1..3).
func fx(name: String, gain := 1.0) -> void:
	var p := _player()
	p.stream = _stream(name)
	p.volume_db = linear_to_db(maxf(gain, 0.0001))
	p.play()


## Soft fairy chimes near a green star; k goes from 0 (far) to 1 (very close).
func fairy(k: float) -> void:
	fx("fairy%d" % randi_range(1, 3), (0.003 + 0.028 * k * k) / 0.031)


## Same as the browser's beep(): a tone that glides from f1 to f2 and fades out.
func beep(f1: float, f2: float, dur: float, type := "triangle", vol := 0.15, delay := 0.0) -> void:
	var key := "%d_%d_%d_%s_%d" % [int(f1), int(f2), int(dur * 1000), type, int(vol * 1000)]
	if not _cache.has(key):
		_cache[key] = _make(f1, f2, dur, type, vol)
	if delay > 0.0:
		get_tree().create_timer(delay, true).timeout.connect(func(): _play_wav(_cache[key]))
	else:
		_play_wav(_cache[key])


func _play_wav(w: AudioStreamWAV) -> void:
	var p := _player()
	p.stream = w
	p.volume_db = 0.0
	p.play()


func _make(f1: float, f2: float, dur: float, type: String, vol: float) -> AudioStreamWAV:
	var n := int(dur * SR)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var ratio := f2 / f1
	var gk := 0.001 / vol
	for i in n:
		var u := float(i) / n
		var f := f1 * pow(ratio, u)
		ph = fmod(ph + f / SR, 1.0)
		var s := 0.0
		match type:
			"sine":
				s = sin(ph * TAU)
			"square":
				s = 1.0 if ph < 0.5 else -1.0
			"sawtooth":
				s = 2.0 * ph - 1.0
			_:
				s = 4.0 * absf(ph - 0.5) - 1.0
		var g := vol * pow(gk, u)
		if i < 40:
			g *= i / 40.0
		data.encode_s16(i * 2, int(clampf(s * g, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = data
	return w
