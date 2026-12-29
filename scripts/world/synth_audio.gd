class_name SynthAudio
extends RefCounted
## Временные звуки, посчитанные в коде, пока нет записанных.

const RATE := 22050


## Удар по металлу: сумма негармоничных затухающих тонов.
static func clang(base_frequency: float, decay: float, duration: float) -> AudioStreamWAV:
	var ratios := [1.0, 2.76, 5.4, 8.93]
	var samples := PackedFloat32Array()
	samples.resize(int(duration * RATE))
	for i in samples.size():
		var t := float(i) / RATE
		var value := randf_range(-1.0, 1.0) * exp(-t * 90.0) * 0.5
		for k in ratios.size():
			value += sin(TAU * base_frequency * ratios[k] * t) * exp(-t * decay * (1.0 + k)) * 0.35 / (k + 1)
		samples[i] = value
	return _to_wav(samples)


## Глухой шум: выдох мехов.
static func whoosh(duration: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(duration * RATE))
	var low := 0.0
	for i in samples.size():
		low = lerpf(low, randf_range(-1.0, 1.0), 0.08)
		samples[i] = low * sin(PI * i / samples.size()) * 1.6
	return _to_wav(samples)


## Шипение раскалённого металла в жидкости, стихает к концу.
static func hiss(duration: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(duration * RATE))
	var low := 0.0
	for i in samples.size():
		var noise := randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.25)
		samples[i] = (noise - low) * 0.35 * exp(-2.5 * i / samples.size())
	return _to_wav(samples)


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav
