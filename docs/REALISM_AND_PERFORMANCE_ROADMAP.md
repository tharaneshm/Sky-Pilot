# Realism and Android Performance Roadmap

Sky Pilot is being developed as a visually convincing, physically grounded **Cessna 172 Skyhawk** simulator for Android. Visual quality must never be achieved by sacrificing stable frame time.

## Product requirements

- One reference aircraft first: Cessna 172. Do not present generic aircraft presets as validated aircraft models.
- Separate simulation correctness from visual presentation. Flight data and cockpit instruments must be driven by the same simulation state.
- Prefer authored/licensed aircraft and environment assets with documented provenance. Do not use random low-quality assets as substitutes for correct geometry.
- Keep the Compatibility renderer as the Android baseline until device testing demonstrates that another renderer is both supported and faster on the target range.

## Graphics direction

1. Correct aircraft silhouette, proportions, control surfaces, landing gear and cockpit layout.
2. High-quality PBR materials with restrained reflections; avoid expensive transparent layers.
3. Terrain, runway markings, airport buildings and vegetation with distance-based LOD.
4. Atmospheric depth, physically plausible sun direction, time-of-day lighting and weather visibility.
5. Propeller disc/blur, wheel contact, touchdown dust or spray, rain and cloud motion.
6. Cockpit readability: legible instruments, believable glass reflections kept subtle, and usable night lighting.

## Android performance budgets

- Quality presets: Low, Balanced and High, with render scale, shadows, clouds and particle count scaled together.
- Avoid per-frame node creation, excessive transparent overdraw, unbounded particle systems and large numbers of individual draw calls.
- Use MultiMesh for repeated scenery, visibility ranges/LOD for distant objects, and chunk streaming for world-scale scenery.
- Profile CPU, GPU, memory and thermal behaviour on real Android devices. Do not claim a frame-rate target has been met until measured on hardware.
- Keep a stable low-cost fallback for devices that cannot sustain the higher preset.

## Flight-model sequence

1. Replace the current CharacterBody3D arcade approximation with a six-degree-of-freedom rigid-body model.
2. Define C172 reference mass, geometry, centre of gravity, inertia and engine/propeller limits from reliable public aircraft documentation.
3. Model aerodynamic forces and moments, control-surface authority, trim, stalls, spin entry/recovery, ground handling and ground effect.
4. Calibrate indicated airspeed, altitude, attitude, heading, vertical speed and engine instruments against the simulation state.
5. Validate repeatable takeoff, climb, cruise, stall and landing scenarios. Record tolerances and known limitations.

## Current implementation note

The first implementation step adds scalable shadow and rain-particle budgets to the existing Low/Balanced/High presets. It does **not** yet make the aircraft flight model or procedural scenery realistic. Those require separate modelling, asset work and measured validation.
