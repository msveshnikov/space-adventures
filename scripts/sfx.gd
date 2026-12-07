extends Node
## Autoload "Sfx": one-shot sounds (pooled), 3D sounds, engine loops, music with crossfade.
## Effects: CC0 recordings (Kenney) cut and layered by tools/make_sfx.py (0.2.43); loops and music are procedural
## (blender/scripts/make_audio.py).

const DIR := "res://assets/audio/"
var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_cur := ""
var _music_tw: Tween
var _music_file := ""          # the variant playing now: music_flight or music_flight_2 ...
var _music_pos := 0.0
var _variants: Dictionary = {}  # "music_flight" -> ["music_flight", "music_flight_2"]
var engine: AudioStreamPlayer
var cruise: AudioStreamPlayer
var _last_play: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 14:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)
	_music_a = AudioStreamPlayer.new()
	_music_b = AudioStreamPlayer.new()
	add_child(_music_a)
	add_child(_music_b)
	engine = _loop_player("engine_loop")
	cruise = _loop_player("cruise_loop")


func stream(n: String) -> AudioStream:
	if _streams.has(n):
		return _streams[n]
	var s: AudioStream = null
	for ext in [".wav", ".ogg"]:
		if ResourceLoader.exists(DIR + n + ext):
			s = load(DIR + n + ext)
			break
	if s is AudioStreamWAV and n.ends_with("_loop"):
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = int(w.get_length() * w.mix_rate)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	_streams[n] = s
	return s


func _loop_player(n: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream(n)
	p.volume_db = -80
	add_child(p)
	return p


func _vol_db(base: float = 0.0) -> float:
	return base + linear_to_db(maxf(float(Game.settings.get("sfx", 0.8)), 0.0001))


func play(n: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(n, 0)) < 40:
		return
	_last_play[n] = now
	var s := stream(n)
	if s == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.volume_db = _vol_db(vol_db)
			p.pitch_scale = pitch
			p.play()
			return


## Positional one-shot in 3D: volume and pan approximated from distance to the listener.
func play_at(n: String, pos: Vector3, vol_db: float = 0.0, max_dist: float = 6000.0) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		play(n, vol_db)
		return
	var d := cam.global_position.distance_to(pos)
	if d > max_dist:
		return
	var att := -20.0 * log(1.0 + d / 400.0) / log(10.0)
	play(n, vol_db + att, randf_range(0.92, 1.08))


func set_engine(throttle: float, cruising: bool, active: bool) -> void:
	var v := float(Game.settings.get("sfx", 0.8))
	if not active or v <= 0.001:
		engine.volume_db = -80
		cruise.volume_db = -80
		return
	if not engine.playing:
		engine.play()
	if not cruise.playing:
		cruise.play()
	engine.volume_db = linear_to_db(v * (0.25 + 0.45 * throttle)) - 6
	engine.pitch_scale = 0.8 + 0.6 * throttle
	cruise.volume_db = linear_to_db(v * (0.6 if cruising else 0.0001)) - 4


## Music for a mood: "music_menu", "music_flight" or "music_combat". Each has a few tracks (music_flight.ogg,
## music_flight_2.ogg, ...); one is picked at random every time the mood starts, and again whenever the playing
## track comes round to its loop point, so a long flight changes tracks now and then.
func music(n: String) -> void:
	if n == _music_cur:
		return
	_music_cur = n
	_play_music(music_variants(n).pick_random())


func music_variants(n: String) -> Array:
	if not _variants.has(n):
		var vs := [n]
		var i := 2
		while ResourceLoader.exists(DIR + n + "_%d.ogg" % i):
			vs.append(n + "_%d" % i)
			i += 1
		_variants[n] = vs
	return _variants[n]


func music_file() -> String:
	return _music_file


func _process(_dt: float) -> void:
	if _music_cur == "" or not _music_a.playing:
		return
	var p := _music_a.get_playback_position()
	if p + 1.0 < _music_pos:   # the track looped: maybe go on with another one
		var f: String = music_variants(_music_cur).pick_random()
		if f != _music_file:
			_play_music(f)
			return
	_music_pos = p


func _play_music(n: String) -> void:
	_music_file = n
	_music_pos = 0.0
	var v := float(Game.settings.get("music", 0.6))
	var old := _music_a
	_music_a = _music_b
	_music_b = old
	_music_a.stream = stream(n)
	_music_a.volume_db = -60
	_music_a.play()
	# a new track within the 2 s of the last crossfade (Play pressed right on the title screen): kill that fade,
	# or its last step stopped the player that already holds the new track - and the game stayed silent
	if _music_tw and _music_tw.is_valid():
		_music_tw.kill()
	var tw := create_tween().set_parallel()
	_music_tw = tw
	tw.tween_property(_music_a, "volume_db", linear_to_db(maxf(v, 0.0001)) - 8, 2.0)
	tw.tween_property(_music_b, "volume_db", -60.0, 2.0)
	var fading := _music_b
	tw.chain().tween_callback(func():
		if fading != _music_a:
			fading.stop())


func refresh_volume() -> void:
	var v := float(Game.settings.get("music", 0.6))
	if _music_a.playing:
		_music_a.volume_db = linear_to_db(maxf(v, 0.0001)) - 8
