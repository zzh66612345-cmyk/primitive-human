extends RefCounted

const FIXED := 1
const NAMES := ["统一", "统一", "统一", "统一"]
const PROFILE := {"scale":1.0, "near":10, "detail":390.0, "flora":0.54, "trees":1750.0, "grass":125.0, "shadow":135.0, "atlas":2048, "msaa":0, "water":0.42, "ambient":0.66, "fog":0.00024, "occlusion":false}

static func get_profile(_index: int) -> Dictionary:
	return PROFILE.duplicate()
