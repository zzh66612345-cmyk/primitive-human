extends Node

const MUSIC := &"Music"
const EFFECTS := &"SFX"

var _music: AudioStreamPlayer
var _ambience: Dictionary = {}
var _ambient_active := false
var _suspended := false
const AUDIO_ROOT := "res://assets/audio/v012/"
const AMBIENT_LEVELS := {"wind":-16.0,"brook":-22.0,"rain":-12.0}


func _ready() -> void:
	bus_index(MUSIC)
	bus_index(EFFECTS)
	_music = AudioStreamPlayer.new()
	_music.bus = MUSIC
	add_child(_music)

func bus_index(bus: StringName, parent_bus: StringName = &"Master") -> int:
	var index := AudioServer.get_bus_index(bus)
	if index != -1:
		return index
	index = AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_send(index, parent_bus)
	return index

func apply(values: Dictionary) -> void:
	_adjust(MUSIC, values.music_volume, values.muted)
	_adjust(EFFECTS, values.sfx_volume, values.muted)

func play_music(stream: AudioStream) -> void:
	_music.stream = stream
	if stream != null:
		_music.play()
	else:
		_music.stop()

func play_effect(stream: AudioStream, bus: StringName = EFFECTS) -> void:
	if stream == null:
		return
	bus_index(bus, EFFECTS)
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()

func _adjust(bus: StringName, level: int, muted: bool) -> void:
	var index := bus_index(bus)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(level / 100.0, 0.0001)))
	AudioServer.set_bus_mute(index, muted or level == 0)

func _loop_asset(name: String) -> AudioStream:
	var path := AUDIO_ROOT+name+".ogg"
	if not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStreamOggVorbis
	if stream != null:
		stream.loop = true
	return stream

func start_world_audio() -> void:
	if _ambient_active:
		return
	_ambient_active=true
	var score := _loop_asset("ancient_valley")
	if score != null:
		play_music(score)
		_music.volume_db=-6.0
		_music.stream_paused=_suspended
	for name in AMBIENT_LEVELS:
		var asset := _loop_asset(name)
		if asset==null:
			continue
		var player:=AudioStreamPlayer.new()
		player.bus=EFFECTS
		player.stream=asset
		player.volume_db=-60.0
		add_child(player)
		player.play()
		player.stream_paused=_suspended
		_ambience[name]=player

func update_world_audio(weather: int, river_distance: float) -> void:
	if not _ambient_active or _suspended:
		return
	var wet := weather in [2,5]
	var windy := weather in [1,3,5]
	var levels: Dictionary={"wind":(-13.0 if windy else -22.0),"rain":(-12.0 if wet else -60.0),"brook":lerpf(-19.0,-60.0,smoothstep(12.0,140.0,river_distance))}
	for name in _ambience:
		var player: AudioStreamPlayer=_ambience[name]
		player.volume_db=lerpf(player.volume_db,float(levels[name]),0.12)

func play_nature_cue(kind: String) -> void:
	if not _ambient_active or _suspended or kind=="fish":
		return
	var path:=AUDIO_ROOT+kind+".ogg"
	if ResourceLoader.exists(path):
		play_effect(load(path) as AudioStream)

func stop_world_audio() -> void:
	_ambient_active=false
	play_music(null)
	for player in _ambience.values():
		player.stop()
		player.queue_free()
	_ambience.clear()

func suspend_world_audio(value: bool) -> void:
	_suspended=value
	if is_instance_valid(_music):
		_music.stream_paused=value
	for player in _ambience.values():
		player.stream_paused=value
