# Movement & Control Feel

Plain-English direction transcribed from the creator. When tuning physics or controls, prioritize this feel over complex features.

## Core benchmark
- **Smooth, fluid, and light on the fingers:** Controls should feel effortless and instant to trigger—closer to *Delta Force Mobile* than heavier, stiffer shooters.
- **Grounded realism within engine limits:** Momentum, body height, camera tilt, and weight should feel like a real trained soldier moving—never floaty arcade gliding and never sluggish mud.

## Phase 1 movement verbs
- **Running / sprint:** Crisp transition between walking and sprinting; subtle camera cadence without making aiming nauseating.
- **Jumping:** Clean arc with instant press response (brief input buffering/coyote grace so taps near ledges never feel dropped).
- **Climbing / mantling:** Smooth automatic or tap-assisted vault/climb onto waist- and chest-high ledges without snapping harshly or getting stuck on corners.
- **Tactical knee-slide:** Triggered cleanly out of a sprint; real soldier feel (quick drop onto the knee, forward momentum boost that decelerates smoothly with ground friction, lower camera/hitbox, slight tilt, and clean cancel back into sprint, crouch, or jump).

## Touch responsiveness rules
- Avoid cramped or heavy buttons; support drag-to-aim and movement without blocking concurrent touches.
- Keep aim curves predictable and offer sensitivity/gyro hooks later rather than hardcoding stiff acceleration.
- Shooting feedback (recoil, target hit reaction, tracer via `Trail3D` or simple emissive fallback) must read instantly with zero frame hitch.

## Open details (to fill in before building each mechanic)
- Crouch / prone / lean timing and button layout.
- Weapon weight feel (snappy carbine vs. heavier rifle) and ADS transition speed.
- Map theme/lighting mood once greybox movement passes phone testing.
