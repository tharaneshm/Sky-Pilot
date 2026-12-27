# Sky Pilot ✈️

Sky Pilot is an offline-first Android flight-simulator project built with Godot 4.5.1 and GDScript. The current development target is a **Cessna 172 Skyhawk**, with visual quality and Android performance treated as equal requirements.

## Current implementation

### Aircraft and flight model
- Single-aircraft focus: Cessna 172 Skyhawk; unvalidated airliner/jet presets have been removed.
- C172-inspired reference configuration: 180 hp engine power, 1,111 kg simulation mass, 16.17 m² wing area and 10.97 m wingspan.
- Aerodynamic lift/drag, angle of attack, post-stall lift reduction, flap effects, landing-gear drag, density variation, propeller power/thrust approximation and ground effect.
- Angular-rate response with aerodynamic damping and elevator/aileron/rudder control moments.
- Airspeed, altitude, heading, vertical speed, angle of attack, load factor and engine RPM telemetry.
- These are engineering approximations for a game, not a validated or certified C172 flight model.

### Aircraft visuals and cockpit
- Procedural C172-like fuselage, high wing, tail, fixed tricycle landing gear, cabin glazing and navigation lights.
- Animated two-blade propeller with a speed-dependent blur disc.
- Six-pack cockpit gauge faces with needles driven by simulated flight data.
- Chase, cockpit and tower camera views.

### Environment and effects
- Procedural airports with runway threshold/touchdown-zone markings, taxiway, apron, terminal and hangar.
- Procedural city, mountains, ocean and moving cloud clusters.
- Day/night lighting, atmospheric haze, fog and rain.
- One-shot landing dust effect, procedural engine audio and runway touchdown feedback.
- Environment geometry and visual effects remain procedural placeholders; detailed real-world terrain, airports and licensed aircraft assets are future content.

### Android performance
- Godot Compatibility renderer for broad mobile support.
- Low / Balanced / High quality presets with scalable render resolution, directional shadows, cloud visibility and rain-particle budgets.
- MultiMesh scenery, distance-based visibility and streamed world chunks.
- No performance claim is considered verified until profiling on physical Android devices.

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

GitHub Actions imports the project, runs the headless smoke test and exports an Android arm64 debug APK on pushes and pull requests.

- [GitHub Actions](https://github.com/tharaneshm/Sky-Pilot/actions)
- [GitHub Releases](https://github.com/tharaneshm/Sky-Pilot/releases)
- [Development PR](https://github.com/tharaneshm/Sky-Pilot/pull/1)
- [Realism and Android performance roadmap](docs/REALISM_AND_PERFORMANCE_ROADMAP.md)

## Validation status

The latest changes are source-level implementation work. They still require a successful CI run, physical Android installation, control/flight testing, frame-time and thermal profiling, and calibration against reliable C172 reference data. Do not treat this build as a certified training device or a fully validated simulator.

## Asset policy

The aircraft, environment and UI geometry are currently generated procedurally. No third-party models, textures or sound recordings are included. Future external assets must be CC0/public-domain or project-created and listed in [CREDITS.md](CREDITS.md).
