extends Node
## Plays the recordings in assets/sound (see CREDITS.md). Voices are shared, so a crowd cannot run away with them.

## name: [takes, volume in dB, ticks that must pass before it may play again, in ms]
const SOUNDS := {
	"nailer": [4, -3.0, 25], "scatter": [3, 1.0, 25], "taper": [4, 2.0, 25], "bellows": [3, -9.0, 60], "urn": [2, -2.0, 25],
	"boom": [3, 1.0, 25], "throw": [2, -8.0, 25],
	"flesh": [6, -2.0, 30], "stone": [5, -9.0, 35], "clink": [2, -6.0, 40], "grunt": [5, -5.0, 90], "death": [6, 0.0, 40], "fall": [2, -3.0, 40],
	"step": [6, -13.0, 20], "land": [2, -7.0, 40], "splash": [2, -6.0, 80],
	"reload_nailer": [1, -7.0, 0], "reload_scatter": [1, -7.0, 0], "reload_heavy": [1, -7.0, 0], "swap": [2, -9.0, 0],
	"pickup": [2, -5.0, 0], "wax": [1, -5.0, 0], "tap": [2, -8.0, 0], "bell": [1, -4.0, 0],
}
## Never cut something else short to be heard.
const MINOR := ["step", "stone", "land"]
const VOICES := 24
const HEARING := 1500.0
const MUSIC := {"menu": preload("res://assets/sound/music_menu.ogg"), "match": preload("res://assets/sound/music_match.ogg")}
const MUSIC_DB := {"menu": -8.0, "match": -8.0}
const JET := preload("res://assets/sound/jet.ogg")

var _bank := {}
var _last := {}
var _voices: Array[AudioStreamPlayer2D] = []
var _next := 0
var _ui: AudioStreamPlayer
var _music: AudioStreamPlayer
var _playing := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in SOUNDS:
		var takes := AudioStreamRandomizer.new()
		takes.random_pitch_semitones = 0.8
		takes.random_volume_offset_db = 1.5
		for i in SOUNDS[id][0]:
			# Gunshots are Ogg so they keep their full crack; everything else is short raw wav.
			var path := "res://assets/sound/%s_%d." % [id, i + 1]
			takes.add_stream(-1, load(path + ("ogg" if ResourceLoader.exists(path + "ogg") else "wav")))
		_bank[id] = takes
	for i in VOICES:
		_voices.append(voice())
		add_child(_voices[i])
	_ui = AudioStreamPlayer.new()
	_ui.max_polyphony = 3
	_ui.bus = &"UI"
	add_child(_ui)
	_music = _music_player()


## A player for sounds in the map: fades with distance and echoes in the crypt.
static func voice() -> AudioStreamPlayer2D:
	var v := AudioStreamPlayer2D.new()
	v.max_distance = HEARING
	v.attenuation = 1.4
	v.panning_strength = 0.8
	v.bus = &"World"
	return v


func play_at(sound: String, at: Vector2, extra_db := 0.0) -> void:
	var now := Time.get_ticks_msec()
	if now - _last.get(sound, -1000) < SOUNDS[sound][2] or not near(at):
		return
	var v := _voices[_next]
	for i in VOICES:
		var free := _voices[(_next + i) % VOICES]
		if not free.playing:
			v = free
			break
	if v.playing and sound in MINOR:
		return
	_last[sound] = now
	_next = (_voices.find(v) + 1) % VOICES
	v.stream = _bank[sound]
	v.position = at
	v.volume_db = SOUNDS[sound][1] + extra_db
	v.play()


func near(at: Vector2) -> bool:
	var camera := get_viewport().get_camera_2d()
	return camera == null or camera.get_screen_center_position().distance_to(at) < HEARING


func play_ui(sound: String) -> void:
	_ui.stream = _bank[sound]
	_ui.volume_db = SOUNDS[sound][1]
	_ui.play()


## Fades from one track to the other; asking again for the same one changes nothing.
func music(id: String) -> void:
	if id == _playing:
		return
	_playing = id
	var old := _music
	_music = _music_player()
	_music.stream = MUSIC[id]
	_music.volume_db = -40.0
	_music.play()
	var fade := create_tween().set_parallel()
	fade.tween_property(_music, "volume_db", MUSIC_DB[id], 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	fade.tween_property(old, "volume_db", -40.0, 1.2)
	fade.chain().tween_callback(old.queue_free)


func _music_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = &"Music"
	add_child(p)
	return p
