extends SceneTree
var failed:=false
func _initialize()->void:call_deferred("_run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	failed=failed or not ok
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	check(args.size()>=1,"resource package supplied")
	for path in args:check(ProjectSettings.load_resource_pack(path,true),"mounted verified overlay")
	var meta:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
	check(meta.version=="V0.13.11","mounted V0.13.11 metadata")
	var menu:Control=load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	var updater:Node=root.get_node("Updates")
	var net:Node=updater._transport
	check(menu.boot_ready and net.get_script()==load("res://src/ui/update_transport.gd"),"mounted menu installed resilient transport in original APK updater")
	if failed:
		quit(1)
		return
	var channel:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://updates/channel.json"))
	var Protocol:GDScript=load("res://src/update/protocol.gd")
	var r:Dictionary=await net.request_https(channel.url,256*1024)
	check(r.code==200 and r.error=="","actual public HTTPS manifest request succeeds")
	if failed:
		quit(1)
		return
	var entries:Array[Dictionary]=Protocol.decode(r.body.get_string_from_utf8(),FileAccess.get_file_as_string("res://updates/public-key.pem"))
	var item:Dictionary=Protocol.select(entries,"V0.13","V0.13.6",true)
	check(item.get("from")=="V0.13.6" and item.get("version")=="V0.13.10" and item.get("size",9999999)<1048576,"actual signed channel selects small skip-version delta")
	if failed:
		quit(1)
		return
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var offset:=0
	while offset<int(item.size):
		var last:=mini(offset+32768,int(item.size))-1
		var q:Dictionary=await net.request_https(item.url,32768,PackedStringArray(["Range: bytes=%d-%d"%[offset,last],"Accept-Encoding: identity"]))
		var expected:="bytes %d-%d/%d"%[offset,last,int(item.size)]
		check(q.code==206 and q.error=="" and q.body.size()==last-offset+1 and net.header_value(q.headers,"content-range")==expected,"actual GitHub response range %d-%d"%[offset,last])
		if failed:
			quit(1)
			return
		ctx.update(q.body)
		offset=last+1
	check(ctx.finish().hex_encode()==item.sha256,"actual network bytes match signed SHA-256")
	check(menu.boot_ready,"main menu still ready")
	menu.queue_free()
	await process_frame
	print("V01311_UPDATE_MOUNTED failures=",int(failed))
	quit(int(failed))

