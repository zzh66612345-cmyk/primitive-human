extends RefCounted

const SIDE := 1536
const FLORA := preload("res://src/map/flora_instances.gd")
const QUALITY := preload("res://src/map/quality.gd")

## Rasterize irregular forest litter, canopy shading and trunk contact once.
## A single world-space texture shares the ground pass and spans all chunk seams.
static func bake(world: RefCounted, permitted: Callable) -> Image:
	var pixels := PackedByteArray()
	pixels.resize(SIDE * SIDE * 2)
	var pixels_per_metre: float = SIDE / (world.half * 2.0)
	var density: float = QUALITY.PROFILE.flora
	for chunk in world.populations:
		if not permitted.call():
			return null
		for kind in ["pine","oak"]:
			var plants: Array = chunk[kind]
			var count := ceili(plants.size() * density)
			for i in count:
				var index := FLORA.tree_index(i, plants.size(), count)
				var tree: Vector4 = plants[index]
				var angle := float(chunk[kind+"_look"][index].x)
				_stamp(pixels, Vector2(tree.x+world.half,tree.z+world.half)*pixels_per_metre, tree.w*pixels_per_metre, angle, kind == "pine")
	var image := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RG8, pixels)
	image.generate_mipmaps()
	return image

static func _stamp(pixels: PackedByteArray, centre: Vector2, scale_on_map: float, heading: float, pine: bool) -> void:
	var radius := maxf(2.0, scale_on_map * (4.4 if pine else 5.15))
	var reach := ceili(radius * 1.34)
	var origin := Vector2i(centre)
	var cs := cos(heading)
	var sn := sin(heading)
	for z in range(maxi(0,origin.y-reach),mini(SIDE,origin.y+reach+1)):
		for x in range(maxi(0,origin.x-reach),mini(SIDE,origin.x+reach+1)):
			var delta := Vector2(x+0.5,z+0.5)-centre
			var u := (delta.x*cs-delta.y*sn)/radius
			var v := (delta.x*sn+delta.y*cs)/radius
			var angular := atan2(v,u)
			var dist := Vector2(u*1.17,v*0.90).length()
			dist *= 1.04 + sin(angular*3.0+heading)*0.14 + cos(angular*5.0-heading)*0.11
			var litter := 1.0-smoothstep(0.15,1.04,dist)
			var contact := 1.0-smoothstep(0.05,0.69,dist)
			var at := (z*SIDE+x)*2
			pixels[at] = maxi(pixels[at],roundi(255.0*litter))
			pixels[at+1] = maxi(pixels[at+1],roundi(255.0*contact))
