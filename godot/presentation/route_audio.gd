extends Node

const Routes = preload("res://godot/presentation/route_presentation.gd")
const Synth = preload("res://godot/presentation/procedural_audio.gd")

var music := AudioStreamPlayer.new()
var engine := AudioStreamPlayer.new()
var effects := AudioStreamPlayer.new()
var music_volume := 0.65
var sfx_volume := 0.7
var muted := false
var running := false
var pass_sound: AudioStreamWAV
var lane_sound: AudioStreamWAV
var effect_gain := 1.0


func _init() -> void:
	add_child(music)
	add_child(engine)
	add_child(effects)


func configure(route: int, new_music_volume: float, new_sfx_volume: float, mute_all: bool) -> bool:
	if not is_inside_tree():
		push_error("Route audio must be in the scene tree before configuration")
		return false
	var definition := Routes.for_route(route)
	if definition.is_empty():
		return false
	music_volume = clampf(new_music_volume, 0.0, 1.0)
	sfx_volume = clampf(new_sfx_volume, 0.0, 1.0)
	muted = mute_all
	music.stream = Synth.tone(definition.ambientHz, 2.0, definition.ambientNoise)
	engine.stream = Synth.tone(72.0, 0.5, 0.22)
	pass_sound = Synth.sweep(0.32, 780.0, 150.0)
	lane_sound = Synth.sweep(0.09, 520.0, 360.0)
	_apply_volumes()
	music.play()
	engine.play()
	return true


func set_volumes(new_music_volume: float, new_sfx_volume: float, mute_all: bool) -> void:
	music_volume = clampf(new_music_volume, 0.0, 1.0)
	sfx_volume = clampf(new_sfx_volume, 0.0, 1.0)
	muted = mute_all
	_apply_volumes()


func set_engine_speed(speed: float, is_running: bool) -> void:
	running = is_running
	engine.pitch_scale = lerpf(0.82, 1.65, clampf((speed - 18.0) / 24.0, 0.0, 1.0))
	_apply_volumes()


func play_pass() -> void:
	if pass_sound == null:
		push_error("Route audio must be configured before playing effects")
		return
	effect_gain = 1.0
	effects.stream = pass_sound
	_apply_volumes()
	effects.play()


func play_lane_change() -> void:
	if lane_sound == null:
		push_error("Route audio must be configured before playing effects")
		return
	effect_gain = 0.55
	effects.stream = lane_sound
	_apply_volumes()
	effects.play()


func _apply_volumes() -> void:
	music.volume_linear = 0.0 if muted else music_volume
	engine.volume_linear = 0.0 if muted or not running else sfx_volume * 0.22
	effects.volume_linear = 0.0 if muted else sfx_volume * effect_gain
