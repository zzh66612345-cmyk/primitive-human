extends RefCounted
## Local metric navigation around the settlement. Static terrain is cached; moving
## bodies and reserved seats are added to each query, never to world generation.
const CELL := 0.55
const RADIUS := 12.0
const FIRE_CLEARANCE := 1.25
const BODY_GAP := 0.84
const HALF_CELLS := 23
var world:RefCounted
var anchor:Vector2
var grid:=AStarGrid2D.new()
var solids:Array[Vector3]=[]
var seats:Array[Vector2]=[]
var base_blocked:Dictionary={}
var transient:Array[Vector2i]=[]

func configure(data:RefCounted,centre:Vector2,obstacles:Array,positions:Array[Vector2])->void:
	world=data
	anchor=centre
	seats=positions
	solids.clear()
	for o:Vector3 in obstacles:
		if centre.distance_to(Vector2(o.x,o.y))<RADIUS+o.z+2.0:
			solids.append(o)
	grid.region=Rect2i(-HALF_CELLS,-HALF_CELLS,2*HALF_CELLS+1,2*HALF_CELLS+1)
	grid.cell_size=Vector2.ONE*CELL
	grid.offset=anchor
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for z in range(-HALF_CELLS,HALF_CELLS+1):
		for x in range(-HALF_CELLS,HALF_CELLS+1):
			var id:=Vector2i(x,z)
			if not terrain_clear(grid.get_point_position(id),0.43):
				grid.set_point_solid(id,true)
				base_blocked[id]=true

func terrain_clear(p:Vector2,radius:=0.35)->bool:
	if p.distance_to(anchor)>RADIUS or p.distance_to(anchor)<FIRE_CLEARANCE:
		return false
	if world.water_info(p.x,p.y).wet or world.normal_at(p.x,p.y).y<0.90:
		return false
	for o in solids:
		if p.distance_squared_to(Vector2(o.x,o.y))<pow(o.z+radius,2):
			return false
	return true

func seat_clear(p:Vector2,allowed:int,depart:int,radius:=0.34)->bool:
	for s in [0,2,4]:
		if s==allowed or s==depart or s>=seats.size():
			continue
		var radial:Vector2=(seats[s]-anchor).normalized()
		var tangent:=Vector2(-radial.y,radial.x)
		var closest:=Geometry2D.get_closest_point_to_segment(p,seats[s]-tangent*0.36,seats[s]+tangent*0.36)
		if p.distance_squared_to(closest)<pow(0.22+radius,2):
			return false
	return true

func clear(p:Vector2,others:Array[Vector2],allowed:=-1,depart:=-1)->bool:
	if not terrain_clear(p) or not seat_clear(p,allowed,depart):
		return false
	for other in others:
		if p.distance_squared_to(other)<BODY_GAP*BODY_GAP:
			return false
	return true

func segment_clear(a:Vector2,b:Vector2,others:Array[Vector2],allowed:=-1,depart:=-1)->bool:
	var count:=maxi(1,ceili(a.distance_to(b)/0.18))
	for n in range(1,count+1):
		if not clear(a.lerp(b,float(n)/count),others,allowed,depart):
			return false
	return true

func _mark_disc(p:Vector2,r:float)->void:
	var id:=Vector2i(((p-anchor)/CELL).round())
	var span:=ceili(r/CELL)+1
	for y in range(-span,span+1):
		for x in range(-span,span+1):
			var q:=id+Vector2i(x,y)
			if grid.region.has_point(q) and not grid.is_point_solid(q) and grid.get_point_position(q).distance_squared_to(p)<r*r:
				grid.set_point_solid(q,true)
				transient.append(q)

func _reset()->void:
	for p in transient:
		grid.set_point_solid(p,false)
	transient.clear()

func _nearest(p:Vector2,others:Array[Vector2],allowed:int,depart:int)->Vector2i:
	var id:=Vector2i(((p-anchor)/CELL).round())
	var best:=Vector2i(10000,10000)
	var dist:=INF
	for y in range(-3,4):
		for x in range(-3,4):
			var q:=id+Vector2i(x,y)
			if not grid.region.has_point(q) or grid.is_point_solid(q):
				continue
			var at:=grid.get_point_position(q)
			var d:=at.distance_squared_to(p)
			if d<dist and segment_clear(p,at,others,allowed,depart):
				best=q
				dist=d
	return best

func route(origin:Vector2,target:Vector2,others:Array[Vector2],allowed:=-1,depart:=-1)->PackedVector2Array:
	if not clear(target,others,allowed,depart):
		return PackedVector2Array()
	if segment_clear(origin,target,others,allowed,depart):
		return PackedVector2Array([target])
	_reset()
	for s in [0,2,4]:
		if s==allowed or s==depart or s>=seats.size():
			continue
		var radial:Vector2=(seats[s]-anchor).normalized()
		var tangent:=Vector2(-radial.y,radial.x)
		for offset in [-0.33,0.0,0.33]:
			_mark_disc(seats[s]+tangent*float(offset),0.61)
	for p in others:
		_mark_disc(p,BODY_GAP+0.12)
	var from:=_nearest(origin,others,allowed,depart)
	var to:=_nearest(target,others,allowed,depart)
	var result:=PackedVector2Array()
	if grid.region.has_point(from) and grid.region.has_point(to):
		var raw:=grid.get_point_path(from,to)
		if not raw.is_empty():
			raw.append(target)
			var at:=origin
			var i:=0
			while i<raw.size():
				var j:=raw.size()-1
				while j>i and not segment_clear(at,raw[j],others,allowed,depart):
					j-=1
				if not segment_clear(at,raw[j],others,allowed,depart):
					result.clear()
					break
				result.append(raw[j])
				at=raw[j]
				i=j+1
	_reset()
	return result
