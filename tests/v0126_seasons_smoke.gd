extends SceneTree
const Eco := preload("res://src/map/ecosystem.gd")

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var failures:=0
	for winter in [20.0,30.0,45.0]:
		var year: float=90.0+float(winter)
		var prev:=Eco.seasonal_visual(0.0,winter)
		for i in range(1,ceili(year*8.0)+1):
			var current:=Eco.seasonal_visual(float(i)/8.0,winter)
			if absf(current.snow-prev.snow)>0.03 or absf(current.leaf_loss-prev.leaf_loss)>0.03 or absf(current.temperature-prev.temperature)>0.5:
				failures+=1
			prev=current
		var spring:=Eco.seasonal_visual(0.0,winter)
		var late_spring:=Eco.seasonal_visual(18.0,winter)
		var summer:=Eco.seasonal_visual(45.0,winter)
		var autumn:=Eco.seasonal_visual(84.0,winter)
		var early_winter:=Eco.seasonal_visual(90.0,winter)
		var deep_winter:=Eco.seasonal_visual(90.0+winter*0.4,winter)
		if not (spring.snow>0.2 and late_spring.snow==0.0 and summer.snow==0.0 and summer.leaf_loss==0.0 and autumn.leaf_loss>0.5 and early_winter.snow<0.2 and deep_winter.snow>0.65 and deep_winter.temperature<0.0):
			failures+=1
		print("V0126_SEASON_CURVE winter_days=",winter," thaw=",spring.snow," autumn_leaf_loss=",autumn.leaf_loss," winter_snow=",deep_winter.snow)
	print("V0126_SEASON_RESULT failures=",failures)
	quit(failures)
