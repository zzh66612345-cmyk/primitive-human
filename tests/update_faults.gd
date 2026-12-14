extends SceneTree

var updater: Node
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)
	failed = failed or not ok

func _run() -> void:
	updater = root.get_node("Updates")
	var args := OS.get_cmdline_user_args()
	var mode := args[0]
	if mode in ["mount", "trial", "rollback", "apply_failed", "startup_failed"]:
		match mode:
			"mount":
				check(updater.current_version == "V0.2.2" and updater._state.has("trial"), "V0.2.2 actually mounted at restart")
				updater.confirm_boot()
			"trial":
				check(updater.current_version == "V0.2.3" and updater._state.has("trial"), "new resources really started a trial without confirmation")
			"rollback":
				check(updater.current_version == "V0.2.2" and updater._state.get("good", {}).get("version") == "V0.2.2", "restart recovered last confirmed PCK")
				check(not updater._state.has("trial"), "failed trial cleared")
			"apply_failed":
				check(updater.current_version == "V0.2.2" and updater.message.contains("已恢复"), "engine rejected malformed PCK and recovered V0.2.2")
			"startup_failed":
				check(updater.reboot_required and not updater._state.has("trial"), "invalid mounted startup marker rejected with safe recovery")
		quit(int(failed))
		return

	if mode == "timeout":
		updater._transport.timeout_seconds = 0.7
	if mode == "offline":
		var scene := load("res://src/app/main.tscn").instantiate() as Control
		root.add_child(scene)
		await create_timer(2.0).timeout
		check(root.get_node_or_null("Menu") != null, "offline startup still enters menu")
		check(updater.message.contains("无法连接"), "offline failure displays Chinese reason")
		quit(int(failed))
		return

	await updater.check()
	if mode == "timeout":
		check(updater.message.contains("超时"), "real HTTPS request times out")
		quit(int(failed))
		return
	if mode == "signature":
		check(updater.offer.is_empty() and updater.message.contains("签名无效"), "RSA signature failure rejects manifest")
		quit(int(failed))
		return
	if mode == "incompatible":
		check(updater.offer.is_empty() and updater.message.contains("不兼容"), "signed incompatible version cannot be downloaded")
		quit(int(failed))
		return

	check(not updater.offer.is_empty(), "signed manifest selects real update")
	if updater.offer.is_empty():
		quit(1)
		return
	if mode == "cancel":
		var menu := load("res://src/ui/menu.tscn").instantiate() as Control
		root.add_child(menu)
		menu._open_settings()
		menu.settings_panel._update_page()
		menu.download_button.pressed.emit()
		var limit := Time.get_ticks_msec() + 22000
		while updater._downloaded <= 0 and updater.phase == updater.Phase.DOWNLOADING and Time.get_ticks_msec() < limit:
			await process_frame
		var prior: int = updater._downloaded
		check(menu.modal.visible and menu.modal.progress.value > 0.0 and menu.modal.progress.value < 100.0, "themed overlay reports genuine transfer progress")
		menu.modal.cancel_button.pressed.emit()
		await create_timer(0.30).timeout
		check(prior > 0 and updater.phase == updater.Phase.IDLE and updater.message.contains("已取消"), "actual received chunk survives cancellation")
		await updater.download_update()
		check(updater._resume_at == prior and updater.phase == updater.Phase.RESTART, "resume starts at the real saved byte offset")
	else:
		await updater.download_update()
		match mode:
			"corrupt":
				check(updater.phase == updater.Phase.IDLE and updater.message.contains("文件校验失败"), "corrupted bytes rejected after actual transfer")
			"interrupt":
				check(updater.phase == updater.Phase.IDLE and updater._downloaded > 0 and updater.message.contains("网络中断"), "real connection interruption keeps completed data")
			"disk":
				check(updater.phase == updater.Phase.IDLE and updater.message.contains("存储空间不足"), "actual available storage is insufficient")
			"download":
				check(updater.phase == updater.Phase.RESTART and FileAccess.file_exists(updater._final_path), "actual candidate download and file verification")
	quit(int(failed))
