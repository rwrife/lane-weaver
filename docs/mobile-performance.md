# Mobile performance target

All routes request a 60 FPS target on mobile. Route profiles select these
runtime quality settings:

| Route | Tier | Pixel lights | Shadows | MSAA |
| --- | --- | ---: | --- | --- |
| Desert Canyon | Balanced | 1 | Off | Off |
| Neon Tunnel | Low | 0 | Off | Off |
| Coastal Metropolis | Low | 0 | Off | Off |

These are configured budgets, not benchmark results. A mid-range Android/iOS
device profile has not been measured because a Unity editor and mobile build
environment are not available in the current workspace. The 60 FPS acceptance
target remains unverified until a player build is profiled on representative
hardware.
