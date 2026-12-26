# Lane Weaver

**[Play Lane Weaver in your browser](https://rwrife.github.io/lane-weaver/)** · No install. No account.

**Two cars. One gap. Then a fuel tanker.**

Golden hour in Coastal Metropolis, and you are doing 94 km/h with no intention
of slowing down. Skim past traffic to build your multiplier and fill the boost.
Then light it: for a few seconds you hit 281 km/h and nothing on the road can
stop you. Ram cars into the air. Hit a tanker and take the whole block with it.

Miss, and the crash is the show. Traffic piles into the wreck behind you while
the damage bill climbs. How big can you make it?

[![A fuel tanker explodes at 281 km/h beside the leaning rider](docs/screenshots/fuel-blast.webp)](https://rwrife.github.io/lane-weaver/)

<p>
  <img src="docs/screenshots/smash.webp" width="49%" alt="Boosting through a car, which flies up in flames beside the rider">
  <img src="docs/screenshots/pileup.webp" width="49%" alt="The rider thrown above the trees by a five-car pile-up, with the damage bill at $155,750">
</p>

## How to play

Use a WebGL 2 browser with hardware acceleration. Press **Enter** or tap to
ride. One collision ends the run, but you can restart even while the bike
is still coming apart.

Watch for an **amber turn signal**. Cars sometimes move into an empty
neighboring lane, so a gap along a divider won't stay open forever. Steer
for the other gap or brake to let the car finish moving across.

| Action | Keyboard |
| --- | --- |
| Steer freely | Hold **A/D** or **Left/Right**. Release to straighten without snapping to a lane. |
| Accelerate | Hold **W** or **Up** to reach 216 km/h. Release to coast. |
| **Boost** | Press **E** or **Enter**, or tap the boost bar. Smash through traffic until it runs out. |
| Brake | Hold **Space**. **MIN** and the white mark show the speed floor as it rises from 72 to 151 km/h. |
| Wheelie | Hold **S** or **Down**. Release or brake to land. You still need a clear path. |
| Pause / resume | **Esc** |
| Retry | **R** while paused or after a crash |
| Run history | **H** on the title, pause or results screen |

On a gamepad, steer with the left stick or D-pad. Use **RT** for gas,
**LT** to brake, **X** for a wheelie, **A** for boost, **Start** to pause,
**Y** to retry and **View** for history. In menus use the arrows or D-pad,
**Enter** or **A** to choose and **Esc** or **B** to go back.

### Making a mess

- **Skim cars** to fill the boost bar. Near misses fill it fastest and score more.
- **Keep the chain going.** Every pass or wreck raises the multiplier, up to x8,
  and restarts its timer.
- **Boost into cars** to wreck them for points. Without boost, one touch ends the run.
- **Save a boost for the red fuel tankers.** The blast wrecks everything nearby,
  and every car caught in it scores.
- **Turn the sound up.** The soundtrack builds with your chain and cuts loose
  when you boost.

Tap to start and the sliders appear in the bottom corners. The game fills
the browser in portrait or landscape. Tap **Full screen** to hide the
browser controls where supported.

Use both thumbs on the sliders, or drag either one with a mouse.
Slide **STEER** left or right for a gentle correction or a full lean. On the
right, slide up from **COAST** to **GAS**, then farther up to raise the front
wheel. Slide down from **COAST** to brake. Release either slider to return
it to neutral. Tap **Pause** to stop and **Resume** to continue.

Open **Settings** before a ride, on pause or after a crash. Choose **Controls**
and select an action, then press a new key or gamepad button. Arrows, stick
and triggers stay available. **Display** adjusts motion, camera shake, flashes,
contrast and text size. **Sound** has music, effects and mute controls.
Changes save locally. If settings cannot be read, the game starts muted and
asks before replacing them. Native mobile operation is still unverified.

Check **Run history** on the title or results screen to see your distance,
best clean-pass chain and score. Browser records stay in that browser's site
storage.

## Development

**Migration in progress:** Open `project.godot` with Godot 4.4.1 to run the
game locally. The motorcycle, rider, cars and street textures are original,
bundled assets. `python tools/art/street.py` rebuilds
the leaf clusters, road wear, aggregate and facades with NumPy and Pillow.
The city assembles the branches, tree crowns and architectural details in
shared instance buffers; the desktop export uses GPU-compressed street textures.
`python tools/art/vehicles.py` regenerates the traffic and breakaway motorcycle.
`blender -b -P tools/art/rider.py` then rebuilds the rider: a sculpted body, a
cloth-simulated jacket and jeans, and painted textures (needs Blender 5.3).

The record store supports exporting validated
text and restoring a validated backup file, but import/export and reset
controls are not yet available. Unity draft saves are
not automatically imported. The city ride synthesizes motorcycle revs,
stereo pass-bys and impact sounds in Godot. `python tools/art/audio.py` renders
the original soundtrack, explosions and boost sounds with NumPy, SciPy and
ffmpeg. Route palettes, route selection and mobile exports remain unported.
The Unity scaffold and draft work remain for reference, and its legacy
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

<details>
<summary>Original Unity plan (historical)</summary>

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

</details>
