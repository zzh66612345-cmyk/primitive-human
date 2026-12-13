extends Node

# Godot's request follows redirects internally. Resolve them here to keep every hop on HTTPS.
var active: HTTPRequest
var cancelled := false

func request_https(url: String, limit: int, headers := PackedStringArray()) -> Dictionary:
	cancelled = false
	var target := url
	for hop in 6:
		if not target.begins_with("https://") or cancelled:
			return {}
		var request := HTTPRequest.new()
		request.use_threads = true
		request.accept_gzip = false
		request.timeout = 30.0
		request.max_redirects = 0
		request.body_size_limit = limit
		add_child(request)
		active = request
		var started := request.request(target, headers)
		if started != OK:
			request.queue_free()
			active = null
			return {}
		var response: Array = await request.request_completed
		active = null
		request.queue_free()
		if cancelled:
			return {}
		var code: int = response[1]
		if code in [301, 302, 303, 307, 308]:
			target = header_value(response[2], "location")
			continue
		if response[0] != HTTPRequest.RESULT_SUCCESS:
			return {}
		return {"code": code, "headers": response[2], "body": response[3]}
	return {}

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
