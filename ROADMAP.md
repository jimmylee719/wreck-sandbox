# Roadmap

One small item per day. The daily build takes the **first unchecked item from the top**, builds it,
checks it off with the version it shipped in, and records the release media.

How an item is written: `- [ ] A06 Name — what you'll see on screen`.
When it ships: `- [x] A06 Name — what you'll see on screen (v0.4.0)`.

Rules for the daily build:
- **Phase A (Build)** adds one part of the town. Every visible node it adds is tagged with its id:
  `Town.tag(node, "A06")`. That's how the build recording (`build.mp4`) finds today's pieces and drops
  them into place one by one. Build parts from many small blocks where it makes sense: more pieces
  means a better build clip, and more to wreck later.
- **Phase B (Wreck)** adds destruction gameplay to areas that are already built. B items add no
  new town pieces, so on those days `build.mp4` replays the newest Phase A item.
- Everything is modelled in GDScript (no downloaded models). Sounds or textures from the local AI studio
  go in `assets/REQUESTS.md` / `assets/PROVENANCE.md`.
- One item = one day. If an item turns out bigger, split it into two lines before starting.

## Phase A: Build the town

- [x] A01 Ground and roads — the grid floor, two crossing streets with yellow lines, sidewalks, zebra crossings and the lawn plot (v0.1.0)
- [x] A02 Glass tower — a 7-storey tower of 266 breakable blocks with 140 glass windows on the central plot (v0.3.0)
- [x] A03 Crawler crane — a yellow lattice crane on tracks with a wrecking ball on a steel rope (v0.1.0)
- [x] A04 Street trees and parked cars — 12 low-poly trees and 5 parked cars along the streets (v0.1.0)
- [x] A05 Background blocks — six plain apartment blocks around the edge (placeholders, replaced in A17) (v0.1.0)
- [ ] A06 Street lamps and traffic lights — lamp posts along both streets and traffic lights at the crossing, lamps glow softly
- [ ] A07 Row of shops — four two-storey shops on the north street, glass shopfronts, striped awnings, big signs
- [ ] A08 Gas station — canopy on four pillars, two fuel pumps, a small kiosk and a price sign
- [ ] A09 Water tower — four steel legs with cross braces and a round tank on top, next to the shops
- [ ] A10 Park — fenced lawn with paths, benches, a fountain and a few more trees
- [ ] A11 River and bridge — a strip of water along the east edge and a concrete road bridge with railings across it
- [ ] A12 Row of houses — three small brick houses with pitched roofs, chimneys and front gardens on the south street
- [ ] A13 Parking garage — three open concrete decks with ramps and parked cars inside
- [ ] A14 Construction site — scaffolding around a half-built concrete frame, stacked materials and a tower crane
- [ ] A15 Billboards and bus stop — a big billboard on stilts, a bus shelter with a bench, a parked bus
- [ ] A16 Power line — wooden poles with sagging wires along the west street, a transformer box
- [ ] A17 Skyline — replace the background blocks with real breakable buildings of different heights
- [ ] A18 Town square — a paved square with a clock tower, flower beds and a statue

## Phase B: Wreck it

- [ ] B01 Damage score — every broken link, window and car adds money to a "DAMAGE $" counter on screen
- [ ] B02 Car crush — cars crumple when hit, glass pops and the alarm goes off
- [ ] B03 Shopfront smash — shop glass shatters, awnings tear, signs drop to the street
- [ ] B04 Gas station chain reaction — a hit pump catches fire, then the canopy blows in a fireball
- [ ] B05 Water tower topple — cut a leg and the tower falls, the tank bursts into a splash
- [ ] B06 Bridge collapse — the deck cracks and drops into the river when overloaded or hit
- [ ] B07 Timed charges — place several charges on columns and set them off in sequence
- [ ] B08 Bulldozer — drive a bulldozer and push through walls, cars and fences
- [ ] B09 Domino street — falling buildings knock their neighbours over
- [ ] B10 Missions — "bring the tower down in 3 hits" style goals with 1–3 stars
- [ ] B11 Slow-motion replay — after a big collapse, replay the best moment in slow motion
- [ ] B12 Mission select — pick an area and a mission, best score per mission is saved
