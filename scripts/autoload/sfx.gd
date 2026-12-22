extends Node
## Small sound effects made in code, so there are no audio files to manage yet.
## Each sound is a short list of notes; swap in real recordings later by
## loading AudioStreams into `streams` instead.

const RATE := 22050
const SETTINGS_PATH := "user://settings.cfg"

var enabled := true
var streams: Dictionary = {}
var _players: Array = []

# name -> [[frequency Hz, length s, volume 0-1], ...] played one after another
const SOUNDS := {
	"click": [[660.0, 0.03, 0.25]],
	"good": [[660.0, 0.06, 0.35], [880.0, 0.09, 0.35]],
	"bad": [[330.0, 0.08, 0.35], [247.0, 0.12, 0.35]],
	"coin": [[988.0, 0.05, 0.3], [1319.0, 0.12, 0.3]],
	"recruit": [[523.0, 0.09, 0.4], [659.0, 0.09, 0.4], [784.0, 0.09, 0.4], [1047.0, 0.28, 0.45]],
	"unlock": [[392.0, 0.1, 0.4], [523.0, 0.1, 0.4], [659.0, 0.1, 0.4], [784.0, 0.1, 0.4], [1047.0, 0.35, 0.45]],
	"fail": [[392.0, 0.12, 0.35], [330.0, 0.12, 0.35], [262.0, 0.3, 0.35]],
	"page": [[0.0, 0.08, 0.15]],
}


func _ready() -> void:
	var file := ConfigFile.new()
	if file.load(SETTINGS_PATH) == OK:
		enabled = file.get_value("sound", "enabled", true)
	for name in SOUNDS:
		streams[name] = _make(SOUNDS[name])
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func set_enabled(on: bool) -> void:
	enabled = on
	var file := ConfigFile.new()
	file.set_value("sound", "enabled", on)
	file.save(SETTINGS_PATH)


func play(name: String) -> void:
	if not enabled or not streams.has(name) or DisplayServer.get_name() == "headless":
		return
	for p in _players:
		if not p.playing:
			p.stream = streams[name]
			p.play()
			return


func _make(notes: Array) -> AudioStreamWAV:
	## Square-ish tones with a quick fade, written as 16-bit mono samples.
	var data := PackedByteArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for n in notes:
		var freq := float(n[0])
		var count := int(float(n[1]) * RATE)
		for i in count:
			var t := float(i) / RATE
			var env := minf(1.0, i / 80.0) * pow(1.0 - float(i) / count, 1.5)
			var v: float
			if freq <= 0.0:
				v = rng.randf_range(-1.0, 1.0)
			else:
				v = 0.6 * sin(TAU * freq * t) + 0.4 * signf(sin(TAU * freq * t)) * 0.5
			var sample := int(clampf(v * env * float(n[2]), -1.0, 1.0) * 32767.0)
			data.append(sample & 0xff)
			data.append((sample >> 8) & 0xff)
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s
