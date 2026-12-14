extends Resource

## Distances use metres. Choose a size that is a multiple of the chunk size.
@export var size_metres := 2000
@export var chunk_metres := 250
@export var sample_metres := 5
@export var mountain_height := 185.0
@export var hill_height := 32.0
@export var river_half_width := 18.0
@export var lake_radius := Vector2(166.0, 210.0)
@export var forest_density := 310
@export var ground_cover_density := 238

const GENERATOR_VERSION := 1

func valid() -> bool:
	return size_metres > 0 and chunk_metres > 0 and sample_metres == 5 and chunk_metres % 50 == 0 and size_metres % chunk_metres == 0 and chunk_metres % sample_metres == 0 and size_metres / sample_metres <= 2048
