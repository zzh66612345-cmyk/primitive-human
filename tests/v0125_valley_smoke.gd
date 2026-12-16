extends SceneTree
const Catalog := preload("res://src/map/map_catalog.gd")
const Data := preload("res://src/map/world_data.gd")
const Ground := preload("res://src/map/terrain_mesh.gd")
const Flora := preload("res://src/map/flora_instances.gd")
const Preview := preload("res://src/map/map_thumbnail.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,label:String)->void:
	if not ok:
		failures+=1
		print("FAIL ",label)

func _run()->void:
	var world:=Data.new(Catalog.settings("valley"),128304)
	world.generate(func(_p:float):pass)
	check(world.half==2000.0 and world.side==16 and world.axis_samples==801 and world.populations.size()==256,"expanded valley dimensions")
	var minimum_width:=INF
	var last:=INF
	var broken:=0
	for z in range(-1995,1996,5):
		var reach:Dictionary=world.river(float(z))
		minimum_width=minf(minimum_width,reach.left+reach.right)
		if reach.level>last+0.001:
			broken+=1
		last=reach.level
		for part in [-0.65,-0.35,0.0,0.35,0.65]:
			var x:float=reach.x+part*(reach.left if part<0.0 else reach.right)
			var p:=Vector2(x,float(z))
			var cell:=Vector2i((p+Vector2.ONE*world.half)/world.config.chunk_metres)
			var origin:Vector2=world.chunk_origin(cell)
			for step in [10,50]:
				var effective:=Ground.effective_step(world,cell,step)
				if Ground.ground_at(world,origin,effective,p)>=reach.level:
					broken+=1
	check(minimum_width>=46.0 and broken==0,"continuous wet channel at all terrain LODs")
	var density:=0.54
	var tree_count:=0
	var stable:=true
	var grass_count:=0
	for i in world.populations.size():
		var coord:=Vector2i(i%world.side,i/world.side)
		var origin:Vector2=world.chunk_origin(coord)
		var objects:Dictionary=world.populations[i]
		for kind in ["oak","pine"]:
			tree_count+=objects[kind].size()
		if i%9!=0:
			continue
		var far:=Flora.prepare(world,coord,0,density,50)
		var near:=Flora.prepare(world,coord,2,density,10)
		for kind in ["oak","pine"]:
			var a:PackedFloat32Array=far.get(kind,PackedFloat32Array())
			var b:PackedFloat32Array=near.get(kind,PackedFloat32Array())
			if a.size()!=b.size():
				stable=false
				continue
			for k in range(0,a.size(),16):
				if a[k+3]!=b[k+3] or a[k+11]!=b[k+11]:
					stable=false
		var grass:PackedFloat32Array=near.get("grass",PackedFloat32Array())
		grass_count+=grass.size()/16
	check(stable and tree_count>10000 and grass_count>0,"same tree positions across zoom and populated ground")
	var preview:=Preview.render(world)
	check(preview.get_width()==640 and preview.get_height()==640,"high resolution preview")
	print("V0125_VALLEY_RESULT min_width=",minimum_width," water_breaks=",broken," trees=",tree_count," sample_grass=",grass_count," failures=",failures)
	quit(failures)
