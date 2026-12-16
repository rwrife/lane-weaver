# Lane Weaver

**[Play Lane Weaver in your browser](https://rwrife.github.io/lane-weaver/)**

Use a WebGL 2 browser with hardware acceleration. Press **Enter** or tap to
start. Steer with **A/D**, accelerate with **W**, brake with **Space** and
wheelie with **S**. Browser records stay in that browser's site storage.

**Migration in progress:** Open `project.godot` with Godot 4.4.1 to ride
Coastal Metropolis from an elevated 3D chase camera. Moving traffic is present
at the start; over 150 seconds the gaps narrow and more rows have two cars,
always leaving a lane to take. Press Enter to start or restart and Escape
to pause. Hold Left/Right or A/D to steer anywhere across the road, including
between cars and through open parking bays. Release to straighten on your
new line without snapping to a lane. Steering always keeps you facing forward;
the bike leans farther at speed while the chase camera stays mostly level.
A run starts at 94 km/h. Hold Up or W to accelerate to 216 km/h, Space to
brake, or release both to coast back to cruising speed. The minimum rises
from 72 to 151 km/h over the first 150 seconds. **MIN** and the white mark on
the speed bar show the current minimum. Hold Down or S to wheelie;
release or brake to land. Lifting the front wheel does not bypass collisions.
On touchscreens, hold the left or right side to steer and use a second finger
on **BRAKE** or **GAS** in the bottom corners. Touch pause and
mobile operation are not yet verified. The motorcycle, rider, cars and street
textures are original, bundled assets. `python tools/art/street.py` rebuilds
the leaf clusters, road wear, aggregate and facades with NumPy and Pillow.
The city assembles the branches, tree crowns and architectural details in
shared instance buffers; the desktop export uses GPU-compressed street textures.
`python tools/art/vehicles.py` regenerates the traffic, breakaway motorcycle and
articulated rider. On impact the score locks immediately while an explosion,
loose bike parts and the thrown rider play out in moving traffic. Enter or
tap restarts even during the crash; results and history appear afterward.
Completed runs are saved locally and city personal bests are shown on
the start and game-over screens. Choose **Run history** on either screen to
review saved runs newest first, with their route, completion time (UTC),
distance, clean chain and score. The record store supports exporting validated
text and restoring a validated backup file, but import/export and reset
controls are not yet available. Unity draft saves are
not automatically imported. Settings storage, route palettes and route
audio are not yet connected to the scene. Route selection,
accessibility and mobile exports remain unported. The Unity scaffold and draft
work remain for reference, and its legacy
release workflow does not export the Godot project. Run headless checks with
`godot --headless --path . --editor --import` followed by each script under
`godot/tests`. The Unity-specific plans below are historical.

The Godot Windows debug export gate produces a CI artifact, not a release.
Its executable currently uses the default icon; platform icon wiring and Godot
release automation remain outstanding.

## Web build

Install Git LFS and Godot 4.4.1 with the matching export templates. From
the repository root, create an empty `web-build` directory beside the
checkout, then run:

```sh
git lfs pull
godot --headless --editor --import
godot --headless --export-release Web ../web-build/index.html
python -m http.server 8000 --directory ../web-build
```

Open `http://localhost:8000/` rather than opening the HTML file directly.
The Web preset uses the Compatibility renderer and single-threaded WebAssembly
so GitHub Pages can serve it without special headers. To publish an update,
copy the generated `index.*` files to the root of the `gh-pages` branch,
keeping `.nojekyll` and the license notices, then commit and push that branch.
Merging source changes into `main` alone does not redeploy the game.

## Original Unity plan (historical)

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
