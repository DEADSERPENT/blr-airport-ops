# BLR Airport Ops

A top-down airport operations game set at Kempegowda International Airport, Bengaluru.
Built with Godot 4.7 by **Deadserpent Studios**.

You are the Duty Manager in the Airport Operations Control Centre. Clear arrivals onto the two
real parallel runways, pick stands, keep ground crews busy, send departures out and survive
monsoon storms, winter fog, bird activity, VIP movements, wind shifts and emergencies.

## Run
Open the project in Godot 4.7 and press F5, or run `godot --path .`

## Modes
- **Story mode**: seven chapters with briefings and dialogue, unlocked in order.
- **Free play**: seven shift presets with difficulty and assist options.
- **Upgrades**: credits earned in either mode buy crews, stands and tools.

## Map data
`data/blr_osm.json` is OpenStreetMap data (c) OpenStreetMap contributors (ODbL):
runways, taxiways, aprons, terminals, stands and gates of BLR.

## Layout
- `scripts/sim.gd` headless simulation (flights, runways, crews, weather, scoring)
- `scripts/dispatcher.gd` Auto-Dispatch (assist mode and the end-of-shift reference run)
- `scripts/airport.gd` OSM loader and taxi routing graph
- `scripts/shifts.gd` presets and story chapters
- `scripts/map_view.gd`, `airfield_layer.gd`, `weather_fx.gd` rendering
- `scripts/hud.gd`, `ui_kit.gd`, `g_button.gd`, `screens/` interface
- `tests/` headless tests: `godot --headless --path . --script res://tests/sim_test.gd`
