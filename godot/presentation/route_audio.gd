extends Node

const Routes = preload("res://godot/presentation/route_presentation.gd")
const Synth = preload("res://godot/presentation/procedural_audio.gd")
const State = preload("res://godot/core/run_state.gd")
const Ride = preload("res://godot/art/audio/ride.ogg")
const Rampage = preload("res://godot/art/audio/rampage.ogg")

var music := AudioStreamPlayer.new()
var score := AudioStreamSynchronized.new()
var intensity := 0.
var engine := AudioStreamPlayer.new()
var effects := AudioStreamPlayer.new()
var passes: Array[AudioStreamPlayer] = [AudioStreamPlayer.new(), AudioStreamPlayer.new()]
var pass_gains: Array[float] = [1., 1.]
var music_volume := 0.65
var sfx_volume := 0.7
var muted := false
var engine_gain := 0.
var engine_load := 0.
var impact_sound: AudioStreamWAV
var lane_sound: AudioStreamWAV
var effect_gain := 1.0


func _init() -> void:
	# Web sample playback recreates the source at each loop, resetting the revs.
	engine.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	music.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	# Both layers share one clock, so the rampage part always enters in time.
	score.stream_count = 2
	for layer in range(2):
		var part: AudioStreamOggVorbis = [Ride, Rampage][layer]
		part.loop = true
		score.set_sync_stream(layer, part)
	music.stream = score
	add_child(music)
	add_child(engine)
	add_child(effects)
	for player in passes:
		add_child(player)


func configure(route: int, new_music_volume: float, new_sfx_volume: float, mute_all: bool) -> bool:
	if not is_inside_tree():
		push_error("Route audio must be in the scene tree before configuration")
		return false
	var definition := Routes.for_route(route)
	if definition.is_empty():
		return false
	engine.stream = Synth.motorcycle()
	passes[0].stream = Synth.car_pass(false)
	passes[1].stream = Synth.car_pass(true)
	impact_sound = Synth.impact()
	lane_sound = Synth.sweep(0.09, 520.0, 360.0)
	set_volumes(new_music_volume, new_sfx_volume, mute_all)
	return true


func set_volumes(new_music_volume: float, new_sfx_volume: float, mute_all: bool) -> void:
	music_volume = clampf(new_music_volume, 0.0, 1.0)
	sfx_volume = clampf(new_sfx_volume, 0.0, 1.0)
	muted = mute_all
	_apply_volumes()


func start_ride(speed: float) -> void:
	effects.stop()
	for player in passes:
		player.stop()
	engine_load = 0.
	intensity = 0.
	update_music(0., 1, 0.)
	update_engine(speed, 0., 0.)
	music.play()
	engine.play()


func update_music(boost: float, multiplier: int, delta: float) -> void:
	# A combo brings the rampage layer up gradually; a boost brings it in at once.
	var target := maxf(boost, .65 * (multiplier - 1) / 7.)
	intensity = move_toward(intensity, target, delta * (4. if target > intensity else .8))
	score.set_sync_stream_volume(1, linear_to_db(maxf(.0001, 1.3 * intensity)))


func update_engine(speed: float, throttle: float, delta: float) -> void:
	engine_load = move_toward(engine_load, throttle, delta * 8.)
	var pace := clampf(inverse_lerp(18., State.HIGH_LIMIT, speed), 0., 1.)
	engine.pitch_scale = lerpf(.82, 2.3, pace) + .09 * engine_load
	engine_gain = .21 + .09 * pace + .12 * engine_load
	engine.volume_linear = 0. if muted else sfx_volume * engine_gain


func play_pass(offset_x: float, closing_mps: float) -> void:
	var side := int(offset_x > 0.)
	var pace := clampf(closing_mps / 48., 0., 1.)
	var proximity := 1. - smoothstep(State.CITY_CONTACT, State.PASS_RANGE, absf(offset_x))
	pass_gains[side] = .55 + .27 * proximity + .18 * pace
	passes[side].pitch_scale = lerpf(.8, 1.45, pace)
	passes[side].volume_linear = 0. if muted else sfx_volume * pass_gains[side]
	passes[side].play()


func set_paused(paused: bool) -> void:
	for player: AudioStreamPlayer in get_children():
		player.stream_paused = paused


func crash() -> void:
	music.stop()
	engine.stop()
	for player in passes:
		player.stop()
	effects.stream = impact_sound
	effect_gain = 1.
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
	music.volume_linear = 0.0 if muted else music_volume * .6
	engine.volume_linear = 0.0 if muted else sfx_volume * engine_gain
	effects.volume_linear = 0.0 if muted else sfx_volume * effect_gain
	for side in range(passes.size()):
		passes[side].volume_linear = 0. if muted else sfx_volume * pass_gains[side]
