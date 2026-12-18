extends RefCounted

const SAMPLE_RATE := 22050


static func motorcycle() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(SAMPLE_RATE * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4701
	var intake := 0.
	for i in range(SAMPLE_RATE):
		# Whole cycles of firing and flutter keep the exhaust continuous at the loop seam.
		var t := TAU * i / SAMPLE_RATE
		var crank := 52. * t + .16 * sin(3. * t) + .06 * sin(13. * t)
		var firing := 2. * crank + .64 * sin(crank)
		var exhaust := sin(firing) + .5 * sin(2. * firing) + .28 * sin(crank)
		var pulse := pow(maxf(0., cos(firing)), 4.)
		intake = lerpf(intake, rng.randf_range(-1., 1.), .32)
		var rasp := .55 * sin(9. * crank) + intake * minf(1., 20. * absf(sin(.5 * t)))
		var sample := tanh(.85 * exhaust + pulse * rasp)
		data.encode_s16(i * 2, roundi(sample * 24000.))
	return _stream(data, SAMPLE_RATE, true)


static func car_pass(on_right: bool) -> AudioStreamWAV:
	var count := roundi(.48 * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 651 if on_right else 763
	var tire := 0.
	var wind := 0.
	var phase := 0.
	for i in range(count):
		var t := float(i) / (count - 1)
		# The car is just ahead at the crossing. Peak alongside, then recede behind the rider.
		var level := smoothstep(0., .2, t) * (1. - smoothstep(.2, 1., t))
		var drop := smoothstep(.05, .55, t)
		phase += TAU * lerpf(145. if on_right else 137., 82., drop) / SAMPLE_RATE
		tire = lerpf(tire, rng.randf_range(-1., 1.), lerpf(.55, .18, drop))
		wind = lerpf(wind, tire, .07)
		var motor := .21 * sin(phase) + .12 * sin(phase * 2.)
		var near := tanh(motor + 1.6 * wind + .65 * tire) * level * 24000.
		var far := near * (.68 - .44 * level)
		data.encode_s16(i * 4, roundi(far if on_right else near))
		data.encode_s16(i * 4 + 2, roundi(near if on_right else far))
	var stream := _stream(data, count, false)
	stream.stereo = true
	return stream


static func impact() -> AudioStreamWAV:
	var count := roundi(1.35 * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9134
	var rumble := 0.
	for i in range(count):
		var t := float(i) / SAMPLE_RATE
		var noise := rng.randf_range(-1.,1.)
		rumble = lerpf(rumble,noise,.076)
		var thump := sin(TAU * (41.*t + 5.*(1.-exp(-t*20.))))
		var sample := (thump*.31+rumble*1.22)*exp(-t*4.5)+noise*.38*exp(-t*21.)
		data.encode_s16(i*2,roundi(clampf(sample,-1.,1.)*25000.))
	return _stream(data,count,false)


static func tone(frequency: float, seconds: float, noise_mix: float) -> AudioStreamWAV:
	var count := roundi(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var phase := TAU * float(i) / SAMPLE_RATE
		var tone_sample := sin(phase * frequency) * 0.65 + sin(phase * frequency * 1.5) * 0.2
		var loop_phase := TAU * float(i) / count
		var noise := sin(loop_phase * 137.0) * sin(loop_phase * 7.0)
		var sample := clampf((tone_sample * (1.0 - noise_mix) + noise * noise_mix) * 0.18, -1.0, 1.0)
		data.encode_s16(i * 2, roundi(sample * 32767.0))
	return _stream(data, count, true)


static func sweep(seconds: float, start_hz: float, end_hz: float) -> AudioStreamWAV:
	var count := roundi(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var time := float(i) / SAMPLE_RATE
		var progress := float(i) / (count - 1)
		var phase := TAU * (start_hz * time + (end_hz - start_hz) * time * time / (2.0 * seconds))
		var sample := sin(phase) * sin(PI * progress) * 0.35
		data.encode_s16(i * 2, roundi(sample * 32767.0))
	return _stream(data, count, false)


static func _stream(data: PackedByteArray, count: int, looping: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = count
	return stream
