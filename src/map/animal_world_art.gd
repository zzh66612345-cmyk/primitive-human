extends RefCounted
## Convert the original reviewed GLB meshes into metric, age-specific instanced
## runtime meshes. Preserve UVs, source textures, normals and vertex-painted coats.
const Review:=preload("res://src/map/animal_review.gd")
const Scale:=preload("res://src/map/world_scale.gd")
const MOTION:=preload("res://src/map/shaders/animal_world.gdshader")
const AGE_SCALES:=[0.56,1.0,0.91]
const STRIDES:={"cow":0.95,"sheep":0.57,"pig":0.49,"wolf":0.85,"dog":0.66,"rabbit":0.43,"fish":0.26}
# The reviewed meshes all face +Z. These metric pivots are measured from their
# actual foot/leg profiles (ear and horn height is not leg length).
const LEG_TOP:={"cow":0.67,"sheep":0.40,"pig":0.31,"wolf":0.39,"dog":0.32,"rabbit":0.16,"fish":0.0}
const LEG_DIVIDER:={"cow":-0.32,"sheep":-0.13,"pig":-0.20,"wolf":0.06,"dog":-0.10,"rabbit":0.0,"fish":0.0}
const STANCE:=0.68

static func foot_cycle(phase:float,stride:float,lift:float)->Vector2:
	var t:=fposmod(phase,1.0)
	var span:=stride*STANCE
	if t<STANCE:return Vector2(lerpf(span*0.5,-span*0.5,t/STANCE),0)
	var u:float=(t-STANCE)/(1.0-STANCE)
	return Vector2(lerpf(-span*0.5,span*0.5,smoothstep(0,1,u)),sin(PI*u)*lift)

static func step_presentation(state:Dictionary,delta:float,stride:float)->float:
	var before:Vector3=state.position
	state.elapsed=minf(float(state.elapsed)+maxf(delta,0.0),float(state.duration))
	var alpha:=clampf(float(state.elapsed)/maxf(float(state.duration),0.001),0.0,1.0)
	state.position=(state.from as Vector3).lerp(state.target,alpha)
	state.heading=lerp_angle(float(state.from_heading),float(state.target_heading),alpha)
	var after:Vector3=state.position
	var distance:=Vector2(after.x-before.x,after.z-before.z).length()
	state.phase=fposmod(float(state.phase)+distance/maxf(stride*float(state.scale),0.02),1.0)
	var move:=1.0 if distance/maxf(delta,0.00001)>0.025 else 0.0
	state.weight=move_toward(float(state.weight),move,maxf(delta,0.0)*5.0)
	return distance

var meshes:Dictionary={}
var sources:Dictionary={}

func _source(kind:String,lod:int)->Array:
	var key:=kind+":"+str(lod)
	if sources.has(key):
		return sources[key]
	var source:=load(Review.path_for(kind,lod)) as PackedScene
	if source==null:
		push_error("Missing reviewed animal "+key)
		return []
	var model:=source.instantiate()
	var bounds:=Review.scene_bounds(model)
	var items:Array=[]
	_collect(model,Transform3D.IDENTITY,items)
	model.free()
	var result:=[bounds,items]
	sources[key]=result
	return result

func _collect(node:Node,parent:Transform3D,items:Array)->void:
	var t:=parent
	if node is Node3D:
		t=parent*node.transform
	if node is MeshInstance3D and node.mesh!=null:
		for surface in node.mesh.get_surface_count():
			items.append({"arrays":node.mesh.surface_get_arrays(surface),"material":node.get_active_material(surface),"transform":t})
	for child in node.get_children():
		_collect(child,t,items)

func _material(source:Material,kind:String,stage:int,height:float,length:float)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=MOTION
	m.set_shader_parameter("gait",2 if kind=="fish" else (1 if kind=="rabbit" else 0))
	m.set_shader_parameter("height_m",height)
	m.set_shader_parameter("length_m",length)
	m.set_shader_parameter("stride_m",STRIDES[kind])
	m.set_shader_parameter("leg_top",float(LEG_TOP[kind])*(0.90 if stage==0 else 1.0))
	m.set_shader_parameter("leg_divider",LEG_DIVIDER[kind])
	m.set_shader_parameter("age_stage",stage)
	if source is StandardMaterial3D:
		m.set_shader_parameter("base_color",source.albedo_color)
		m.set_shader_parameter("vertex_paint",source.vertex_color_use_as_albedo or kind=="pig")
		m.set_shader_parameter("roughness_factor",source.roughness)
		m.set_shader_parameter("metallic_factor",source.metallic)
		if source.albedo_texture!=null:
			m.set_shader_parameter("coat_tex",source.albedo_texture)
			m.set_shader_parameter("textured",true)
		if source.normal_enabled and source.normal_texture!=null:
			m.set_shader_parameter("coat_normal",source.normal_texture)
			m.set_shader_parameter("normal_mapped",true)
			m.set_shader_parameter("normal_strength",source.normal_scale)
		if source.roughness_texture!=null:
			m.set_shader_parameter("coat_roughness",source.roughness_texture)
			m.set_shader_parameter("roughness_mapped",true)
	return m

func _shape(p:Vector3,bounds:AABB,kind:String,stage:int)->Vector3:
	var local:=p-bounds.position
	local.x-=bounds.size.x*0.5
	local.z-=bounds.size.z*0.5
	var z:=local.z/maxf(bounds.size.z,0.001)
	var y:=local.y/maxf(bounds.size.y,0.001)
	var face:=smoothstep(0.10,0.41,z)
	if stage==0:
		# A wider head, narrower torso and slightly shorter legs. This is
		# a distinct age derivative, not simply a smaller adult.
		local.x*=lerpf(0.82,1.16,face)
		local.y*=lerpf(0.90,1.055,face)
	elif stage==2:
		# Leaner torso, lowered head/neck and greyer muzzle.
		local.x*=lerpf(0.88,0.97,face)
		local.y*=1.0-0.09*face*smoothstep(0.25,0.8,y)
	if kind=="fish":
		local.y-=bounds.size.y*0.52
	# Keep the original adult's world length; per-individual age scale is
	# applied once by the ecosystem, consistently with collision radii.
	return local*float(Scale.ANIMAL_LENGTH[kind])/maxf(bounds.size.z,0.001)

func mesh_for(kind:String,stage:int,lod:int)->ArrayMesh:
	var key:="%s:%d:%d"%[kind,stage,lod]
	if meshes.has(key):
		return meshes[key]
	var original:=_source(kind,lod)
	if original.is_empty():
		return null
	var bounds:AABB=original[0]
	var out:=ArrayMesh.new()
	var factor:=float(Scale.ANIMAL_LENGTH[kind])/maxf(bounds.size.z,0.001)
	for part:Dictionary in original[1]:
		var arrays:Array=part.arrays.duplicate(true)
		var transform:Transform3D=part.transform
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()
		var normal_basis:=transform.basis.inverse().transposed()
		for i in vertices.size():
			vertices[i]=_shape(transform*vertices[i],bounds,kind,stage)
			if i<normals.size():
				normals[i]=(normal_basis*normals[i]).normalized()
		arrays[Mesh.ARRAY_VERTEX]=vertices
		if not normals.is_empty():
			arrays[Mesh.ARRAY_NORMAL]=normals
		# Imported models have identity orientations; translation is baked.
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		out.surface_set_material(out.get_surface_count()-1,_material(part.material,kind,stage,bounds.size.y*factor,float(Scale.ANIMAL_LENGTH[kind])))
	meshes[key]=out
	return out

func clear()->void:
	meshes.clear()
	sources.clear()
