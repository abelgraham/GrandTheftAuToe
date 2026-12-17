# Vehicle movement jitter

The car handles correctly. While driving, the vehicle appears to snap a short distance backward and forward along its direction of travel. Preserve acceleration, braking and steering feel.

## Reproduce and diagnose

Drive straight at steady speed past fixed landmarks. Compare the chase camera with a stationary viewpoint. Check whether the car shifts relative to the road, the camera, or both. Compare physics and render updates, interpolation and any competing position writes. If it happens only online, also check position corrections. The cause is unconfirmed.

## Verify

Repeat at different frame rates, including the web build. Check straight driving, turns and acceleration. The vehicle should move continuously without small backward jumps. Confirm handling is unchanged and report which modes were tested.
