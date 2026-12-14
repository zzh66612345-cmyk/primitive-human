extends Node

const MUSIC := &"Music"
const EFFECTS := &"SFX"

var _music: AudioStreamPlayer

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
