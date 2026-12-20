extends RefCounted
## Short made-up sounds, used until a game has its own. audio/fire.ogg, for example, replaces "fire".

## name -> from and to in Hz, seconds, and how much hiss
const TONES := {
	game_start = [670.0, 84.0, 0.32, 0.37],
	game_solve = [185.0, 930.0, 0.41, 0.23],
	fire = [900.0, 300.0, 0.12, 0.25],
	hit = [300.0, 1200.0, 0.35, 0.1],
	block = [180.0, 90.0, 0.22, 0.35],
	mistake = [220.0, 70.0, 0.5, 0.2],
	absorb = [500.0, 1400.0, 0.25, 0.0],
	pick = [520.0, 620.0, 0.06, 0.0],
	beat = [220.0, 200.0, 0.06, 0.1],
	bar = [330.0, 300.0, 0.08, 0.1],
	win = [400.0, 1600.0, 0.6, 0.05],
}
const RATE := 22050

static var _made := {}


static func get_tone(name: String) -> AudioStreamWAV:
	if not _made.has(name) and TONES.has(name):
		var tone: Array = TONES[name]
		var count := int(RATE * tone[2])
		var data := PackedByteArray()
		data.resize(count * 2)
		var phase := 0.0
		for i in count:
			var done := float(i) / count
			phase += TAU * lerpf(tone[0], tone[1], done) / RATE
			var sample := lerpf(signf(sin(phase)) * 0.4 + sin(phase) * 0.6, randf_range(-1.0, 1.0), tone[3])
			data.encode_s16(i * 2, int(sample * pow(1.0 - done, 2.0) * 9000.0))
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = RATE
		stream.data = data
		_made[name] = stream
	return _made.get(name)
