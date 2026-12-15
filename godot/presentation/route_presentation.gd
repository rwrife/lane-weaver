extends RefCounted

const RouteRules = preload("res://godot/core/route_rules.gd")


static func for_route(route: int) -> Dictionary:
	match route:
		RouteRules.Route.DESERT_CANYON:
			return {
				"name": "Desert Canyon",
				"sky": Color(0.93, 0.52, 0.28),
				"road": Color(0.12, 0.14, 0.18),
				"marking": Color(1.0, 0.75, 0.26),
				"scenery": Color(0.68, 0.28, 0.15),
				"traffic": [Color(0.91, 0.25, 0.18), Color(0.96, 0.63, 0.19), Color(0.31, 0.62, 0.84), Color(0.7, 0.36, 0.68)],
				"ambientHz": 55.0,
				"ambientNoise": 0.08,
				"mobileQualityTier": 1,
			}
		RouteRules.Route.NEON_TUNNEL:
			return {
				"name": "Neon Tunnel",
				"sky": Color(0.015, 0.025, 0.09),
				"road": Color(0.045, 0.055, 0.12),
				"marking": Color(0.08, 0.92, 1.0),
				"scenery": Color(0.12, 0.045, 0.2),
				"traffic": [Color(1.0, 0.1, 0.56), Color(0.12, 0.96, 0.78), Color(0.86, 0.94, 0.12), Color(0.38, 0.31, 1.0)],
				"ambientHz": 82.0,
				"ambientNoise": 0.03,
				"mobileQualityTier": 0,
			}
		RouteRules.Route.COASTAL_METROPOLIS:
			return {
				"name": "Coastal Metropolis",
				"sky": Color(0.24, 0.62, 0.78),
				"road": Color(0.11, 0.18, 0.22),
				"marking": Color(0.94, 0.9, 0.68),
				"scenery": Color(0.17, 0.42, 0.46),
				"traffic": [Color(0.96, 0.38, 0.16), Color(0.98, 0.83, 0.28), Color(0.26, 0.65, 0.74), Color(0.78, 0.82, 0.84)],
				"ambientHz": 62.0,
				"ambientNoise": 0.12,
				"mobileQualityTier": 0,
			}
		_:
			push_error("Unknown route: %d" % route)
			return {}
