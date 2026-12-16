extends Resource

## Distances use metres. Choose a size that is a multiple of the chunk size.
@export var size_metres := 4000
@export var chunk_metres := 250
@export var sample_metres := 5
@export var mountain_height := 185.0
@export var hill_height := 32.0
@export var river_half_width := 18.0
@export var lake_radius := Vector2(166.0, 210.0)
@export var forest_density := 310
@export var ground_cover_density := 540

@export var profile_id := ""
@export var has_tributary := false
@export var canopy_bias := 0.0
@export var pine_fraction := 0.37
@export var temperature_offset := 0
@export var winter_days := 30

const GENERATOR_VERSION := 3

func valid() -> bool:
	return size_metres > 0 and chunk_metres > 0 and sample_metres == 5 and chunk_metres % 50 == 0 and size_metres % chunk_metres == 0 and chunk_metres % sample_metres == 0 and size_metres / sample_metres <= 2048
