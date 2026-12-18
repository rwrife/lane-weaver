extends SceneTree

const RouteRules = preload("res://godot/core/route_rules.gd")
const Routes = preload("res://godot/presentation/route_presentation.gd")
const Synth = preload("res://godot/presentation/procedural_audio.gd")
const RouteAudio = preload("res://godot/presentation/route_audio.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _initialize() -> void:
	call_deferred("_run_tests")


func check_pass(stream: AudioStreamWAV, side: int) -> void:
	check(stream.stereo and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "passing traffic is a stereo one-shot")
	var data := stream.data
	var energy := Vector2.ZERO
	for i in range(0, data.size(), 4):
		energy.x += absi(data.decode_s16(i))
		energy.y += absi(data.decode_s16(i + 2))
	check(energy[side] > 1.5 * energy[1 - side] and energy[1 - side] > 0., "a pass favors the car's side")


func _run_tests() -> void:
	var first := Routes.for_route(RouteRules.Route.DESERT_CANYON)
	var second := Routes.for_route(RouteRules.Route.NEON_TUNNEL)
	var third := Routes.for_route(RouteRules.Route.COASTAL_METROPOLIS)
	check(first.sky != second.sky and second.sky != third.sky, "route palettes differ")
	var ambient := Synth.tone(first.ambientHz, 2.0, first.ambientNoise)
	check(ambient.data.size() == Synth.SAMPLE_RATE * 4 and ambient.loop_end == Synth.SAMPLE_RATE * 2, "ambient clip is a two-second loop")
	check(ambient.data.decode_s16(200) != 0, "ambient clip contains audio")
	var one_shot := Synth.sweep(0.32, 780.0, 150.0)
	check(one_shot.loop_mode == AudioStreamWAV.LOOP_DISABLED and one_shot.data.decode_s16(0) == 0, "effect is an enveloped one-shot")
	var player := RouteAudio.new()
	root.add_child(player)
	check(player.configure(RouteRules.Route.DESERT_CANYON, 0.6, 0.5, false), "configure audio")
	check(not player.engine.playing and not player.music.playing, "configuration leaves the title silent")
	player.start_ride(20.)
	var low_pitch := player.engine.pitch_scale
	player.update_engine(42., 0., .2)
	var cruise_pitch := player.engine.pitch_scale
	var cruise_gain := player.engine.volume_linear
	player.update_engine(42., 1., .2)
	check(player.engine.pitch_scale > cruise_pitch and player.engine.volume_linear > cruise_gain,
		"throttle raises revs and load at the same speed")
	player.update_engine(60., 0., .2)
	check(low_pitch < cruise_pitch and cruise_pitch < player.engine.pitch_scale, "pitch rises through 216 km/h")
	for side in range(2):
		check_pass(player.passes[side].stream, side)
	player.play_pass(-3.2, 12.)
	player.play_pass(1.6, 40.)
	check(player.passes[1].volume_linear > player.passes[0].volume_linear
		and player.passes[1].pitch_scale > player.passes[0].pitch_scale, "close, fast passes sound louder and shorter")
	player.play_lane_change()
	# Allow the audio mixer to process playback and release it before shutdown.
	await create_timer(0.25).timeout
	check(player.music.playing and player.engine.playing, "loop playback starts")
	player.set_volumes(0.6, 0.5, true)
	for source: AudioStreamPlayer in player.get_children():
		check(source.volume_linear == 0., "mute all includes each traffic voice")
	player.set_volumes(0.6, 0.5, false)
	check(is_equal_approx(player.effects.volume_linear, 0.275), "effect volume restored after mute")
	player.set_volumes(.6, 0., false)
	player.update_engine(60., 1., .2)
	player.play_pass(1.6, 40.)
	check(player.engine.volume_linear == 0. and player.passes[1].volume_linear == 0. and player.music.volume_linear > 0.,
		"revving and passing respect an independent zero effects level")
	player.crash()
	check(player.effects.volume_linear == 0. and not player.passes[1].playing, "impact respects effects level and cuts off passes")
	player.effects.stop()
	check(not player.music.playing and not player.engine.playing, "loop playback stops")
	await create_timer(0.25).timeout
	player.free()
	await process_frame
	if failures == 0:
		print("Godot route audio tests passed")
	quit(1 if failures else 0)
