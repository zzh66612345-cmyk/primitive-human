extends SceneTree
const Protocol=preload("res://src/update/protocol.gd")
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	var validation:=Protocol.inspect(FileAccess.get_file_as_string(args[0]),FileAccess.get_file_as_string("res://updates/public-key.pem"))
	if validation.get("error")!="":
		push_error("Signed cross-version feed rejected")
		quit(1)
		return
	var entries:Array[Dictionary]=[]
	entries.assign(validation.entries)
	var from6:=Protocol.select(entries,"V0.13","V0.13.6",true)
	var from7:=Protocol.select(entries,"V0.13","V0.13.7",true)
	var capped:=Protocol.select(entries,"V0.13","V0.13.6",false)
	var already:=Protocol.select(entries,"V0.13","V0.13.8",true)
	var ok:bool=from6.get("from")=="V0.13.6" and from6.get("version")=="V0.13.8" and from6.get("size",99999999)<1048576 and from7.get("from")=="V0.13.7" and capped.get("from","")=="" and capped.get("version")=="V0.13.8" and already.is_empty()
	print("CROSS_SELECTION ",from6.get("size")," bytes, capped fallback ",capped.get("size")," bytes; success=",ok)
	quit(0 if ok else 1)
