extends SceneTree
## Executed inside the published APK asset pack with no access to the source tree.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if not ProjectSettings.load_resource_pack(args[i],true):
			quit(2)
			return
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
		print("MOUNT ",meta.version)
		if meta.version != ("V0.12.8" if i==0 else "V0.12.9"):
			quit(3)
			return
		for key in ["male","female","boar"]:
			var path: String = "res://assets/studies/v0129/"+key+".glb"
			if FileAccess.file_exists(path) != (i==1):
				quit(4)
				return
			if i==0:
				continue
			var state := GLTFState.new()
			var doc := GLTFDocument.new()
			if doc.append_from_buffer(FileAccess.get_file_as_bytes(path),"",state)!=OK or state.get_meshes().size()!=1:
				quit(5)
				return
			print("GLB ",key," ",FileAccess.get_sha256(path))
	if args.size()!=2 or not ResourceLoader.exists("res://src/people/human_model_natural.gd") or not ResourceLoader.exists("res://src/map/species_models.gd"):
		quit(6)
		return
	print("PASS study-only PCK over V0.12.8")
	quit()
