class_name AudioManager
extends Node

## 輕量程序化音效管理器（使用 AudioStreamWAV 即時合成，無需外部音檔、跨平台相容 iOS）

const SAMPLE_RATE: int = 22050

var is_muted: bool = false
var _ambient_player: AudioStreamPlayer = null
var _sfx_cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_sfx_cache()
	_start_ambient()


func toggle_mute() -> bool:
	is_muted = not is_muted
	if is_instance_valid(_ambient_player):
		_ambient_player.stream_paused = is_muted
	return is_muted


func _build_sfx_cache() -> void:
	_sfx_cache["cast_fire"] = _make_noise_sweep(0.22, 260.0, 90.0, 0.28)
	_sfx_cache["cast_ice"] = _make_tone(0.18, 920.0, 1280.0, 0.16, "triangle")
	_sfx_cache["cast_water"] = _make_tone(0.20, 420.0, 290.0, 0.18, "sine")
	_sfx_cache["cast_earth"] = _make_tone(0.22, 130.0, 68.0, 0.30, "triangle")
	_sfx_cache["cast_thunder"] = _make_noise_sweep(0.16, 1200.0, 240.0, 0.26)
	_sfx_cache["cast_wind"] = _make_noise_sweep(0.28, 520.0, 780.0, 0.18)
	_sfx_cache["cast_poison"] = _make_tone(0.24, 300.0, 190.0, 0.20, "sine")
	_sfx_cache["cast_dark"] = _make_tone(0.32, 170.0, 75.0, 0.26, "sine")
	_sfx_cache["cast_light"] = _make_tone(0.20, 1100.0, 1650.0, 0.20, "sine")
	_sfx_cache["kill"] = _make_tone(0.22, 340.0, 680.0, 0.22, "triangle")
	_sfx_cache["bt_enter"] = _make_tone(0.24, 460.0, 210.0, 0.20, "sine")
	_sfx_cache["bt_exit"] = _make_tone(0.18, 280.0, 560.0, 0.20, "triangle")
	_sfx_cache["boss"] = _make_tone(0.55, 110.0, 52.0, 0.32, "sawtooth")


func _start_ambient() -> void:
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.stream = _make_ambient_drone(2.0)
	_ambient_player.volume_db = -14.0
	add_child(_ambient_player)
	_ambient_player.play()


func play_sfx(key: String, volume_db: float = -6.0) -> void:
	if is_muted or not _sfx_cache.has(key):
		return
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.stream = _sfx_cache[key] as AudioStreamWAV
	p.volume_db = volume_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func play_element_cast(elem_type: ElementData.ElementType) -> void:
	match elem_type:
		ElementData.ElementType.FIRE: play_sfx("cast_fire", -7.0)
		ElementData.ElementType.ICE: play_sfx("cast_ice", -8.0)
		ElementData.ElementType.WATER: play_sfx("cast_water", -9.0)
		ElementData.ElementType.EARTH: play_sfx("cast_earth", -6.0)
		ElementData.ElementType.THUNDER: play_sfx("cast_thunder", -7.0)
		ElementData.ElementType.WIND: play_sfx("cast_wind", -9.0)
		ElementData.ElementType.POISON: play_sfx("cast_poison", -8.0)
		ElementData.ElementType.DARK: play_sfx("cast_dark", -7.0)
		ElementData.ElementType.LIGHT: play_sfx("cast_light", -6.0)


func _make_tone(dur: float, f_start: float, f_end: float, amp: float, wave: String) -> AudioStreamWAV:
	var count: int = int(dur * SAMPLE_RATE)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(count - 1, 1))
		var freq: float = lerpf(f_start, f_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = sin(t * PI) * (1.0 - t * 0.45)
		var s: float = 0.0
		if wave == "triangle":
			s = asin(sin(phase)) * (2.0 / PI)
		elif wave == "sawtooth":
			s = fmod(phase / PI, 2.0) - 1.0
		else:
			s = sin(phase)
		var v: int = clampi(int(s * env * amp * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, v)
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = data
	return stream


func _make_noise_sweep(dur: float, _f1: float, _f2: float, amp: float) -> AudioStreamWAV:
	var count: int = int(dur * SAMPLE_RATE)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var lp: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(count - 1, 1))
		var env: float = (1.0 - t) * minf(t * 14.0, 1.0)
		var raw: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.25)
		var v: int = clampi(int(lp * env * amp * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, v)
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = data
	return stream


func _make_ambient_drone(dur: float) -> AudioStreamWAV:
	var count: int = int(dur * SAMPLE_RATE)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var s: float = sin(TAU * 55.0 * dur * t) * 0.5 + sin(TAU * 82.5 * dur * t) * 0.3
		var v: int = clampi(int(s * 0.14 * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, v)
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = count
	stream.data = data
	return stream
