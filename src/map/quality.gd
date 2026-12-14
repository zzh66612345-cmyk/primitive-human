extends RefCounted

const NAMES := ["低", "中", "高", "极高"]
const PROFILES := [
	{"scale": 0.60, "near": 10, "detail": 275.0, "flora": 0.34, "trees": 1100.0, "grass": 85.0, "shadow": 135.0, "atlas": 1024, "msaa": 0, "water": 0.20, "ambient": 0.62, "fog": 0.00032, "occlusion": false},
	{"scale": 0.75, "near": 10, "detail": 465.0, "flora": 0.55, "trees": 1810.0, "grass": 155.0, "shadow": 235.0, "atlas": 2048, "msaa": 0, "water": 0.47, "ambient": 0.57, "fog": 0.00028, "occlusion": true},
	{"scale": 0.90, "near": 5, "detail": 640.0, "flora": 0.76, "trees": 2670.0, "grass": 245.0, "shadow": 250.0, "atlas": 2048, "msaa": 1, "water": 0.74, "ambient": 0.53, "fog": 0.00024, "occlusion": true},
	{"scale": 1.00, "near": 5, "detail": 820.0, "flora": 1.00, "trees": 3600.0, "grass": 340.0, "shadow": 310.0, "atlas": 2048, "msaa": 1, "water": 1.00, "ambient": 0.49, "fog": 0.00022, "occlusion": true},
]

static func get_profile(index: int) -> Dictionary:
	return PROFILES[clampi(index, 0, PROFILES.size() - 1)]
