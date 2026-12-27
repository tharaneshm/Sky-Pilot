# Sky Pilot ✈️

Sky Pilot is an offline-first mobile flight-simulator prototype built with Godot 4.5.1 and GDScript. The project targets Android arm64 and uses the Compatibility renderer.

## Current feature set

### Flight and aircraft
- Trainer, airliner and jet performance presets.
- Initial aerodynamic model with thrust, lift, induced/profile drag, gravity, angle of attack, stall response, flap lift, landing-gear drag and a ground-effect approximation.
- Takeoff, flight, touchdown, hard-landing/crash detection and reset.
- Three camera views: chase, cockpit and tower.

### Controls and instruments
- On-screen virtual joystick plus touch buttons for rudder, pitch, roll, brakes, flaps and landing gear.
- Throttle slider and keyboard controls for desktop testing.
- Adjustable control sensitivity saved locally.
- Live IAS, altitude, heading, vertical speed, throttle, gear/flap state, stall warning and FPS display.

### World and activities
- Two procedural airports, runway markings, terminal/hangar buildings, a procedural city, ocean area, mountain range and moving cloud clusters.
- Local scenery chunks generated around the aircraft and unloaded outside the active radius.
- Five environment/flight presets: clear, fog, rain, day and night.
- Ten selectable training activities: takeoff, climb/turn, circuit, waypoint, soft landing, coastal navigation, mountain pass, cross-country, night landing and weather landing.
- Landing score feedback and waypoint progress.

### Audio and performance
- Procedural engine tone whose pitch and level respond to throttle and airspeed.
- Low/balanced/high render-scale presets, instanced city/chunk geometry and distance-based visibility.
- Offline operation; the Android preset does not request network access.

## Controls

| Action | Keyboard | Touch |
|---|---|---|
| Pitch | W / S | Virtual joystick or pitch buttons |
| Roll | A / D | Virtual joystick or roll buttons |
| Yaw | Q / E | Yaw buttons |
| Throttle | R / F | Throttle slider |
| Landing gear | G | GEAR |
| Flaps | V | FLAPS |
| Brakes | Space | BRAKE |
| Reset | Backspace | RESET |
| Camera | C | CAM |

## Build and run

1. Install Godot **4.5.1** and its Android export templates.
2. Open `project.godot` and run the project with F5 for desktop testing.
3. Configure Android SDK/JDK paths in Godot Editor Settings for a local Android export.

GitHub Actions validates/imports the project and exports an Android arm64 debug APK on pushes and pull requests. The APK is attached as a workflow artifact. A prerelease is published when a successful build runs on `main`.

- [GitHub Actions](https://github.com/tharaneshm/Sky-Pilot/actions)
- [GitHub Releases](https://github.com/tharaneshm/Sky-Pilot/releases)
- [Milestone 1–5 development PR](https://github.com/tharaneshm/Sky-Pilot/pull/1)

## Important validation note

This is a feature-complete first pass across the five planned development milestones, not a certified or fully tuned flight simulator. The flight coefficients are game approximations. Android installation, touch ergonomics, aircraft handling, device thermals, frame rate and memory use still require real-device testing. The CI APK build must pass before an installable build is advertised.

## Asset policy

The current world, aircraft and UI geometry are generated procedurally. No third-party models, textures or sound recordings are included. Future external assets must be CC0/public-domain or project-created and listed in [CREDITS.md](CREDITS.md).
