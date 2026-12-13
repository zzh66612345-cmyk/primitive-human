extends RefCounted

static func _call_installer(method: String, path: String, version_code: int) -> String:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return "安装界面仅在安卓设备上可用。"
	var runtime := Engine.get_singleton("AndroidRuntime")
	var bridge := JavaClassWrapper.wrap("com.zzh66612345.primitivehuman.UpdateInstaller")
	var activity: JavaObject = runtime.getActivity()
	var apk := ProjectSettings.globalize_path(path)
	var result: String
	if method == "verify":
		result = bridge.verifyApk(activity, apk, version_code)
	else:
		result = bridge.openInstaller(activity, apk, version_code)
	if JavaClassWrapper.get_exception() != null:
		return "未能调用安卓安装组件。"
	return result

static func verify_apk(path: String, version_code: int) -> String:
	return _call_installer("verify", path, version_code)

static func open_installer(path: String, version_code: int) -> String:
	return _call_installer("install", path, version_code)
