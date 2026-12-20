extends SceneTree
const Person:=preload("res://src/people/camp_person.gd")
const Motion:=preload("res://src/people/cc0_motion.gd")
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var body:=Person.create("male","adult")
	root.add_child(body)
	var s:Skeleton3D=body.get_node("CampSkeleton")
	var p:=Motion.attach(body)
	for phase in [0.0,PI*0.5,PI,PI*1.5]:
		Person.pose(s,phase,1.0,0.0,"adult",0.0)
		var old=[]
		for i in [5,6,11,12,8,14]:old.append(s.get_bone_pose_rotation(i).get_euler()*180.0/PI)
		Motion.apply_walk(s,p,phase,1.0,false)
		var result=[]
		for i in [5,6,11,12,8,14]:result.append(s.get_bone_pose_rotation(i).get_euler()*180.0/PI)
		print("GAIT_SAMPLE phase=",phase," old=",old," source=",result)
	body.free()
	quit()
