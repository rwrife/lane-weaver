extends RefCounted

enum Route { DESERT_CANYON, NEON_TUNNEL, COASTAL_METROPOLIS }


static func difficulty(route: Route, elapsed: float) -> float:
	assert(is_finite(elapsed) and elapsed >= 0.0)
	match route:
		Route.DESERT_CANYON:
			return minf(0.6, 0.25 + elapsed * 0.001)
		Route.NEON_TUNNEL:
			return minf(0.82, 0.46 + elapsed * 0.0014)
		Route.COASTAL_METROPOLIS:
			return minf(0.42, 0.15 + elapsed * 0.0007)
		_:
			assert(false, "Unknown route")
			return NAN
