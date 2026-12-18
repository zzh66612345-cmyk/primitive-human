extends SceneTree
const Transport = preload("res://src/ui/update_transport.gd")
class Fake:
	extends "res://src/ui/update_transport.gd"
	var queue:Array=[]
	var calls:Array[String]=[]
	var ranges:Array[String]=[]
	func _one_request(target:String,_limit:int,headers:PackedStringArray,token:int)->Dictionary:
		calls.append(target)
		for h in headers:
			if h.begins_with("Range:"):ranges.append(h)
		if token!=_generation:return _failure("cancelled")
		return queue.pop_front() if not queue.is_empty() else _failure("offline")
var failures:=0
var updater:Node
var origin:="https://release.example/game.pck"
var cdn:="https://cdn.example/signed"
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures+=1
func _initialize()->void:call_deferred("_run")
func response(code:int,payload:=PackedByteArray(),headers:=PackedStringArray(),reason:="")->Dictionary:
	return {"code":code,"body":payload,"headers":headers,"error":reason}
func fake()->Node:
	var f:=Fake.new()
	f.retry_delay_scale=0.001
	root.add_child(f)
	return f
func _run()->void:
	var f:Node=fake()
	var four:=PackedByteArray([1,2,3,4])
	var range_headers:=PackedStringArray(["Range: bytes=0-3"])
	f.queue=[response(0,PackedByteArray(),PackedStringArray(),"offline"),response(503),response(206,PackedByteArray([1,2])),response(206,four)]
	var result:Dictionary=await f.request_https(origin,4,range_headers)
	check(result.body==four and f.calls.size()==4,"offline, HTTP 503 and short chunks automatically retry same range")
	check(f.ranges.size()==4 and f.ranges.all(func(x:String): return x==range_headers[0]),"retries never change byte offset")
	f.calls.clear()
	f.queue=[response(302,PackedByteArray(),PackedStringArray(["Location: "+cdn])),response(206,four)]
	result=await f.request_https(origin,4,range_headers)
	check(f.calls==[origin,cdn],"safe HTTPS redirect follows and caches asset endpoint")
	f.calls.clear()
	f.queue=[response(206,four)]
	result=await f.request_https(origin,4,range_headers)
	check(f.calls==[cdn],"following ranges reuse verified CDN redirect")
	f.calls.clear()
	f.queue=[response(403),response(302,PackedByteArray(),PackedStringArray(["Location: https://cdn.example/new"])),response(206,four)]
	result=await f.request_https(origin,4,range_headers)
	check(result.body==four and f.calls==[cdn,origin,"https://cdn.example/new"],"expired CDN token is refreshed from original HTTPS URL")
	f.calls.clear()
	f.queue=[response(302,PackedByteArray(),PackedStringArray(["Location: http://unsafe.example/file"]))]
	result=await f.request_https("https://other.example/file",4,range_headers)
	check(result.error=="redirect" and f.calls.size()==1,"non-HTTPS redirect rejected rather than retried")
	f.calls.clear()
	f.queue=[response(0,PackedByteArray(),PackedStringArray(),"tls")]
	result=await f.request_https("https://other.example/file",4,range_headers)
	check(result.error=="tls" and f.calls.size()==1,"TLS error is never bypassed")
	f.calls.clear()
	f.queue=[response(0,PackedByteArray(),PackedStringArray(),"size")]
	result=await f.request_https("https://other.example/file",4,range_headers)
	check(result.error=="size" and f.calls.size()==1,"oversized response rejected")
	f.queue=[response(0,PackedByteArray(),PackedStringArray(),"offline")]
	f.retry_delay_scale=1.0
	# Schedule cancel during retry backoff, then immediately perform a new request.
	f.request_https("https://cancel.example/file",4,range_headers)
	check(is_instance_valid(f.retry_timer),"real retry timer pending")
	f.stop()
	check(not is_instance_valid(f.retry_timer) or f.retry_timer.is_stopped(),"cancel wakes retry backoff immediately")
	f.queue=[response(206,four)]
	result=await f.request_https("https://new.example/file",4,range_headers)
	check(result.body==four,"new request unaffected by previous cancelled retry")
	f.queue_free()
	updater=root.get_node("Updates")
	# Real original updater + mounted menu: install the revised transport
	# before entering online update. Preserve the original signature service.
	var menu:Control=load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	check(updater._transport.get_script()==Transport,"actual menu replaces APK transport only while idle")
	menu.queue_free()
	await process_frame
	updater._transport.queue_free()
	f=Fake.new()
	f.retry_delay_scale=0.001
	updater.add_child(f)
	updater._transport=f
	var data:=PackedByteArray()
	data.resize(2*1024*1024+31)
	for i in data.size():data[i]=i%251
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	var sha:=ctx.finish().hex_encode()
	var first:=data.slice(0,2*1024*1024)
	var second:=data.slice(2*1024*1024)
	var first_range:="bytes 0-%d/%d"%[first.size()-1,data.size()]
	var second_range:="bytes %d-%d/%d"%[first.size(),data.size()-1,data.size()]
	updater.offer={"kind":"pck","version":"V0.13.9","size":data.size(),"sha256":sha,"url":origin}
	updater._manifest="test-only"
	var path:String=updater._path(updater.offer)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path+".part")
	f.queue=[response(206,first,PackedStringArray(["Content-Range: "+first_range])),response(0,PackedByteArray(),PackedStringArray(),"offline"),response(0,PackedByteArray(),PackedStringArray(),"offline"),response(0,PackedByteArray(),PackedStringArray(),"offline"),response(0,PackedByteArray(),PackedStringArray(),"offline")]
	await updater.download_update()
	check(updater.phase==updater.Phase.IDLE and updater._file_size(path+".part")==first.size(),"four failed tries preserve completed 2 MiB on real disk")
	f.queue=[response(206,second,PackedStringArray(["Content-Range: "+second_range]))]
	await updater.download_update()
	check(updater._resume_at==first.size() and updater.phase==updater.Phase.RESTART and FileAccess.get_sha256(path)==sha,"original updater resumes saved offset and validates SHA-256")
	check(f.ranges.back()=="Range: bytes=%d-%d"%[first.size(),data.size()-1],"resume requests only missing bytes")
	# Sandbox fixture only; no fake update should be mounted at future starts.
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(updater.STATE)
	print("TRANSPORT_RESULT failures=",failures)
	quit(1 if failures else 0)
