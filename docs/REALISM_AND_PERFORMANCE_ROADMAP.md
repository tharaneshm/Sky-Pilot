# Realism and Android Performance Roadmap

Sky Pilot is being developed as a physically grounded **Cessna 172 Skyhawk** simulator for Android. Visual quality and simulation quality must improve together, while frame time, memory use and thermals remain controlled.

## Product requirements

- Keep the Cessna 172 as the first reference aircraft; do not present generic presets as validated aircraft.
- Flight data and cockpit instruments must use the same simulation state.
- Use properly licensed aircraft/environment assets with documented provenance.
- Keep Godot's Compatibility renderer as the Android baseline until real-device profiling justifies a change.

## Graphics direction

- Correct aircraft silhouette, proportions, control surfaces, fixed landing gear and cockpit layout.
- PBR materials, realistic glass and restrained reflections without costly transparent overdraw.
- Detailed terrain, runway markings, airport buildings, vegetation and distance-based LOD.
- Atmospheric depth, physically plausible sun direction, time-of-day lighting and weather visibility.
- Propeller blur, wheel contact, touchdown dust/spray, rain and cloud motion.
- Readable cockpit instruments and usable night lighting.

## Android performance budgets

- Low, Balanced and High presets scale render resolution, shadows, clouds and particle counts together.
- Avoid per-frame node creation, excessive transparency, unbounded particles and high draw-call counts.
- Use MultiMesh for repeated scenery, visibility ranges/LOD and world chunk streaming.
- Profile CPU, GPU, memory and thermal behaviour on physical Android devices. Do not claim a frame-rate target has been met until measured.
- Keep a stable low-cost fallback for devices that cannot sustain higher quality.

## Flight-model work

### Implemented in the current branch
- C172-inspired mass, wing area, wingspan, mean chord, engine power and inertia reference values.
- Air-density variation, dynamic pressure, lift/drag, angle of attack, sideslip, flap lift/drag, stall lift reduction, propeller power/thrust approximation and ground effect.
- Angular-rate response with approximate aerodynamic damping and elevator, aileron and rudder moments.
- Fixed landing gear and 0°/10°/20°/30° flap detents.
- IAS, altitude, heading, vertical speed, AoA, load-factor and RPM telemetry; cockpit gauge needles are linked to simulation values.

### Still required for high-fidelity simulation
1. Replace CharacterBody3D-based motion/collision with a fully validated rigid-body six-degree-of-freedom implementation.
2. Validate centre of gravity, inertia tensor, control derivatives, propeller/engine response and aerodynamic coefficients against reliable C172 data.
3. Add trim, mixture, engine start/shutdown, fuel state, realistic ground steering/braking, spin behaviour and proper control-surface animation.
4. Calibrate cockpit instruments and validate repeatable takeoff, climb, cruise, turns, stalls, approach and landing against reference performance.
5. Record test cases, tolerances and known limitations; do not present the app as certified flight-training equipment.

## Current implementation note

The current branch is a broad first realism pass, not a finished photorealistic simulator. The aircraft and airport are still procedural geometry; terrain and buildings are simplified; cockpit gauge faces are basic; and the aerodynamic coefficients are approximations. Detailed licensed assets, PBR textures, richer terrain/airport scenery, deeper cockpit systems and physical-device performance tests are still needed before claiming high realism.
