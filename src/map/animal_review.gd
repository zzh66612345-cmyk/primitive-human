extends Node3D
## Isolated static art review. No replacement of simulated animals.
const KINDS := ["pig","cow","sheep","wolf","dog","rabbit","fish"]
const LABELS := ["野猪","原牛候选","野羊候选","狼候选","早期犬候选","野兔候选","河鱼"]
const TARGET := {"pig":1.81,"cow":1.85,"sheep":1.05,"wolf":0.84,"dog":0.55,"rabbit":0.48,"fish":0.55}
const ROOT := "res://assets/animals/review/"
var entries: Dictionary = {}
var stream: Node3D
var _elapsed := 0.0

static func scene_bounds(node: Node, parent := Transform3D.IDENTITY) -> AABB:
	var transform := parent
	if node is Node3D:
		transform = parent * node.transform
	var bounds := AABB()
	var valid := false
	if node is MeshInstance3D and node.mesh != null:
		bounds = transform * node.mesh.get_aabb()
		valid = true
	for child in node.get_children():
		var b := scene_bounds(child,transform)
		if b.size.length_squared() > 0.0000001:
			bounds = bounds.merge(b) if valid else b
			valid=true
	return bounds

static func path_for(kind: String,lod: int) -> String:
	return ROOT+"%s_lod%d.glb" % [kind,lod]

static func scale_for(kind: String,bounds: AABB) -> float:
	var size := maxf(bounds.size.x,bounds.size.z) if kind in ["fish","pig"] else bounds.size.y
	return float(TARGET[kind])/maxf(size,0.0001)

static func configure_meshes(node: Node,lod: int,kind: String) -> void:
	if node is MeshInstance3D and node.mesh!=null:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Restore the original boar preview's vertex-painted coat, mane and hooves.
		# Use overrides so shared imported resources remain unchanged.
		if kind=="pig":
			for i in node.mesh.get_surface_count():
				var source:=node.get_active_material(i) as StandardMaterial3D
				var colors: Variant=node.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]
				if source!=null and colors is PackedColorArray and not colors.is_empty():
					var material:=source.duplicate() as StandardMaterial3D
					material.vertex_color_use_as_albedo=true
					material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
					node.set_surface_override_material(i,material)
	for child in node.get_children():
		configure_meshes(child,lod,kind)

func open_review(world_stream: Node3D,anchor: Vector2) -> bool:
	stream=world_stream
	var world: RefCounted=stream.world
	var occupied: Array[Vector2]=[]
	for i in KINDS.size():
		var kind: String=KINDS[i]
		var p := Vector2.INF
		if kind=="fish":
			# The current water shader is opaque; display the review fish at the
			# water surface, not on dry land and not as a simulated fish.
			var nearest: Vector3=stream.ecosystem.nearest("fish",anchor)
			if nearest.is_finite():
				var origin:=Vector2(nearest.x,nearest.z)
				# Keep the static exhibit clear of the simulated fish school.
				for radius in [4.0,7.0,10.0,15.0,22.0,30.0,45.0]:
					for turn in 16:
						var angle:=float(turn)*TAU/16.0
						var q:=origin+Vector2(cos(angle),sin(angle))*float(radius)
						if absf(q.x)>world.half-5.0 or absf(q.y)>world.half-5.0:
							continue
						var water: Dictionary=world.water_info(q.x,q.y)
						if not water.wet or water.depth<0.5:
							continue
						var clear:=true
						for fish in stream.ecosystem.records["fish"]:
							var existing: Vector3=fish.position
							if q.distance_squared_to(Vector2(existing.x,existing.z))<16.0:
								clear=false
								break
						if clear:
							p=q
							break
					if p.is_finite():
						break
		else:
			var base_angle:=float(i)*TAU/6.0
			for radius in [6.0,9.0,12.0,16.0,22.0,30.0]:
				for turn in range(12):
					var angle: float=base_angle+float(turn)*TAU/12.0
					var candidate:=anchor+Vector2(cos(angle),sin(angle))*float(radius)
					if absf(candidate.x)>world.half-8.0 or absf(candidate.y)>world.half-8.0:
						continue
					if world.bank_distance(candidate.x,candidate.y)<4.0 or world.water_info(candidate.x,candidate.y).wet or world.normal_at(candidate.x,candidate.y).y<0.98:
						continue
					if not stream.ecosystem._space_clear(candidate,1.25,"",false):
						continue
					var free_spot:=true
					for other in occupied:
						if candidate.distance_squared_to(other)<9.0:
							free_spot=false
							break
					if free_spot:
						p=candidate
						break
				if p.is_finite():
					break
		if not p.is_finite():
			push_warning("Animal review has no suitable location: "+kind)
			return false
		var packed := load(path_for(kind,0)) as PackedScene
		if packed==null:
			return false
		var probe := packed.instantiate()
		var bounds:=scene_bounds(probe)
		probe.free()
		if bounds.size.length_squared()<0.0001:
			return false
		var actor:=Node3D.new()
		actor.name="Review_"+kind
		actor.position=Vector3(p.x,0,p.y)
		add_child(actor)
		var scale_factor:=scale_for(kind,bounds)
		entries[kind]={"actor":actor,"point":p,"bounds":bounds,"scale":scale_factor,"lod":-1,"model":null}
		occupied.append(p)
		_update_ground(kind)
	# Fish can be distant; only load actual visual nodes in viewing range.
	return entries.size()==KINDS.size()

func _update_ground(kind: String) -> void:
	var entry: Dictionary=entries[kind]
	var p: Vector2=entry.point
	var actor: Node3D=entry.actor
	if kind=="fish":
		var water: Dictionary=stream.world.water_info(p.x,p.y)
		actor.position.y=float(water.level)+0.03
	else:
		actor.position.y=stream.ground_at_rendered(p.x,p.y)

func _set_lod(kind: String,lod: int) -> bool:
	var entry: Dictionary=entries[kind]
	if entry.lod==lod:
		return true
	var previous: Node3D=entry.model
	if is_instance_valid(previous):
		previous.get_parent().remove_child(previous)
		previous.queue_free()
	entry.model=null
	entry.lod=-1
	if lod<0:
		return true
	var packed:=load(path_for(kind,lod)) as PackedScene
	if packed==null:
		return false
	var model:=packed.instantiate() as Node3D
	if model==null:
		return false
	# Outer pivot applies the same scale and base point to each source LOD.
	var pivot:=Node3D.new()
	var bounds: AABB=entry.bounds
	var factor: float=entry.scale
	var centre:=bounds.get_center()
	var lod_bounds:=scene_bounds(model)
	var base:=Vector3(centre.x,lod_bounds.position.y,centre.z)
	pivot.scale=Vector3.ONE*factor
	pivot.position=-base*factor
	pivot.add_child(model)
	configure_meshes(model,lod,kind)
	entry.actor.add_child(pivot)
	entry.model=pivot
	entry.lod=lod
	return true

func refresh(eye: Vector3,delta: float=1.0) -> void:
	_elapsed+=delta
	if _elapsed<0.20:
		return
	_elapsed=0.0
	var closest: String=""
	var closest_distance:=INF
	for kind: String in entries:
		_update_ground(kind)
		var actor: Node3D=entries[kind].actor
		var d:=eye.distance_to(actor.global_position)
		if d<closest_distance:
			closest_distance=d
			closest=kind
	for kind: String in entries:
		var entry: Dictionary=entries[kind]
		var actor: Node3D=entry.actor
		var d:=eye.distance_to(actor.global_position)
		var old: int=entry.lod
		var lod: int=-1
		if d<45.0 or (old>=0 and d<49.0):
			lod=2
			if d<16.0 or (old==1 and d<19.0):
				lod=1
			if kind==closest and (d<5.5 or (old==0 and d<7.0)):
				lod=0
		if not _set_lod(kind,lod):
			push_error("Animal review cannot load "+kind+" LOD"+str(lod))

func focus_point(kind: String) -> Vector2:
	return entries[kind].point if entries.has(kind) else Vector2.INF
