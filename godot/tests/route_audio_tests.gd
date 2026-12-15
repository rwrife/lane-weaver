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
	player.set_engine_speed(42.0, true)
	check(is_equal_approx(player.music.volume_linear, 0.6) and player.engine.volume_linear > 0.0, "music and engine volumes")
	check(is_equal_approx(player.engine.pitch_scale, 1.65), "engine speed controls pitch")
	player.play_lane_change()
	# Allow the audio mixer to process playback and release it before shutdown.
	await create_timer(0.25).timeout
	check(player.music.playing and player.engine.playing, "loop playback starts")
	player.set_volumes(0.6, 0.5, true)
	check(player.music.volume_linear == 0.0 and player.engine.volume_linear == 0.0 and player.effects.volume_linear == 0.0, "mute all")
	player.set_volumes(0.6, 0.5, false)
	check(is_equal_approx(player.effects.volume_linear, 0.275), "effect volume restored after mute")
	player.set_engine_speed(18.0, false)
	check(player.engine.volume_linear == 0.0 and player.music.volume_linear > 0.0, "stopped engine is silent")
	player.music.stop()
	player.engine.stop()
	player.effects.stop()
	check(not player.music.playing and not player.engine.playing, "loop playback stops")
	await create_timer(0.25).timeout
	player.free()
	await process_frame
	if failures == 0:
		print("Godot route audio tests passed")
	quit(1 if failures else 0)
