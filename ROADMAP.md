# Roadmap

> **On hold (2026-12-24):** the direction is being reconsidered and the daily build has stopped. Agree on the new direction and rewrite this file before building the next item.

One small item per day. The daily build takes the **first unchecked item from the top**, builds it,
checks it off with the version it shipped in, and records the release media.

How an item is written: `- [ ] A06 Name — what you'll see on screen`.
When it ships: `- [x] A06 Name — what you'll see on screen (v0.4.0)`.

**The world (since 2026-12-22):** an artificial island in the Pacific, Hawaii-style — turquoise water, sandy beaches,
palm trees, a green volcanic hill — with a downtown of glass high-rises. It is built up piece by piece like a
city builder, including what lies underneath: water mains, sewers, power cables and gas pipes. Then it gets wrecked,
and the hidden networks make the destruction spread: a burst main floods the street, a broken gas line
blows up block after block, a cut cable blacks out a district. The series runs "Day N" until the big finale.

Rules for the daily build:
- **Phase A (Build)** adds one part of the island. Every visible node it adds is tagged with its id:
  `Town.tag(node, "A06")`. That's how the build recording (`build.mp4`) finds today's pieces and drops
  them into place one by one. Build parts from many small blocks where it makes sense: more pieces
  means a better build clip, and more to wreck later.
- **Underground networks** (water, sewer, power, gas) are real objects under the streets. The X key toggles an
  X-ray view that fades the ground so they show; the build recording switches X-ray on for those items.
  Pipes and cables are made of segments with joints, so Phase B can break them.
- **Phase B (Wreck)** adds destruction gameplay to areas that are already built. B items add no
  new island pieces, so on those days `build.mp4` replays the newest Phase A item.
- Ground tiles and other flat pieces can steer the build clip with the metas `build_order`, `build_drop`
  (negative = rises) and `build_spin` (see `scripts/island.gd`). Use `Town.is_road()` / `Town.is_lawn()` /
  `Island.on_land()` to keep new things off the streets and out of the sea.
- Everything is modelled in GDScript (no downloaded models). Sounds or textures from the local AI studio
  go in `assets/REQUESTS.md` / `assets/PROVENANCE.md`.
- Anything that looks fake on screen (objects passing through each other, motion that ignores physics)
  is a bug and gets fixed before new content.
- One item = one day. If an item turns out bigger, split it into two lines before starting.

## Fix first (looks fake on screen)

- [x] Rewind: for about 0.25 s the crane rope floats free of the boom and the ball; redraw it from both ends every frame (v0.3.4)
- [x] A palm next to the lifeguard tower touches its roof; moved about 6 m along the beach (v0.3.4)
- [ ] Flying glass looks like bright paper confetti after dark: smaller slivers, darker at night, only a glint
- [ ] Broken windows are flat black ovals: show a dark room with jagged glass at the edges
- [ ] Night blast: the light at the foot of the tower outlives the fireball by about 0.4 s; keep some embers burning under it

## Phase A: Build the island

- [x] A01 Ground and roads — the grid floor, two crossing streets with yellow lines, sidewalks, zebra crossings and the lawn plot (v0.1.0)
- [x] A02 Glass tower — a 7-storey tower of 266 breakable blocks with 140 glass windows on the central plot (v0.3.0)
- [x] A03 Crawler crane — a yellow lattice crane on tracks with a wrecking ball on a steel rope (v0.1.0)
- [x] A04 Street trees and parked cars — 12 low-poly trees and 5 parked cars along the streets (v0.1.0)
- [x] A05 Background blocks — six plain apartment blocks around the edge (placeholders, replaced in A15) (v0.1.0)
- [x] A06 Ocean and coastline — the flat grid becomes an island: a ring of sand around the town and turquoise water with gentle waves out to the horizon (v0.3.2)
- [x] A07 Palm trees and beach — palms along the beach, sun umbrellas, a lifeguard tower and a wooden boardwalk (v0.3.3)
- [x] A08 Coastal road and street lamps — a road around the island's edge joining the streets, 56 lamp posts that light up when night falls (N key), traffic lights at the crossings (v0.3.4)
- [ ] A09 Water mains — X-ray view (X key) shows blue water pipes under every street, joined at valves, fed by a pumping station by the shore
- [ ] A10 Water tower — four steel legs with cross braces and a round tank, piped into the water mains
- [ ] A11 Sewers and storm drains — grey sewer pipes under the streets with manholes and drain grates on top, running out to the sea
- [ ] A12 Power station and cables — a small power station with transformers, yellow cables under downtown in X-ray, poles with sagging wires on the coast road
- [ ] A13 Gas network — orange gas pipes under the streets, a round gas holder tank and a meter box at every building
- [ ] A14 Gas station — canopy on four pillars, two fuel pumps, a kiosk and a price sign, fed by the gas network
- [ ] A15 Downtown skyline — replace the background blocks with three breakable glass high-rises of different heights
- [ ] A16 Beach hotels — two curved hotel towers facing the sea, rows of balconies, a pool deck
- [ ] A17 Row of shops — four two-storey shops with glass fronts, striped awnings and big signs
- [ ] A18 Harbor — a concrete pier, a container stack, a small harbor crane and moored boats
- [ ] A19 Volcanic hill — a green hill on the island's far side with a winding road and a tunnel through it
- [ ] A20 Houses on the hill — small houses with pitched roofs and gardens along the hill road
- [ ] A21 Bridge to the islet — a concrete road bridge on piers to a small rocky islet with a lighthouse
- [ ] A22 Town square — a paved square with a clock tower, flower beds and a fountain fed by the water mains
- [ ] A23 Parking garage — three open concrete decks with ramps and parked cars inside
- [ ] A24 Airstrip — a short runway along the coast with a control tower and a parked plane

## Phase B: Wreck it

- [ ] B01 Damage score — every broken link, window, pipe and car adds money to a "DAMAGE $" counter on screen
- [ ] B02 Water main burst — a broken pipe shoots a geyser and the street floods around it
- [ ] B03 Gas line chain reaction — a broken gas pipe leaks; a spark sets it off and the blast runs along the pipe from building to building
- [ ] B04 Blackout — cut the power cable and the district's lights go dark, block by block
- [ ] B05 Car crush — cars crumple when hit, glass pops and the alarm goes off
- [ ] B06 Shopfront smash — shop glass shatters, awnings tear, signs drop to the street
- [ ] B07 Gas station fireball — a hit pump catches fire, then the canopy blows
- [ ] B08 Water tower topple — cut a leg and the tower falls, the tank bursts into a wave
- [ ] B09 Bridge collapse — the deck cracks and drops into the sea when overloaded or hit
- [ ] B10 Domino skyline — falling high-rises knock their neighbours over
- [ ] B11 Tsunami — a wave rolls in from the ocean and pushes through the beach hotels
- [ ] B12 Timed charges — place charges on columns and set them off in sequence
- [ ] B13 Bulldozer — drive a bulldozer through walls, cars and fences
- [ ] B14 Missions — "bring the tower down in 3 hits" style goals with 1–3 stars
- [ ] B15 Slow-motion replay — after a big collapse, replay the best moment in slow motion
- [ ] B16 Mission select — pick an area and a mission, best score per mission is saved
