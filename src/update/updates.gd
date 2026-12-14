extends Node

signal changed

enum Phase { IDLE, CHECKING, DOWNLOADING, RESTART, INSTALL }
const Protocol := preload("res://src/update/protocol.gd")
const Transport := preload("res://src/update/transport.gd")
const AndroidInstall := preload("res://src/update/android_install.gd")
const DIR := "user://updates"
const STATE := DIR + "/state.json"
const CHUNK := 2 * 1024 * 1024

var current_version := ""
var latest_version := ""
var phase := Phase.IDLE
var offer: Dictionary = {}
var message := "尚未检查更新"
var percent := 0.0
var reboot_required := false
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

func _ready() -> void:
	_installed_version = str(ProjectSettings.get_setting("application/config/version"))
	_base = Protocol.base_version(_installed_version)
	current_version = _installed_version
	_public_key = FileAccess.get_file_as_string("res://updates/public-key.pem")
	_transport = Transport.new()
	add_child(_transport)
	DirAccess.make_dir_recursive_absolute(DIR)
	_restore()
	set_process(false)

func check() -> void:
	if phase != Phase.IDLE or reboot_required:
		return
	phase = Phase.CHECKING
	_status("正在检查更新…")
	var channel := Protocol.read_json("res://updates/channel.json")
	var response: Dictionary = await _transport.request_https(str(channel.get("url", "")), 256 * 1024)
	phase = Phase.IDLE
	if response.get("code", 0) != 200:
		_status("暂时无法检查更新，可继续离线使用。")
		return
	var body: String = response.body.get_string_from_utf8()
	var entries := Protocol.decode(body, _public_key)
	if entries.is_empty():
		_status("版本信息签名无效或格式不兼容。")
		return
	latest_version = ""
	for item in entries:
		if latest_version.is_empty() or Protocol.newer(item.version, latest_version):
			latest_version = item.version
	var selected := Protocol.select(entries, _base, current_version)
	offer = selected
	_manifest = body
	_status("发现可用更新" if not selected.is_empty() else "当前没有兼容的更新")

func download_update() -> void:
	if phase != Phase.IDLE or offer.is_empty():
		return
	var dest := _path(offer)
	var partial := dest + ".part"
	if FileAccess.file_exists(dest) and Protocol.hash_file(dest) == offer.sha256:
		_download_complete(dest)
		return
	_downloaded = _file_size(partial)
	if _downloaded > offer.size:
		DirAccess.remove_absolute(partial)
		_downloaded = 0
	var directory := DirAccess.open(DIR)
	if directory == null:
		_status("无法访问应用私有存储。")
		return
	var free_bytes := directory.get_space_left()
	if free_bytes > 0 and free_bytes < offer.size - _downloaded + 1024 * 1024:
		_status("存储空间不足，请清理空间后重试。")
		return
	_resume_at = _downloaded
	_download_started = Time.get_ticks_msec()
	phase = Phase.DOWNLOADING
	_refresh_progress()
	set_process(true)
	while _downloaded < offer.size:
		var last := mini(_downloaded + CHUNK, offer.size) - 1
		var range_header := "Range: bytes=%d-%d" % [_downloaded, last]
		var response: Dictionary = await _transport.request_https(offer.url, CHUNK, [range_header, "Accept-Encoding: identity"])
		if phase != Phase.DOWNLOADING:
			return
		if response.is_empty():
			_download_error("下载中断。再次下载将从已保存的位置继续。")
			return
		var expected := "bytes %d-%d/%d" % [_downloaded, last, offer.size]
		var body: PackedByteArray = response.body
		var full: bool = response.code == 200 and _downloaded == 0 and body.size() == offer.size
		var ranged: bool = response.code == 206 and Transport.header_value(response.headers, "content-range") == expected and body.size() == last - _downloaded + 1
		if not full and not ranged:
			_download_error("服务器未返回所需的文件分段，可稍后重试。")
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
	_download_complete(dest)

func cancel_download() -> void:
	if phase != Phase.DOWNLOADING:
		return
	phase = Phase.IDLE
	set_process(false)
	_transport.stop()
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
		_status("下载完成。打开安装前将校验 APK 的安卓签名与版本。")
		return
	var next_state := _state.duplicate(true)
	next_state.pending = {"version": offer.version, "manifest": _manifest}
	if not _save(next_state):
		_download_error("无法保存更新状态，已保留当前版本。")
		return
	phase = Phase.RESTART
	_status("更新已验证。重启后应用；安卓设备若未自动打开，请重新打开游戏。")
	if OS.get_name() == "Android" or (OS.get_name() in ["Linux", "Windows", "macOS"] and not OS.has_feature("editor")):
		restart()

func restart() -> void:
	if OS.get_name() == "Android":
		if OS.create_instance(OS.get_cmdline_args()) < 0:
			_status("系统未能自动重启，请退出并重新打开游戏。")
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
	_status(AndroidInstall.open_installer(_final_path, offer.version_code))

func confirm_boot() -> void:
	if not _state.has("trial"):
		return
	var next_state := _state.duplicate(true)
	next_state.good = next_state.trial
	next_state.erase("trial")
	if not _save(next_state):
		_status("无法保存更新状态，下次启动将恢复上一版本。")

func reject_trial() -> void:
	if _state.has("trial"):
		var next_state := _state.duplicate(true)
		next_state.erase("trial")
		_save(next_state)
	reboot_required = true
	_status("更新无法启动，请重新打开游戏以恢复。")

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
	var previous: Variant = _state.get("good", {})
	if previous is Dictionary and not previous.is_empty() and not _mount(previous):
		next_state.erase("good")
		_save(next_state)
		var old: String = str(previous.get("version", ""))
		if Protocol.newer(old, _installed_version):
			message = "上次资源包无法加载，已恢复安装版本。"

func _mount(record: Dictionary) -> bool:
	var desired: String = str(record.get("version", ""))
	var entries := Protocol.decode(str(record.get("manifest", "")), _public_key)
	for entry in entries:
		if entry.kind != "pck" or entry.base != _base or entry.version != desired or not Protocol.newer(entry.version, _installed_version):
			continue
		var file := _path(entry)
		if _file_size(file) != entry.size or Protocol.hash_file(file) != entry.sha256:
			return false
		if not ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(file), true):
			return false
		var content := Protocol.read_json("res://updates/content.json")
		if content.get("base") != _base or content.get("version") != entry.version or content.get("format") != Protocol.FORMAT:
			reject_trial()
			return false
		current_version = entry.version
		return true
	return false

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

func _download_error(text: String) -> void:
	set_process(false)
	phase = Phase.IDLE
	_status(text)

func _status(text: String) -> void:
	message = text
	changed.emit()
