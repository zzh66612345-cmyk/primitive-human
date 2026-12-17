extends Node

signal changed
signal diagnostic(event: Dictionary)

enum Phase { IDLE, CHECKING, DOWNLOADING, RESTART, INSTALL }
const Protocol := preload("res://src/update/protocol.gd")
const Transport := preload("res://src/update/transport.gd")
const AndroidInstall := preload("res://src/update/android_install.gd")
const DIR := "user://updates"
const STATE := DIR + "/state.json"
const MAX_PATCH_LAYERS := 5
const CHUNK := 2 * 1024 * 1024

var current_version := ""
var latest_version := ""
var phase := Phase.IDLE
var offer: Dictionary = {}
var message := "尚未检查更新"
var percent := 0.0
var reboot_required := false
var last_issue := ""
var _diagnostics: Array[Dictionary] = []
var _restarting := false
var _base := ""
var _installed_version := ""
var _public_key := ""
var _manifest := ""
var _state: Dictionary = {}
var _transport: Node
var _downloaded := 0
var _download_started := 0
var _resume_at := 0
var _final_path := ""

func _is_scale_preview() -> bool:
	return OS.has_feature("scale_preview") or str(ProjectSettings.get_setting("application/config/name","")).contains("V0.13.5测试版")

func _ready() -> void:
	_installed_version = str(ProjectSettings.get_setting("application/config/version"))
	_base = Protocol.base_version(_installed_version)
	current_version = _installed_version
	if _is_scale_preview():
		message="独立比例测试版：正式在线更新已停用"
		set_process(false)
		return
	_public_key = FileAccess.get_file_as_string("res://updates/public-key.pem")
	_transport = Transport.new()
	add_child(_transport)
	DirAccess.make_dir_recursive_absolute(DIR)
	_restore()
	set_process(false)

func take_diagnostics() -> Array[Dictionary]:
	var events := _diagnostics.duplicate(true)
	_diagnostics.clear()
	return events

func _trace(level: String, action: String, detail: String) -> void:
	var entry := {
		"level": level, "message": "%s · 当前 %s · 目标 %s · %s" % [
			action, current_version, offer.get("version", latest_version if not latest_version.is_empty() else "未知"), detail],
		"time": Time.get_unix_time_from_system(), "frames": get_stack().slice(1, 9),
	}
	if diagnostic.get_connections().is_empty():
		_diagnostics.append(entry)
		if _diagnostics.size() > 32:
			_diagnostics.pop_front()
	else:
		diagnostic.emit(entry)

func check() -> void:
	if _is_scale_preview():
		_status("独立比例测试版：正式在线更新已停用")
		return
	if phase != Phase.IDLE or reboot_required:
		return
	last_issue = ""
	phase = Phase.CHECKING
	_trace("INFO", "开始检查更新", "请求公开版本清单")
	_status("正在检查更新…")
	var channel := Protocol.read_json("res://updates/channel.json")
	var response: Dictionary = await _transport.request_https(str(channel.get("url", "")), 256 * 1024)
	phase = Phase.IDLE
	var result: String = response.error
	_trace("INFO", "清单请求结束", "HTTP %d，传输结果 %s" % [response.code, result if not result.is_empty() else "正常"])
	if not result.is_empty() or response.code != 200:
		_problem(_network_problem(result, response.code, false))
		return
	var body: String = response.body.get_string_from_utf8()
	var validation := Protocol.inspect(body, _public_key)
	if validation.get("error") != "":
		var reason: String = validation.error
		_trace("ERROR", "清单校验失败", "校验阶段 %s" % reason)
		_problem("更新清单数字签名无效，已拒绝更新。" if reason in ["signature", "public_key"] else "更新清单格式不兼容。")
		return
	latest_version = ""
	var entries: Array[Dictionary] = []
	entries.assign(validation.entries)
	for item in entries:
		if latest_version.is_empty() or Protocol.newer(item.version, latest_version):
			latest_version = item.version
	var good: Dictionary = _state.get("good", {}) if _state.get("good") is Dictionary else {}
	var depth := _patch_depth(good)
	offer = Protocol.select(entries, _base, current_version, good.get("version") == current_version and depth in range(1, MAX_PATCH_LAYERS))
	_manifest = body
	_trace("INFO", "清单验签通过", "最新版本 %s" % latest_version)
	if offer.is_empty() and Protocol.newer(latest_version, current_version):
		_problem("发现 %s，但与当前安装的版本不兼容。" % latest_version)
		return
	_status("发现可用更新" if not offer.is_empty() else "当前已是最新兼容版本。")

func _network_problem(reason: String, code: int, download: bool) -> String:
	match reason:
		"timeout":
			return "下载超时，可从已保存的位置继续。" if download else "检查更新超时，请稍后重试。"
		"offline", "connect", "interrupted":
			return "网络中断，可从已保存的位置继续下载。" if download else "无法连接更新服务器，请检查网络连接。"
		"tls", "redirect":
			return "无法建立安全的 HTTPS 连接，更新已停止。"
		"size":
			return "服务器返回的文件大小异常，更新已停止。"
	if code > 0:
		return "更新服务器返回 HTTP %d，请稍后重试。" % code
	return "网络请求失败，请稍后重试。"

func download_update() -> void:
	if _is_scale_preview():
		return
	if phase != Phase.IDLE or offer.is_empty():
		return
	last_issue = ""
	var dest := _path(offer)
	var partial := dest + ".part"
	if FileAccess.file_exists(dest) and Protocol.hash_file(dest) == offer.sha256:
		_trace("INFO", "复用已下载文件", "SHA-256 验证通过")
		_download_complete(dest)
		return
	_downloaded = _file_size(partial)
	if _downloaded > offer.size:
		DirAccess.remove_absolute(partial)
		_downloaded = 0
	var directory := DirAccess.open(DIR)
	if directory == null:
		_problem("无法访问应用私有存储。")
		return
	var free_bytes := directory.get_space_left()
	if free_bytes > 0 and free_bytes < offer.size - _downloaded + 1024 * 1024:
		_problem("存储空间不足，请清理空间后重试。")
		return
	_resume_at = _downloaded
	_download_started = Time.get_ticks_msec()
	phase = Phase.DOWNLOADING
	_trace("INFO", "开始下载", "%s，起始 %d / %d 字节" % [offer.kind, _resume_at, offer.size])
	_refresh_progress()
	set_process(true)
	while _downloaded < offer.size:
		var last := mini(_downloaded + CHUNK, offer.size) - 1
		var range_header := "Range: bytes=%d-%d" % [_downloaded, last]
		var response: Dictionary = await _transport.request_https(offer.url, CHUNK, [range_header, "Accept-Encoding: identity"])
		if phase != Phase.DOWNLOADING:
			return
		var reason: String = response.error
		_trace("DEBUG", "分段请求", "HTTP %d，%d–%d 字节" % [response.code, _downloaded, last])
		if not reason.is_empty():
			_download_error(_network_problem(reason, response.code, true), "HTTP %d，传输结果 %s" % [response.code, reason])
			return
		var expected := "bytes %d-%d/%d" % [_downloaded, last, offer.size]
		var body: PackedByteArray = response.body
		var full: bool = response.code == 200 and _downloaded == 0 and body.size() == offer.size
		var ranged: bool = response.code == 206 and Transport.header_value(response.headers, "content-range") == expected and body.size() == last - _downloaded + 1
		if response.code == 206 and body.size() < last - _downloaded + 1:
			_download_error("网络中断，分段数据未收齐。可从已保存的位置继续。", "HTTP 206，响应体不完整")
			return
		if not full and not ranged:
			_download_error("服务器未返回所需的文件分段，可稍后重试。", "HTTP %d，分段响应无效" % response.code)
			return
		var mode := FileAccess.READ_WRITE if _downloaded > 0 else FileAccess.WRITE
		var file := FileAccess.open(partial, mode)
		if file == null:
			_download_error("无法写入文件，请检查存储空间。")
			return
		file.seek(_downloaded)
		file.store_buffer(body)
		file.flush()
		var write_error := file.get_error()
		file.close()
		if write_error != OK or _file_size(partial) != _downloaded + body.size():
			_download_error("写入未完成，请清理存储空间后重试。")
			return
		_downloaded += body.size()
		_refresh_progress()
	set_process(false)
	if Protocol.hash_file(partial) != offer.sha256:
		DirAccess.remove_absolute(partial)
		_download_error("文件校验失败，已丢弃损坏的下载。")
		return
	if DirAccess.rename_absolute(partial, dest) != OK:
		_download_error("无法保存已验证的更新文件。")
		return
	_trace("INFO", "下载校验通过", "%d 字节，SHA-256 与签名清单一致" % offer.size)
	_download_complete(dest)

func cancel_download() -> void:
	if phase != Phase.DOWNLOADING:
		return
	phase = Phase.IDLE
	set_process(false)
	_transport.stop()
	_trace("INFO", "取消下载", "已保留 %d 字节" % _downloaded)
	_status("下载已取消。已保存的分段可继续下载。")

func _process(_delta: float) -> void:
	_refresh_progress()

func _refresh_progress() -> void:
	var total := mini(int(offer.size), _downloaded + _transport.bytes_received())
	var elapsed := maxf(0.1, (Time.get_ticks_msec() - _download_started) / 1000.0)
	var speed := int((total - _resume_at) / elapsed)
	percent = 100.0 * total / offer.size
	var eta := "计算中" if speed <= 0 else "%d 秒" % ceili((offer.size - total) / float(speed))
	_status("%s / %s · %s/秒 · 剩余 %s" % [String.humanize_size(total), String.humanize_size(offer.size), String.humanize_size(speed), eta])

func _download_complete(dest: String) -> void:
	_final_path = dest
	if offer.kind == "apk":
		if OS.get_name() == "Android":
			var verification := AndroidInstall.verify_apk(dest, offer.version_code)
			if not verification.is_empty():
				_download_error(verification)
				return
		phase = Phase.INSTALL
		var confirmation := "SHA-256、包名、证书及版本号已核对。" if OS.get_name() == "Android" else "SHA-256 已核对；系统安装仅支持安卓。"
		_trace("INFO", "APK 已准备好", confirmation)
		_status(confirmation)
		# Download is explicitly initiated by the player. Ask the OS to install the verified APK.
		if OS.get_name() == "Android":
			await get_tree().create_timer(0.6).timeout
			if phase == Phase.INSTALL:
				install_apk()
		return
	var next_state := _state.duplicate(true)
	var record := {"version":offer.version, "manifest":_manifest, "sha256":offer.sha256}
	var predecessor: String = offer.get("from", "")
	if not predecessor.is_empty():
		var good: Dictionary = next_state.get("good", {})
		var depth := _patch_depth(good)
		if good.get("version") != predecessor or depth < 1 or depth >= MAX_PATCH_LAYERS:
			_download_error("增量包依赖的资源版本已变化，请重新检查更新。")
			return
		record.parent = good
	next_state.pending = record
	if not _save(next_state):
		_download_error("无法保存更新状态，已保留当前版本。")
		return
	phase = Phase.RESTART
	_trace("INFO", "PCK 已准备好", "签名清单、文件完整性和兼容基础均已验证，等待重新启动")
	_status("差量资源已下载并验证。重启后将加载新版本，无需系统安装。")
	if OS.get_name() == "Android" or (OS.get_name() in ["Linux", "Windows", "macOS"] and not OS.has_feature("editor")):
		await get_tree().create_timer(0.45).timeout
		if phase == Phase.RESTART:
			restart()

func restart() -> void:
	if _restarting:
		return
	_restarting = true
	_trace("INFO", "请求重新启动", "系统 %s" % OS.get_name())
	if OS.get_name() == "Android":
		if OS.create_instance(OS.get_cmdline_args()) < 0:
			_restarting = false
			_problem("系统未能自动重启，请退出并重新打开游戏。")
			return
	elif not OS.has_feature("editor"):
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


func install_apk() -> void:
	if phase != Phase.INSTALL:
		return
	if Protocol.hash_file(_final_path) != offer.sha256:
		_download_error("APK 校验失败，请重新下载。")
		return
	var result := AndroidInstall.open_installer(_final_path, offer.version_code)
	var level := "INFO" if result.begins_with("请") or result.begins_with("已请求") or result.begins_with("安装请求") else "WARN"
	_trace(level, "安卓安装交接", result)
	_status(result)

func confirm_boot() -> void:
	if not _state.has("trial"):
		return
	var next_state := _state.duplicate(true)
	next_state.good = next_state.trial
	next_state.erase("trial")
	if not _save(next_state):
		_problem("无法保存更新状态，下次启动将恢复上一版本。")
	else:
		_trace("INFO", "试运行确认", "菜单已正常启动，保留 %s 资源包" % current_version)

func reject_trial() -> void:
	if _state.has("trial"):
		var next_state := _state.duplicate(true)
		next_state.erase("trial")
		_save(next_state)
	reboot_required = true
	_problem("更新无法启动，请重新打开游戏以恢复。")

func _restore() -> void:
	_state = Protocol.read_json(STATE)
	if _state.get("base") != _base:
		_state = {"base": _base}
	var next_state := _state.duplicate(true)
	var candidate: Dictionary = next_state.get("pending", {}) if next_state.get("pending") is Dictionary else {}
	next_state.erase("pending")
	if next_state.has("trial"):
		candidate = {}
		next_state.erase("trial")
		message = "上次更新未完成，已恢复上一版本。"
		_trace("WARN", "自动回滚", "检测到未确认的试运行")
	if not candidate.is_empty():
		next_state.trial = candidate
	if not _save(next_state):
		message = "无法写入更新状态，正在使用安装版本。"
		return
	if not candidate.is_empty():
		if _mount(candidate):
			return
		if reboot_required:
			return
		next_state.erase("trial")
		_save(next_state)
		message = "更新包缺失或不兼容，已恢复上一版本。"
		_trace("WARN", "自动回滚", "候选资源包未能挂载")
	var previous: Variant = _state.get("good", {})
	if previous is Dictionary and not previous.is_empty() and not _mount(previous):
		next_state.erase("good")
		_save(next_state)
		var old: String = str(previous.get("version", ""))
		if Protocol.newer(old, _installed_version):
			message = "上次资源包无法加载，已恢复安装版本。"

func _patch_depth(record: Dictionary) -> int:
	var item := record
	var count := 0
	while not item.is_empty() and count <= MAX_PATCH_LAYERS:
		count += 1
		if not item.has("parent"):
			return count
		if not item.parent is Dictionary:
			return 0
		item = item.parent
	return 0

func _verified_chain(record: Dictionary) -> Array[Dictionary]:
	var layers: Array[Dictionary] = []
	if _patch_depth(record) not in range(1, MAX_PATCH_LAYERS + 1):
		return layers
	var current := record
	while not current.is_empty():
		var desired := str(current.get("version", ""))
		var digest := str(current.get("sha256", ""))
		var parent: Dictionary = current.get("parent", {})
		var predecessor := str(parent.get("version", ""))
		var entries := Protocol.decode(str(current.get("manifest", "")), _public_key)
		var selected: Dictionary = {}
		for entry in entries:
			if entry.kind == "pck" and entry.base == _base and entry.version == desired \
					and Protocol.newer(entry.version, _installed_version) and entry.get("from", "") == predecessor \
					and (digest.is_empty() or digest == entry.sha256):
				selected = entry
				break
		if selected.is_empty():
			return []
		var file := _path(selected)
		if _file_size(file) != selected.size or Protocol.hash_file(file) != selected.sha256:
			_trace("ERROR", "启动时重新校验失败", "资源文件缺失或校验值不匹配")
			return []
		layers.push_front(selected)
		current = parent
	return layers

func _mount(record: Dictionary) -> bool:
	var layers := _verified_chain(record)
	if layers.is_empty():
		return false
	var loaded := false
	for entry in layers:
		if not ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(_path(entry)), true):
			_trace("ERROR", "应用资源失败", "Godot 无法挂载 %s" % entry.version)
			if loaded:
				reject_trial()
			return false
		loaded = true
		var content := Protocol.read_json("res://updates/content.json")
		if content.get("base") != _base or content.get("version") != entry.version or content.get("format") != Protocol.FORMAT:
			reject_trial()
			return false
	current_version = layers[-1].version
	_trace("INFO", "加载资源成功", "资源版本 %s，校验并挂载 %d 个差量层" % [current_version, layers.size()])
	return true

func _save(state: Dictionary) -> bool:
	var path := STATE + ".tmp"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(state))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(path, STATE) != OK:
		return false
	_state = state
	return true

func _path(item: Dictionary) -> String:
	return DIR.path_join(item.sha256 + "." + item.kind)

func _file_size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file != null else 0

func _download_error(text: String, context := "") -> void:
	set_process(false)
	phase = Phase.IDLE
	_problem(text, context)

func _problem(text: String, context := "") -> void:
	last_issue = text
	_trace("WARN", "更新失败", (context + " · " if not context.is_empty() else "") + text)
	_status(text)

func _status(text: String) -> void:
	message = text
	changed.emit()
