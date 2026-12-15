# Lane Weaver

**Migration in progress:** The Godot project at `project.godot` is an infrastructure
shell, not a playable game. The existing Unity scaffold and draft work remain for
reference until gameplay, accessibility, records, exports, and platform builds
have been ported and verified. The Unity release workflow is legacy and does not
export the Godot project. Open it with Godot 4.4.1; the main scene displays the
migration status. Run the headless smoke test with
`godot --headless --path . --editor --import` followed by
`godot --headless --path . --script res://godot/tests/smoke.gd` and
`godot --headless --path . --script res://godot/tests/core_tests.gd`. The Godot
core includes seeded traffic, route difficulty, lane motion, collision geometry,
speed progression, scoring and a run-state simulation with pause and restart;
it is not connected to gameplay yet. A checksummed local record-store backend
is present but not yet connected to the scene or native file pickers. Its
timestamps are Unix seconds and Unity draft saves are not automatically imported.
Local settings storage also exists, but settings are not yet exposed or applied.
Route palettes and a procedural audio service are available as backend components;
they are not yet connected to the scene or tested for audible gameplay usability.
The Unity-specific
plans below are historical and will be replaced as their Godot ports land.

The Godot Windows debug export gate produces a CI artifact, not a release.
Its executable currently uses the default icon; platform icon wiring and Godot
release automation remain outstanding.

Offline arcade motorcycle traffic-dodger for players who want short, replayable highway runs on Windows, phones, and tablets. Weave through traffic at rising speeds on original desert, tunnel, and city roads; beat your own distance and clean-pass records.

## Why / who

Traffic-riding games often use ads, upgrades, and network friction. Lane Weaver targets solo arcade players who want a small, accessible, account-free game. No real-world motorcycle brands or roads.

## Intended workflow

1. Install the Windows portable zip from a `v*` GitHub release (planned).
2. Choose route and difficulty; start a run with keyboard/gamepad on desktop or touch steering on mobile.
3. Change lanes, avoid cars, pass cleanly for score, and stop when a collision ends the run. This is an arcade game, not a riding simulator.
4. Review local personal bests; export or restore records as JSON.

## MVP

- Unity 6.3 LTS 2.5D perspective highway, three original route palettes (desert, tunnel, city), procedural lane traffic, speed progression, hitbox-based collisions, restart/pause.
- Keyboard/mouse/gamepad and touch via Unity Input System; no required tilt or motion sensors.
- Local per-route distance and clean-pass records; JSON export/backup.
- Custom branded UI, touch-safe controls, scalable text, high contrast, reduced-motion option, full keyboard navigation on Windows, responsive phone/tablet/window layouts.

## Non-goals

No accounts, cloud, ads, IAP, real-world brands, licensed assets, online multiplayer, open-world riding, traffic-rule instruction, or safety advice. No Flutter, React Native, Expo, Kotlin Multiplatform, .NET MAUI, SpriteKit, Flame, or custom engine: games use Unity.

## Privacy / permissions

Gameplay and records stay on device in Unity's per-user persistent data directory. No network or telemetry SDK; export writes only to a user-selected file. No location, camera, or microphone permission. Input System handles touch/keyboard/gamepad; motion sensors not needed. Deleting local saves clears records.

## Platforms / status

**Planning scaffold only.** Unity project settings and package manifest exist; no gameplay scene, build, test suite, or CI run yet. Windows StandaloneWindows64 is primary CI/release target. Android/iOS phones and tablets are first-class targets; native iPad support enabled. App Store / Play submission deferred. `AppStore/description.txt` describes planned features; real generated `AppStore/icon.png` exists but icon sets are not wired yet.

Identifier: `com.infinityball.laneweaver` for Unity package, Android applicationId, iOS bundle ID, and Windows/MSIX identity. App Store Connect registration: CREATED. Repo Actions secret names: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, ASC_TEAM_ID (values never stored here). Unity license secret names needed by GameCI: UNITY_LICENSE, UNITY_EMAIL, UNITY_PASSWORD; absent secrets mean blocked build, not green.

## Milestones / build quickstart

1. Complete Unity 6.3 LTS editor-generated skeleton, Input System, EditMode tests and Windows GameCI lane on `windows-latest`; run host-side checks in Docker.
2. Traffic generator + collision/score state machine, playable Windows loop.
3. Touch and adaptive custom UI, Android/iOS compile checks, accessibility.
4. Local save/export, original route visuals and sound, generated icon wiring.
5. `.github/workflows/release.yml`: `v*` tag/manual Windows zip on GitHub release; stores later.

Install Unity 6.3 LTS (6000.3.x), open repository in Unity Hub after skeleton issue completes, select StandaloneWindows64, and run EditMode tests. No working scene exists yet. See [PLAN.md](PLAN.md) and open issues. License: MIT.
