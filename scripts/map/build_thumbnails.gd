extends SceneTree

const Catalog := preload("res://src/map/map_catalog.gd")
const World := preload("res://src/map/world_data.gd")
const Thumbnail := preload("res://src/map/map_thumbnail.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/terrain/v09/previews")
	for item in Catalog.MAPS:
		var world := World.new(Catalog.settings(item.id), item.seed)
		world.generate(func(_progress: float): pass)
		var image := Thumbnail.render(world)
		if image.save_png(Thumbnail.path_for(item.id)) != OK:
			quit(1)
			return
		print("生成地图缩略图 ", item.id, " · ", world.heights.size(), " 高程样点")
	quit()
