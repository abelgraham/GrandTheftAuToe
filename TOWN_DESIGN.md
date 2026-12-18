# Two towns, one river

Design expansion for Grand Theft AuToe · December 17, 2026 · Working draft

The existing St. Cloud district stays playable at its current coordinates. Expand beyond it with a condensed version of downtown St. Cloud, the Mississippi riverfront and Sauk Rapids. Preserve the way the towns connect while shortening the stretches between places. Aim for a player who can navigate home by the radio mast and bridge lights with the minimap turned off.

## First playable drive

Leave WHMH in Gary's Buick. Follow the downtown signs toward St. Germain, cross the Veterans-style bridge, turn north onto Benton Drive and park at the riverside venue in Sauk Rapids. Walk from the car to the overlook with Oz. Take the northern bridge back to St. Cloud and return by a different street. The route should also work in reverse, on foot and during a pursuit.

~~~text
                     N  (negative Z)
   West bank                           East bank
   North approach === north bridge === Sauk Rapids shops
        |                  ~             |   The Clearing
   Sauk River mouth        ~             |   rapids overlook
        |                  ~             |   Benton Drive
   St. Cloud core === Veterans ======= East St. Cloud
     WHMH / pawn           ~             |
     Division connector    ~          garage district
        |                  ~
   campus / trail     Mississippi
~~~

Diagram shows intended connections. Adjust alignments to preserve existing doors, saves and missions. Bend the river around the old district where necessary. Remove obsolete edge barriers, duplicate water and distant scenery anywhere the new roads run.

## Scale and priorities

The original road grid spans about 180 by 155 metres. Start around 500 by 450 metres of usable town, with two populated banks. Target a 60–90 second round trip at ordinary city speeds, including turns and a sensible stop at the river. Measure it. Shorten empty stretches before adding scenery.

| Area | Recognizable features | Reasons to visit |
|---|---|---|
| St. Cloud core | Radio mast, older brick shopfronts, St. Germain signs, lit marquees | Existing story start, pawn alley, gun store, restaurants |
| West approach | Division-style commercial strip, snow-lined side streets and service access | Alternate getaway route and parking for errands |
| East St. Cloud | Veterans bridge landing, railway details, workshops and fenced lots | Vehicle pickup and drop-off, road link to Benton Drive |
| Downtown Sauk Rapids | Short storefront blocks, sheltered bus stop, bridge sign, water tower | Park once and explore on foot. (Stoney's Bar and Grill, owned by Cheeto, moved to Rockville; see TOWN_NOTES.md.) |
| The Clearing and rapids | Open pavilion, picnic shelters, dark moving water between snow-covered rocks | A destination for a delivery, conversation and overlook |
| Southern riverfront | Campus-inspired buildings, footpath and river walk | Later walking shortcut and noncombat favor |

## First job proposal — Cold on Arrival

After Past Due, a vendor needs a hot order from Hotdish Hut at the Sauk Rapids pavilion. Pick it up at the counter and choose either bridge. The vendor comments on the route. Deliver once for a modest payout. Eating the order or getting arrested fails the favor, clears its marker and allows a clean retry. No duplicate bag, payout or missing objective after reload. Keep it separate from Johnny's existing job rotation until tested.

## Production rules

- One set of world bounds, streets and river crossings should drive visuals, navigation, minimap and server collision. Bridges need continuous drivable surfaces, sidewalks and rails, with no invisible walls at the old limits. Block shortcuts through water.
- Keep addresses and businesses fictional where the game calls for crimes. Use original modular models and the existing Minnesota winter palette. Give each district a recognizable skyline and readable approach signs. Place street furniture on actual pads beyond curb edges.
- Keep interior rooms at (300,300), (340,300) and (380,300) in X/Z isolated or move them safely as a group if the footprint grows into them. Preserve the original exterior doors, mission spawns and existing saves.
- Prioritize complete blocks around the loop. Use shared geometry, distance culling and local pedestrian density. Avoid multiplying active NPCs with total area. Keep traffic on the right, preserve left-side drivers, and test police and Oz across both bridges.
- Do not present the sketch as a surveyed street map. Measure the playable area and record departures from the sketch in the handoff.

## Acceptance drive and review

1. Drive both crossings from the existing world. Walk the sidewalks and reach the park. Verify actual movement, including approach transitions and old boundary locations. Capture screenshots of both approaches, the town center and pedestrian routes.
2. Check full prop bounds against lanes, parking bays, paths, bridge decks and door swings. Check loading, traffic, signage, stuck recovery and collision at low and high speeds. Include the previous bench, ramp and billboard cases.
3. Check north-up map scale, offscreen objectives and nearby markers. Load an old save, finish an old mission, and complete and fail any new job. Confirm no second payout.
4. Re-export server geometry. Compare against the client and run two local clients through the new area. Confirm positions, vehicle ownership, reconnect and cleanup. Keep Story Mode offline.
5. Compare web export size, frame time and server memory to the previous build under the same conditions. Record what was measured and what remains untested. Keep this pass local.

## Reference material

- [City of Sauk Rapids park description](https://ci.sauk-rapids.mn.us/?SEC=%7BB1E6B64B-AA36-482B-A0DF-33AC538186BD%7D) for The Clearing, river confluence and rapids.
- [Sauk Rapids municipal map, page 24](https://www.ci.sauk-rapids.mn.us/vertical/Sites/%7B0431F973-8F1A-45B9-BC40-963EF7BF7919%7D/uploads/City_of_Sauk_Rapids_Capital_Improvement_Plan.pdf#page=24) for the downtown grid and Benton Drive.
- [St. Cloud Area Planning Organization, page 44](https://stcloudapo.org/wp-content/uploads/2025/10/Final-RECAP-2025.pdf#page=44) for the riverwalk, Veterans Bridge and campus connections.
