extends Node

const Routes = preload("res://godot/presentation/route_presentation.gd")
const Synth = preload("res://godot/presentation/procedural_audio.gd")
const State = preload("res://godot/core/run_state.gd")
const Ride = preload("res://godot/art/audio/ride.ogg")
const Rampage = preload("res://godot/art/audio/rampage.ogg")
const Roar = preload("res://godot/art/audio/roar.ogg")
const Ignite = preload("res://godot/art/audio/ignite.ogg")
const Chime = preload("res://godot/art/audio/chime.ogg")
const Blast = preload("res://godot/art/audio/blast.ogg")
const Boom = preload("res://godot/art/audio/boom.ogg")
const Crunches: Array[AudioStream] = [
	preload("res://godot/art/audio/crunch0.ogg"), preload("res://godot/art/audio/crunch1.ogg")]
# Semitones above the root for each combo step, so a growing chain climbs a scale.
const COMBO_SCALE: Array[int] = [0, 3, 5, 7, 10, 12, 15, 17]
const VOICES := 8

var music := AudioStreamPlayer.new()
var score := AudioStreamSynchronized.new()
var intensity := 0.
var duck := 0.
var roar := AudioStreamPlayer.new()
var roar_gain := 0.
var shots: Array[AudioStreamPlayer] = []
var shot_gains: Array[float] = []
var next_shot := 0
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
	roar.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	var flame: AudioStreamOggVorbis = Roar
	flame.loop = true
	roar.stream = flame
	add_child(roar)
	for voice in range(VOICES):
		shots.append(AudioStreamPlayer.new())
		shot_gains.append(0.)
		add_child(shots[voice])
	add_child(effects)
	for player in passes:
		add_child(player)


func _ready() -> void:
	# Several blasts can land together, so catch their peaks instead of clipping.
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())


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
	for player: AudioStreamPlayer in passes + shots:
		player.stop()
	engine_load = 0.
	intensity = 0.
	duck = 0.
	update_boost(0.)
	update_music(0., 1, 0.)
	update_engine(speed, 0., 0.)
	music.play()
	engine.play()


func update_music(boost: float, multiplier: int, delta: float) -> void:
	# A combo brings the rampage layer up gradually; a boost brings it in at once.
	var target := maxf(boost, .65 * (multiplier - 1) / 7.)
	intensity = move_toward(intensity, target, delta * (4. if target > intensity else .8))
	score.set_sync_stream_volume(1, linear_to_db(maxf(.0001, 1.3 * intensity)))
	duck = move_toward(duck, 0., delta * 1.6)
	music.volume_linear = _music_level()


func update_engine(speed: float, throttle: float, delta: float) -> void:
	engine_load = move_toward(engine_load, throttle, delta * 8.)
	var pace := clampf(inverse_lerp(18., State.HIGH_LIMIT, speed), 0., 1.)
	engine.pitch_scale = lerpf(.82, 2.3, pace) + .09 * engine_load
	engine_gain = .21 + .09 * pace + .12 * engine_load
	engine.volume_linear = 0. if muted else sfx_volume * engine_gain


func update_boost(rush: float) -> void:
	roar_gain = .4 * rush
	roar.pitch_scale = .8 + .45 * rush
	roar.volume_linear = 0. if muted else sfx_volume * roar_gain
	if rush > 0. and not roar.playing:
		roar.play()
		_shot(Ignite, .75)
	elif rush == 0.:
		roar.stop()


func play_award(kind: StringName, multiplier: int) -> void:
	if kind != &"PASS" and kind != &"NEAR MISS":
		return
	var step := COMBO_SCALE[clampi(multiplier, 1, COMBO_SCALE.size()) - 1]
	_shot(Chime, .5 if kind == &"NEAR MISS" else .26, pow(2., step / 12.))


func play_wreck(tanker: bool) -> void:
	_shot(Crunches.pick_random(), .5, randf_range(.86, 1.14))
	if tanker:
		_shot(Blast, .85, randf_range(.92, 1.02))
	else:
		_shot(Boom, .55, randf_range(.88, 1.16))
	duck = 1. if tanker else maxf(duck, .55)


func _shot(stream: AudioStream, gain: float, pitch := 1.) -> void:
	# The oldest voice gives way, so a pile-up never stacks without limit.
	var voice := shots[next_shot]
	shot_gains[next_shot] = gain
	next_shot = (next_shot + 1) % VOICES
	voice.stream = stream
	voice.pitch_scale = pitch
	voice.volume_linear = 0. if muted else sfx_volume * gain
	voice.play()


func _music_level() -> float:
	return 0. if muted else music_volume * .6 * (1. - .6 * duck)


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
	update_boost(0.)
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
	music.volume_linear = _music_level()
	roar.volume_linear = 0. if muted else sfx_volume * roar_gain
	for voice in range(shots.size()):
		shots[voice].volume_linear = 0. if muted else sfx_volume * shot_gains[voice]
	engine.volume_linear = 0.0 if muted else sfx_volume * engine_gain
	effects.volume_linear = 0.0 if muted else sfx_volume * effect_gain
	for side in range(passes.size()):
		passes[side].volume_linear = 0. if muted else sfx_volume * pass_gains[side]
