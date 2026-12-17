# Police pursuit bugs

Both issues were reported during gameplay and still need reproduction.

## Empty patrol cars keep chasing the player

Officers get out, but their patrol car continues following the player.

**Verify the fix** by triggering a pursuit, waiting for the driver to exit, then changing direction on foot and driving away. The empty car should come to a stop and stay put. It should only resume pursuit with a driver at the wheel.

## Officers move jerkily during foot pursuits

Officers do not move smoothly toward the player after leaving the car.

**Verify the fix** by running straight, changing direction and rounding a building corner. Officers should turn and run smoothly, with their stride matching their speed. Check the transition from exiting the car to chasing on foot as well.
