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
				var mat: Material=mesh.surface_get_material(i)
				if mat==null:
					continue
				if "_crown_" in mat.resource_name:
					per_lod+=1
					_check(mat is ShaderMaterial,kind+" shared seasonal shader")
					if not mat is ShaderMaterial:
						continue
					_check("ALPHA_SCISSOR_THRESHOLD" in mat.shader.code,kind+" alpha-cutout depth policy")
					_check(mat.get_shader_parameter("leaf_surface")!=null,kind+" textured spatial foliage")
					if by_name.has(mat.resource_name):
						_check(by_name[mat.resource_name]==mat,kind+" LOD shares "+mat.resource_name)
					else:
						by_name[mat.resource_name]=mat
				else:
					_check(mat is StandardMaterial3D and mat.albedo_texture!=null,kind+" source-textured bark")
					if mat is StandardMaterial3D:
						woody.append(mat)
			_check(per_lod==1,kind+" one shared foliage surface per LOD")
		crowns[kind]=by_name.values()
	var wood_before: Array[Color]=[]
	for mat in woody:
		wood_before.append(mat.albedo_color)
	SourceArt.apply_climate(library,Color("#f1f2de"),0.0)
	for kind in crowns:
		for mat: ShaderMaterial in crowns[kind]:
			_check(is_equal_approx(float(mat.get_shader_parameter("retention")),1.0),kind+" summer opaque leaves")
			_check(float(mat.get_shader_parameter("snow_amount"))==0.0,kind+" summer snow free")
	SourceArt.apply_climate(library,Color("#b0b4a5"),0.94,0.74)
	for mat: ShaderMaterial in crowns["oak"]:
		_check(float(mat.get_shader_parameter("retention"))<0.5,"deciduous winter leaf loss")
	for mat: ShaderMaterial in crowns["pine"]:
		_check(is_equal_approx(float(mat.get_shader_parameter("retention")),1.0),"evergreen winter retention")
		_check(is_equal_approx(float(mat.get_shader_parameter("snow_amount")),0.74),"evergreen winter accumulation")
	for i in woody.size():
		_check(woody[i].albedo_color==wood_before[i],"wood unaffected by seasonal leaf tint")
	SourceArt.apply_climate(library,Color("#e7eed2"),0.0)
	for mat: ShaderMaterial in crowns["oak"]:
		_check(is_equal_approx(float(mat.get_shader_parameter("retention")),1.0),"spring regrowth")
	print("V011_CLIMATE_RESULT failures=",failures)
	quit(failures)
