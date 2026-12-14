extends RefCounted

const MAX_BYTES := 512 * 1024 * 1024
const PACKAGE := "com.zzh66612345.primitivehuman"
const CERT_SHA256 := "90f33b2422246322aff9c00e444064b098d6065935690afec210ae65968e400e"
const FORMAT := 1

static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data := JSON.new()
	if data.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return data.data if data.data is Dictionary else {}

static func version_parts(version: String) -> Array[int]:
	var regex := RegEx.create_from_string("^V(0|[1-9][0-9]{0,5})[.](0|[1-9][0-9]{0,3})(?:[.]([1-9][0-9]{0,3}))?$")
	var match_data := regex.search(version)
	if match_data == null:
		return []
	return [int(match_data.get_string(1)), int(match_data.get_string(2)), int(match_data.get_string(3))]

static func base_version(version: String) -> String:
	var parts := version_parts(version)
	return version if parts.is_empty() else "V%d.%d" % [parts[0], parts[1]]

static func newer(first: String, second: String) -> bool:
	var a := version_parts(first)
	var b := version_parts(second)
	if a.is_empty() or b.is_empty():
		return false
	for i in 3:
		if a[i] != b[i]:
			return a[i] > b[i]
	return false

static func decode(body: String, public_pem: String) -> Array[Dictionary]:
	var result := inspect(body, public_pem)
	var entries: Array[Dictionary] = []
	entries.assign(result.get("entries", []))
	return entries

static func inspect(body: String, public_pem: String) -> Dictionary:
	var envelope: Variant = _parse(body)
	if not envelope is Dictionary or not envelope.get("payload") is String or not envelope.get("signature") is String:
		return {"error": "format"}
	var payload := Marshalls.base64_to_raw(envelope.payload)
	var signature := Marshalls.base64_to_raw(envelope.signature)
	var key := CryptoKey.new()
	if key.load_from_string(public_pem, true) != OK:
		return {"error": "public_key"}
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(payload)
	if not Crypto.new().verify(HashingContext.HASH_SHA256, context.finish(), signature, key):
		return {"error": "signature"}
	var data: Variant = _parse(payload.get_string_from_utf8())
	if not data is Dictionary or data.get("format") != FORMAT or not data.get("updates") is Array:
		return {"error": "format"}
	var entries: Array[Dictionary] = []
	for item: Variant in data.updates:
		if not item is Dictionary or not valid_entry(item):
			return {"error": "format"}
		item.size = int(item.size)
		item.version_code = int(item.version_code)
		entries.append(item)
	return {"entries": entries, "error": ""}

static func valid_entry(item: Dictionary) -> bool:
	for field in ["kind", "version", "base", "minimum", "url", "sha256", "notes", "package"]:
		if not item.get(field) is String:
			return false
	if item.package != PACKAGE or not item.url.begins_with("https://"):
		return false
	var parts := version_parts(item.version)
	if parts.is_empty() or version_parts(item.minimum).is_empty():
		return false
	if not item.get("size") is float or item.size != int(item.size) or item.size < 1 or item.size > MAX_BYTES:
		return false
	if not item.get("version_code") is float or item.version_code != int(item.version_code) or item.version_code < 1 or item.version_code > 2100000000:
		return false
	var base_code := parts[0] * 10000 + parts[1]
	if RegEx.create_from_string("^[a-f0-9]{64}$").search(item.sha256) == null:
		return false
	if item.kind == "apk":
		var bootstrap: bool = item.version == "V0.2.1" and int(item.version_code) in [3, 4]
		var full: bool = parts[2] == 0 and item.version_code == base_code + 2 * int(base_code >= 3)
		return (bootstrap or full) and item.base == "" and not newer(item.minimum, item.version)
	if item.kind == "pck":
		var expected_base := "V%d.%d" % [parts[0], parts[1]]
		var previous: Variant = item.get("from", "")
		if not previous is String:
			return false
		if not previous.is_empty():
			if version_parts(previous).is_empty() or base_version(previous) != expected_base or previous == expected_base or not newer(item.version, previous):
				return false
		return parts[2] > 0 and item.version_code == base_code and item.base == expected_base and item.minimum == expected_base
	return false

static func select(entries: Array[Dictionary], base: String, current: String, incremental := false) -> Dictionary:
	var selected: Dictionary = {}
	for item in entries:
		if not newer(item.version, current) or newer(item.minimum, base):
			continue
		if item.kind == "pck":
			var from: String = item.get("from", "")
			if item.base != base or (not from.is_empty() and (not incremental or from != current)):
				continue
		var cheaper: bool = not selected.is_empty() and item.version == selected.version and item.kind == "pck" \
			and (selected.kind != "pck" or item.size < selected.size)
		if selected.is_empty() or newer(item.version, selected.version) or cheaper:
			selected = item
	return selected

static func hash_file(path: String) -> String:
	return FileAccess.get_sha256(path)

static func _parse(text: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(text) == OK else null
