extends "res://src/map/ecosystem.gd"
var near_time:=0.0
var far_time:=0.0
func _refresh_climate(_force:=false)->bool:return false
func _animate_animals(_dt:float)->void:pass
func _render()->void:pass
func _move_animals(dt:float,nearby:bool)->void:
	if nearby:near_time+=dt
	else:far_time+=dt
