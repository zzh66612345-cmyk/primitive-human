extends SceneTree
const SourceArt := preload("res://src/map/source_art.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func _check(condition: bool,message: String)->void:
	if condition:
		print("PASS ",message)
	else:
		failures+=1
		push_error("FAIL "+message)

func _run()->void:
	var library:=SourceArt.load_library()
	_check(library.size()==3,"all imported species loaded")
	if library.size()!=3:
		quit(1)
		return
	var crowns: Dictionary={}
	var woody: Array[StandardMaterial3D]=[]
	for kind in ["pine","oak"]:
		var by_name: Dictionary={}
		for mesh: ArrayMesh in library[kind]:
			var per_lod:=0
			for i in mesh.get_surface_count():
				var mat:=mesh.surface_get_material(i) as StandardMaterial3D
				if mat==null:
					continue
				if "_crown_" in mat.resource_name:
					per_lod+=1
					var expected := BaseMaterial3D.TRANSPARENCY_DISABLED if kind=="pine" else BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					_check(mat.transparency==expected,kind+" solid crown seasonal transparency policy")
					_check(mat.albedo_texture==null and mat.vertex_color_use_as_albedo,kind+" solid vertex-coloured crown without billboard texture")
					if by_name.has(mat.resource_name):
						_check(by_name[mat.resource_name]==mat,kind+" LOD shares "+mat.resource_name)
					else:
						by_name[mat.resource_name]=mat
				else:
					woody.append(mat)
			_check(per_lod==1,kind+" one solid crown surface per LOD")
		crowns[kind]=by_name.values()
	var wood_before: Array[Color]=[]
	for mat in woody:
		wood_before.append(mat.albedo_color)
	SourceArt.apply_climate(library,Color("#f1f2de"),0.0)
	for kind in crowns:
		for mat: StandardMaterial3D in crowns[kind]:
			_check(is_equal_approx(mat.albedo_color.a,1.0),kind+" summer opaque leaves")
	SourceArt.apply_climate(library,Color("#b0b4a5"),0.94)
	for mat: StandardMaterial3D in crowns["oak"]:
		_check(mat.albedo_color.a<0.5,"deciduous winter leaf loss")
	for mat: StandardMaterial3D in crowns["pine"]:
		_check(is_equal_approx(mat.albedo_color.a,1.0),"evergreen winter retention")
	for i in woody.size():
		_check(woody[i].albedo_color==wood_before[i],"wood unaffected by seasonal leaf tint")
	SourceArt.apply_climate(library,Color("#e7eed2"),0.3)
	for mat: StandardMaterial3D in crowns["oak"]:
		_check(is_equal_approx(mat.albedo_color.a,1.0),"spring regrowth")
	print("V011_CLIMATE_RESULT failures=",failures)
	quit(failures)
