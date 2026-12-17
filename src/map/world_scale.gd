extends RefCounted
## One world unit = one metre. Tree size records are multiples of a 10 m reference.
const MALE_HEIGHT := 1.75
const FEMALE_HEIGHT := 1.62
const TREE_REFERENCE_HEIGHT := 10.0
const TREE_RANGES := [Vector2(1.5,3.0),Vector2(4.0,7.0),Vector2(8.0,12.0),Vector2(13.0,18.0)]
const TREE_CLASS_NAMES := ["幼树","小型成树","中型成树","大型老树"]
const TREE_THRESHOLDS := [0.15,0.45,0.90,1.0]
const ANIMAL_LENGTH := {"pig":1.60,"cow":2.55,"sheep":1.08,"wolf":1.42,"dog":0.80,"rabbit":0.40,"fish":0.45}
const HOUSE_SIZE := Vector3(4.0,3.0,5.0)
const HOUSE_EAVE := 2.2
const HOUSE_DOOR_HEIGHT := 1.9

static func tree_height(unit: float) -> float:
	var u := clampf(unit,0.0,0.999999)
	var lower := 0.0
	for i in TREE_THRESHOLDS.size():
		var upper: float = TREE_THRESHOLDS[i]
		if u < upper:
			var limits: Vector2 = TREE_RANGES[i]
			return lerpf(limits.x,limits.y,(u-lower)/(upper-lower))
		lower = upper
	return 18.0

static func tree_scale(unit: float) -> float:
	return tree_height(unit)/TREE_REFERENCE_HEIGHT

static func tree_class(height: float) -> int:
	if height < 3.5:
		return 0
	if height < 7.5:
		return 1
	if height < 12.5:
		return 2
	return 3

static func normalize_tree(mesh: ArrayMesh, kind: String) -> ArrayMesh:
	# Top above the original ground plane, not root-to-tip AABB length.
	var top := mesh.get_aabb().end.y
	var horizontal := 0.76 if kind=="oak" else 0.72
	var basis := Basis.from_scale(Vector3(horizontal,TREE_REFERENCE_HEIGHT/maxf(top,0.001),horizontal))
	var out := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(mesh,surface,Transform3D(basis,Vector3.ZERO))
		st.set_material(mesh.surface_get_material(surface))
		st.commit(out)
	return out

static func adult_scale(mesh: Mesh,height: float) -> float:
	return height/maxf(mesh.get_aabb().size.y,0.001)
