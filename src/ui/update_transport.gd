extends Node
## Upgrade the live transport after the resource layer is mounted. Keep the
## original updater's signed manifest, chunk checks, storage and rollback.
const MAX_ATTEMPTS:=4
const REDIRECT_LIMIT:=6
var active:HTTPRequest
var retry_timer:Timer
var timeout_seconds:=95.0
var stall_seconds:=25.0
var retry_delay_scale:=1.0
var retry_label:=""
var _generation:=0
var _last_progress:=0
var _last_activity:=0
var _cached_url:=""
var _cached_target:=""

func _ready()->void:set_process(false)

func _process(_dt:float)->void:
	if not is_instance_valid(active):return
	var received:=active.get_downloaded_bytes()
	var now:=Time.get_ticks_msec()
	if received!=_last_progress:
		_last_activity=now
		_last_progress=received
	elif now-_last_activity>stall_seconds*1000.0:
		# Abort a stalled segment, not the saved preceding segments. A real
		# byte transfer resets this idle timer, even after a slow connection.
		var req:=active
		req.cancel_request()
		req.request_completed.emit(HTTPRequest.RESULT_TIMEOUT,0,PackedStringArray(),PackedByteArray())

func request_https(url:String,limit:int,headers:=PackedStringArray())->Dictionary:
	_generation+=1
	var token:=_generation
	var last:=_failure("transport")
	var range_count:=_range_count(headers)
	for attempt in MAX_ATTEMPTS:
		if token!=_generation:return _failure("cancelled")
		# A GitHub release asset may return a temporary HTTPS CDN URL. Reuse
		# only the URL that was actually received from a preceding redirect.
		var cached:bool=range_count>0 and _cached_url==url and not _cached_target.is_empty()
		var target:=_cached_target if cached else url
		last=await _follow(target,limit,headers,token)
		if token!=_generation:return _failure("cancelled")
		if cached and (last.code in [401,403,404,416] or not str(last.error).is_empty()):
			_cached_url=""
			_cached_target=""
			last=await _follow(url,limit,headers,token)
			if token!=_generation:return _failure("cancelled")
		if last.code==206 and range_count>0 and last.body.size()!=range_count and str(last.error).is_empty():
			last=_failure("interrupted",206)
		if str(last.error).is_empty() and last.code in [200,206]:
			if range_count>0 and str(last.get("target",url))!=url:
				_cached_url=url
				_cached_target=str(last.target)
			retry_label=""
			return last
		if not _retryable(last) or attempt==MAX_ATTEMPTS-1:break
		retry_label="连接波动，自动重试 %d/%d（已保存的分段不会丢失）"%[attempt+1,MAX_ATTEMPTS-1]
		var delay:=minf(8.0,pow(2.0,float(attempt)))
		if last.code==429:
			var after:=header_value(last.headers,"retry-after")
			if after.is_valid_int():delay=clampf(float(after),delay,15.0)
		await _wait(delay*retry_delay_scale,token)
	if token==_generation:retry_label=""
	return last if token==_generation else _failure("cancelled")

func _follow(url:String,limit:int,headers:PackedStringArray,token:int)->Dictionary:
	var target:=url
	for hop in REDIRECT_LIMIT:
		if token!=_generation:return _failure("cancelled")
		if not target.begins_with("https://"):return _failure("redirect")
		var response:Dictionary=await _one_request(target,limit,headers,token)
		if token!=_generation:return _failure("cancelled")
		if response.code in [301,302,303,307,308]:
			target=header_value(response.headers,"location")
			continue
		response.target=target
		return response
	return _failure("redirect")

func _one_request(target:String,limit:int,headers:PackedStringArray,token:int)->Dictionary:
	if token!=_generation:return _failure("cancelled")
	var req:=HTTPRequest.new()
	req.use_threads=true
	req.accept_gzip=false
	req.timeout=timeout_seconds
	req.max_redirects=0
	req.body_size_limit=limit
	add_child(req)
	active=req
	_last_progress=0
	_last_activity=Time.get_ticks_msec()
	set_process(true)
	var started:=req.request(target,headers)
	if started!=OK:
		active=null
		set_process(false)
		req.queue_free()
		return _failure("connect")
	var result:Array=await req.request_completed
	if active==req:
		active=null
		set_process(false)
	req.queue_free()
	if token!=_generation:return _failure("cancelled")
	var code:int=result[1]
	if code in [301,302,303,307,308]:return {"code":code,"headers":result[2],"body":result[3],"error":""}
	if result[0]!=HTTPRequest.RESULT_SUCCESS:return _failure(_reason(result[0]),code)
	return {"code":code,"headers":result[2],"body":result[3],"error":""}

func _wait(seconds:float,token:int)->void:
	if token!=_generation or seconds<=0.0:return
	var timer:=Timer.new()
	timer.one_shot=true
	add_child(timer)
	retry_timer=timer
	timer.start(seconds)
	await timer.timeout
	if retry_timer==timer:retry_timer=null
	timer.queue_free()

func stop()->void:
	_generation+=1
	retry_label=""
	# Wake both kinds of await synchronously before a new download can
	# begin. The original updater has already returned to its IDLE phase.
	if is_instance_valid(retry_timer):
		var timer:=retry_timer
		timer.stop()
		timer.timeout.emit()
	if is_instance_valid(active):
		var req:=active
		req.cancel_request()
		req.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED,0,PackedStringArray(),PackedByteArray())
	set_process(false)

func bytes_received()->int:
	return active.get_downloaded_bytes() if is_instance_valid(active) else 0

static func _range_count(headers:PackedStringArray)->int:
	for h in headers:
		if h.to_lower().begins_with("range: bytes="):
			var pair:=h.substr(13).split("-")
			if pair.size()==2 and pair[0].is_valid_int() and pair[1].is_valid_int():return maxi(0,int(pair[1])-int(pair[0])+1)
	return 0

static func _retryable(response:Dictionary)->bool:
	if str(response.error) in ["tls","redirect","size","cancelled"]:return false
	return str(response.error) in ["timeout","offline","connect","interrupted","transport"] or int(response.code) in [408,425,429,500,502,503,504]

static func _failure(reason:String,code:=0)->Dictionary:
	return {"code":code,"error":reason,"headers":PackedStringArray(),"body":PackedByteArray()}

static func _reason(result:int)->String:
	match result:
		HTTPRequest.RESULT_TIMEOUT:return "timeout"
		HTTPRequest.RESULT_CANT_CONNECT,HTTPRequest.RESULT_CANT_RESOLVE:return "offline"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:return "tls"
		HTTPRequest.RESULT_CONNECTION_ERROR,HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH,HTTPRequest.RESULT_NO_RESPONSE:return "interrupted"
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:return "size"
		_:return "transport"

static func header_value(headers:PackedStringArray,key:String)->String:
	for line in headers:
		var colon:=line.find(":")
		if colon>=0 and line.left(colon).to_lower()==key:return line.substr(colon+1).strip_edges()
	return ""
