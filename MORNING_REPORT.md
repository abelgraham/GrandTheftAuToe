# Morning report, Dec 23

Everything is on branch `overnight-art`. Nothing is published or deployed; play.ergot.xyz still has last night's snow fix.

## Speed (GTX 970 + 2200G, 1360x768)
| Spot | Before | Now |
|---|---|---|
| Home | 46 fps | 66 |
| Downtown | 44 | 64 |
| Main St | 38 | 59 |
| Rockville | 83 | 97 |
| Driving | 46 | 71 |
| Six-star chase | 40 | 47-55 (worst frame 49-62 ms, was 144-191) |

- Load: 9.0 s to 5.6 s.
- Browser (headless Chromium, measured before the last fixes): town 31-39 fps, was about 20; load 23 s to 17.5 s. Your browser (Zen) is not measured.
- Not at 60: the chase, and the slowest 1% of frames outside Rockville.

## New
- F12 mod menu in story mode (F10 in browsers).
- Late-afternoon winter light, painted shop windows, Aaron's house rebuilt outside.
- Home and chair endings, radio callers, things to look at in the house.
- "Unstick Corey's Buick" removed. A fullscreen window now stays fullscreen at startup.

## Known gaps
- All checked lines are now voiced (688 of 688). Nobody has listened to the new clips; check Aaron's "spare key" line first.
- Car cabin test fails: Aaron's model reaches 4 cm above the height limit in the Buick.
- ped_rig test is written for the old character models and fails.
- town_drive test does not finish within 5 minutes.
- A hydrant outside Rockin' 101 seems to have moved or gone.
- The new art, endings and mod menu have not been played by a person.

## Your call
- Separate render thread (Godot calls it experimental): speed test showed about +5 to +15 fps natively. Not enabled, does nothing for the web build.

## Publish
Web, Linux and Windows all export cleanly from this branch. To publish:

    git checkout main && git merge overnight-art

The commit hook publishes on commit; a fast-forward merge does not run it, so then run:

    tools/publish-web

/tmp is nearly at quota, so use: `TMPDIR=~/publish-tmp tools/publish-web` (make the folder first).
