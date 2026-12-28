class_name RideAudio
extends Node
## Speed and snow texture you can hear. Loops follow the physics directly.

@export var board: BoardBody

var _wind := _loop(preload("res://audio/wind.wav"))
var _glide := _loop(preload("res://audio/glide.wav"))
var _carve := _loop(preload("res://audio/carve.wav"))
var _rail := _loop(preload("res://audio/rail.wav"))
var _shots := {}


func _ready() -> void:
	for player: AudioStreamPlayer in [_wind, _glide, _carve, _rail]:
		add_child(player)
		player.play()
	for label: String in ["pop", "land", "clank", "tumble"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://audio/%s.wav" % label)
		p.max_polyphony = 3
		add_child(p)
		_shots[label] = p
	board.popped.connect(func(charge: float, _s: float) -> void: _hit("pop", lerpf(0.35, 0.9, charge), 1.0))
	board.landed.connect(_on_landed)
	board.grind_started.connect(func(_c: Rail.Contact) -> void: _hit("clank", 0.65, randf_range(0.95, 1.06)))
	board.bailed.connect(func(_r: String) -> void: _hit("tumble", 1.0, 1.0))


func _process(dt: float) -> void:
	var pace := clampf(board.speed() / 24.0, 0.0, 1.2)
	var on_snow := board.mode == BoardBody.Mode.GROUND
	var on_rail := board.mode == BoardBody.Mode.GRIND
	var bite := clampf(absf(board.side_force) / 14.0, 0.0, 1.2) if on_snow else 0.0
	_mix(_wind, pow(pace, 1.7) * (0.75 if on_snow else 1.0), 0.72 + pace * 0.55, dt, 5.0)
	_mix(_glide, pow(pace, 0.8) * 0.42 if on_snow else 0.0, 0.65 + pace * 0.6, dt, 24.0)
	_mix(_carve, bite * pow(pace, 0.7) * 0.85, 0.72 + pace * 0.35 + bite * 0.12, dt, 20.0)
	var slide := clampf(absf(board.rail_speed) / 14.0, 0.0, 1.0)
	_mix(_rail, 0.65 * slide if on_rail else 0.0, 0.75 + slide * 0.4, dt, 40.0)


func _on_landed(report: BoardBody.Landing) -> void:
	if report.air_time > 0.2:
		var hard := clampf(report.impact / 9.0, 0.15, 1.0)
		_hit("land", hard, lerpf(1.2, 0.85, hard))


func _mix(player: AudioStreamPlayer, volume: float, pitch: float, dt: float, rate: float) -> void:
	var now := lerpf(db_to_linear(player.volume_db), volume, 1.0 - exp(-rate * dt))
	player.volume_db = linear_to_db(maxf(now, 0.0001))
	player.pitch_scale = maxf(pitch, 0.1)


func _hit(label: String, volume: float, pitch: float) -> void:
	var p: AudioStreamPlayer = _shots[label]
	p.volume_db = linear_to_db(maxf(volume, 0.001))
	p.pitch_scale = pitch
	p.play()


static func _loop(stream: AudioStreamWAV) -> AudioStreamPlayer:
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -80.0
	return p
