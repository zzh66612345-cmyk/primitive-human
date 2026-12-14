extends Node

# Godot's request follows redirects internally. Resolve them here to keep every hop on HTTPS.
var active: HTTPRequest
var cancelled := false
var timeout_seconds := 30.0

func request_https(url: String, limit: int, headers := PackedStringArray()) -> Dictionary:
	cancelled = false
	var target := url
	for hop in 6:
		if cancelled:
			return _failure("cancelled")
		if not target.begins_with("https://"):
			return _failure("redirect")
		var request := HTTPRequest.new()
		request.use_threads = true
		request.accept_gzip = false
		request.timeout = timeout_seconds
		request.max_redirects = 0
		request.body_size_limit = limit
		add_child(request)
		active = request
		var started := request.request(target, headers)
		if started != OK:
			request.queue_free()
			active = null
			return _failure("connect")
		var response: Array = await request.request_completed
		active = null
		request.queue_free()
		if cancelled:
			return _failure("cancelled")
		var code: int = response[1]
		if code in [301, 302, 303, 307, 308]:
			target = header_value(response[2], "location")
			continue
		if response[0] != HTTPRequest.RESULT_SUCCESS:
			return _failure(_reason(response[0]), code)
		return {"code": code, "headers": response[2], "body": response[3], "error": ""}
	return _failure("redirect")

func _failure(reason: String, code := 0) -> Dictionary:
	return {"code": code, "error": reason, "headers": PackedStringArray(), "body": PackedByteArray()}

func _reason(result: int) -> String:
	match result:
		HTTPRequest.RESULT_TIMEOUT:
			return "timeout"
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE:
			return "offline"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "tls"
		HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH, HTTPRequest.RESULT_NO_RESPONSE:
			return "interrupted"
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			return "size"
		_:
			return "transport"

func stop() -> void:
	cancelled = true
	if is_instance_valid(active):
		active.cancel_request()
		active.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())

func bytes_received() -> int:
	return active.get_downloaded_bytes() if is_instance_valid(active) else 0

static func header_value(headers: PackedStringArray, key: String) -> String:
	for line in headers:
		var colon := line.find(":")
		if colon >= 0 and line.left(colon).to_lower() == key:
			return line.substr(colon + 1).strip_edges()
	return ""
