# Sky Pilot

A lightweight, offline-first Android flight simulator built with Godot 4.5.1 and GDScript.

> Current milestone: Milestone 1 — first playable trainer aircraft. This is an early prototype; flight handling and device testing are still in progress.

## Features in this build

- Procedural trainer aircraft and a simple airfield/runway.
- Real-time trainer flight model with thrust, lift, drag, gravity, stall behaviour and a basic ground-effect approximation.
- Throttle, pitch, roll, yaw, flaps, landing gear and wheel brakes.
- Chase camera and live speed, altitude, heading and vertical-speed HUD.
- Keyboard controls for desktop testing and touch buttons for Android.
- No network permission or runtime internet dependency.

## Controls

| Action | Keyboard | Touch |
|---|---|---|
| Pitch | W / S | PITCH + / - |
| Roll | A / D | ROLL left / right |
| Yaw | Q / E | YAW left / right |
| Throttle | R / F | Throttle slider |
| Landing gear | G | GEAR |
| Flaps | V | FLAPS |
| Brakes | Space | BRAKE |
| Reset | Shift + R | RESET |

## Run in Godot

1. Install Godot 4.5.1 with Android export templates.
2. Open project.godot.
3. Press F5 to run the main scene.
4. To export locally, configure the Android SDK/JDK in Editor Settings and use the Android preset.

## Android build

Every push and pull request runs the Android arm64 debug export workflow. The APK is uploaded as a workflow artifact. Pushes to main also publish/update the prerelease Latest Android debug build.

- [Latest GitHub Actions runs](https://github.com/tharaneshm/Sky-Pilot/actions)
- [GitHub Releases](https://github.com/tharaneshm/Sky-Pilot/releases)

Install the APK on Android 10+ (enable installation from the source you used to download it). This is a debug build, not a Play Store release.

## Roadmap

- [x] Milestone 1 foundation: trainer aircraft, airfield, flight controls, HUD, Android export pipeline.
- [ ] Milestone 2: refined touch joystick, sensitivity/calibration, camera modes and instrument polish.
- [ ] Milestone 3: second airport, streamed terrain, missions and landing scoring.
- [ ] Milestone 4: day/night, weather, clouds and original sound design.
- [ ] Milestone 5: LOD, pooling, quality settings and device performance tuning.

## License and assets

All scene geometry and aircraft meshes in the current prototype are generated procedurally in GDScript. No third-party art or audio assets are included yet. See CREDITS.md for attribution policy.
