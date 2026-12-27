class_name WeaponStats
extends RefCounted

var id: String = ""
var display_name: String = ""
var mag_size: int = 30
var fire_interval: float = 0.10
var damage: float = 25.0
var headshot_mult: float = 2.4
var reload_duration: float = 1.35
var recoil_pitch_hip: float = 0.019
var recoil_pitch_ads: float = 0.011
var bloom_per_shot_hip: float = 0.24
var bloom_per_shot_ads: float = 0.12
var max_spread_deg_hip: float = 3.2
var max_spread_deg_ads: float = 0.45
var ads_fov: float = 50.0
var range_m: float = 120.0


static func _make(
	p_id: String,
	p_name: String,
	p_mag: int,
	p_interval: float,
	p_damage: float,
	p_head_mult: float,
	p_reload: float,
	p_recoil_hip: float,
	p_recoil_ads: float,
	p_bloom_hip: float,
	p_bloom_ads: float,
	p_spread_hip: float,
	p_spread_ads: float,
	p_ads_fov: float,
	p_range: float
) -> WeaponStats:
	var w: WeaponStats = WeaponStats.new()
	w.id = p_id
	w.display_name = p_name
	w.mag_size = p_mag
	w.fire_interval = p_interval
	w.damage = p_damage
	w.headshot_mult = p_head_mult
	w.reload_duration = p_reload
	w.recoil_pitch_hip = p_recoil_hip
	w.recoil_pitch_ads = p_recoil_ads
	w.bloom_per_shot_hip = p_bloom_hip
	w.bloom_per_shot_ads = p_bloom_ads
	w.max_spread_deg_hip = p_spread_hip
	w.max_spread_deg_ads = p_spread_ads
	w.ads_fov = p_ads_fov
	w.range_m = p_range
	return w


static func get_roster() -> Array[WeaponStats]:
	var roster: Array[WeaponStats] = [
		_make("carbine", "CARBINE", 30, 0.10, 25.0, 2.4, 1.35, 0.019, 0.011, 0.24, 0.12, 3.2, 0.45, 50.0, 120.0),
		_make("battle_rifle", "BR-HEAVY", 20, 0.16, 38.0, 2.2, 1.65, 0.028, 0.016, 0.30, 0.16, 4.0, 0.38, 46.0, 140.0),
		_make("smg", "SMG", 32, 0.072, 19.0, 1.9, 1.15, 0.014, 0.009, 0.18, 0.10, 4.4, 0.85, 55.0, 75.0),
		_make("marksman", "MARKSMAN", 10, 0.36, 58.0, 2.5, 1.75, 0.038, 0.022, 0.36, 0.14, 4.8, 0.12, 38.0, 180.0),
		_make("sidearm", "SIDEARM", 15, 0.17, 24.0, 2.2, 1.00, 0.016, 0.010, 0.20, 0.11, 2.6, 0.55, 58.0, 65.0),
	]
	return roster
