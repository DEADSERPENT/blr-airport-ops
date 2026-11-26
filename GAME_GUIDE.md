# BLR Airport Ops: Game and Engine Reference
*A Deadserpent Studios game. You are the Duty Manager of Kempegowda International Airport, Bengaluru.*

This document explains how the whole game works: what the player does, how the simulation core runs, how time and
rendering are handled, how each mode and level is configured, and which numbers to change to tune it.
Everything here is taken from the code in `scripts/`; file names are given so each part can be found.

---

## 1. The game in one minute
Aircraft arrive on a timetable. You decide **which runway** each one lands on and (optionally) **which stand** it parks at.
While parked, shared ground crews (buses, baggage trains, fuel trucks) turn the aircraft around and a tug pushes it back.
When the turnaround is finished the flight is **READY** and waits for **you** to give it a departure runway.
Two parallel 4 km runways are the bottleneck, and storms, fog, birds, VIPs and emergencies make them tighter.

You are scored on **on-time performance, passenger satisfaction, safety and revenue**. Credits earned buy upgrades that carry
into every later shift. Story Mode teaches the job chapter by chapter with scripted shifts; Free Play runs on the real clock, the real weather and the real calendar crowd, and lets you pick the shift type, difficulty and assist level.

---

## 2. Architecture at a glance

| Layer | Files | Job |
|---|---|---|
| **Simulation core** (no graphics, runs headless) | `sim.gd`, `airport.gd`, `dispatcher.gd`, `shifts.gd`, `challenges.gd` | Flights, runways, stands, crews, weather, events, scoring, routing |
| **Game controller** | `main.gd`, `game.gd` (autoload) | Screen flow, shift start/end, the time loop, profiles, credits, settings, saves |
| **Rendering** | `map_view.gd`, `airfield_layer.gd`, `weather_fx.gd`, `render3d.gd`, `icon_models.gd` | The live airfield, aircraft, ground texture, weather overlays |
| **Real world** | `live_data.gd`, `blr_calendar.gd`, `screens/weather_wait_screen.gd` | Real clock, real weather, festival and crowd calendar for free play |
| **Interface** | `hud.gd`, `ui_kit.gd`, `g_button.gd`, `g_slider.gd`, `g_toggle.gd`, `glass_blur.gd`, `screens/*` | HUD panels, menus, widgets |
| **First-run guide** | `coach.gd`, `ready_card.gd` | The guided first shift and the "Shift Ready" start card |
| **Audio** | `sfx.gd`, `sound_levels.gd` | Procedural effects (touchdown, take-off roar, pushback tug, departure chime, challenge fanfare), engines, weather, music; every effect is balanced to a measured loudness |
| **Tests** | `tests/*.gd` | Headless balance, fairness and fuzz tests; in-game key tests in `main.gd` |

**Design rule:** `Sim` knows nothing about drawing. The map and HUD only *read* it and send commands back
(`cmd_clear_arrival`, `cmd_clear_departure`, `cmd_set_stand`, `cmd_expedite`, `cmd_patrol`). That is why the same
simulation can run headless for tests, for the menu background, and for the end-of-shift "You vs Auto-Dispatch" replay.

**Data:** `data/blr_osm.json` (OpenStreetMap): the real runways, taxiways, aprons, terminals, stands, gates and hold points.
`airport.gd` loads it and builds an A* graph of taxiway nodes, so aircraft taxi along the real BLR taxiway network.

---

## 3. Time: how a shift is paced

### 3.1 Game clock vs real clock
The sim advances in game seconds. Each frame `main.gd` converts real time to game time:

```
game_seconds_this_frame = real_delta * Game.time_scale() * ramp
```

- `Game.time_scale()` is the player's **Game pace** (Settings): **Relaxed 4**, **Standard 7** (default), **Brisk 11** game seconds per real second.
- There is **no fast-forward and no pause/play button**. Earlier builds had 1x/2x/4x; they made flights blur past, so a single steady pace replaced them.
- `SPACE`, `ESC`, `MENU` (or controller `Start`/`Back`) open the **pause menu** and hold the clock.
- The sim is stepped in chunks of at most 0.5 game seconds (`Sim.step(dt)`), with at most 48 chunks per frame, so a slow frame can never skip logic.
- Example at Standard: a 150 minute shift lasts about 21 real minutes; a landing from final approach takes about 5 real seconds; a turnaround of 45 to 70 game minutes is 6 to 10 real minutes.

### 3.2 A calm start
1. When a shift loads, the clock is **held** and a **Shift Ready** card shows the shift name, clock, expected arrivals and the first arrival time.
   The map stays fully usable so you can look around. Press **START** (`Enter`/`Space`/controller `A`).
2. Time then **eases in** over 3 real seconds (`ramp` goes 0 to 1 with a smoothstep). The same ease happens after resuming from pause.
3. The schedule itself leaves room: **no arrival is scheduled before 14 game minutes** (`first_min`, chapter 1 uses 9, the guided first shift 5),
   and arrivals are at least **100 s apart**. Aircraft appear 5.5 minutes before their scheduled arrival, so the first one calls in roughly 8 to 9 game minutes in.

### 3.3 Frozen time
The clock is also held while the first-run guide is explaining something (`coach.freeze`), and while any menu is open.

---

## 4. The simulation core (`sim.gd`)

### 4.1 One step
`Sim.step(dt)` runs these phases in order:

1. advance `t`; start/end scheduled **events** (weather, birds, VIP, ...)
2. **spawn** flights whose `spawn_t` has arrived
3. update **weather** (storm and fog ease toward their targets)
4. collect aircraft currently on the ground (for collision avoidance)
5. **arbitrate runways**: decide which holding aircraft may start final approach
6. update every flight (movement and state changes)
7. **ground operations**: turnaround stages, crew allocation
8. **fuel checks** for airborne aircraft
9. every 3 s, if Auto-Dispatch is on, let the **Dispatcher** act
10. cull finished flights; finish the shift when `t >= dur`

### 4.2 Flight state machine
```
PENDING -> INBOUND -> HOLDING -> FINAL -> ROLLOUT -> TAXI_IN -> PARKED -> READY
        -> PUSHBACK -> TAXI_OUT -> HOLD_SHORT -> LINEUP -> TAKEOFF -> CLIMB -> DONE
```

| State | What happens | Who triggers the next step |
|---|---|---|
| **INBOUND** | Appears about 7.5 km out, 1,500 m altitude, flies to the hold fix. Fuel burns the whole time. | Arrives at the hold circle |
| **HOLDING** | Orbits the hold fix (radius 1.2 km, 100 m/s). Costs satisfaction and fuel every minute. Waits for **your clearance**. | You (or Auto-Dispatch) clear it to a runway |
| **FINAL** | Flies to the final-approach fix 3.2 km out, then descends on a roughly 3 degree glide, easing from 78 to about 69 m/s. | Runway arbitration lets it start; it lands if the runway is free at 300 m past the threshold |
| **Go-around** | If the runway is closed (birds) or occupied on short final, it climbs back to INBOUND. **Safety -3.** | Automatic |
| **ROLLOUT** | Decelerates to 11 m/s and leaves at a planned exit taxiway (rapid exits vacate sooner). Arrival is scored here. | Reaches its exit |
| **TAXI_IN** | Follows the A* taxiway route to its stand at 14 m/s (30% slower in fog), slowing for turns and giving way to traffic. | Reaches the stand |
| **PARKED** | Two parallel turnaround tracks run (see 4.5). | Both tracks finish -> READY |
| **READY** | Turnaround complete. Waits for you. | You clear a departure runway |
| **PUSHBACK** | Needs a free **tug**. About 150 s: the tug hooks up, then the aircraft physically backs out of the stand. | Timer completes |
| **TAXI_OUT / HOLD_SHORT** | Taxis to a runway entry, queues at the hold point. | Runway clear and spacing respected |
| **LINEUP** | Rolls onto the runway and aligns (about 9 s). | Aligned |
| **TAKEOFF** | Accelerates at 2.4 m/s^2 to rotation speed 78 m/s. Departure scored here. | Reaches rotation speed |
| **CLIMB** | Climbs away and leaves the map. | Automatic |

### 4.3 Runways and separation
- Two parallel runways, directions swap on a **wind shift** (09/27 or 27/09) once both are clear.
- Each runway tracks `reserved` (an aircraft on final), `occupant`, `sep_until` (spacing timer) and `closed_until`.
- **Spacing after a landing: 22 s. After a takeoff: 28 s.** Multiplied by `1 + 0.7*storm + 0.5*fog`.
- Arbitration picks the best-ranked cleared holder per runway: emergency first (+1000), then priority (expedite), then time in hold,
  then earliest clearance. It starts final only if the runway will be free by the aircraft's estimated arrival.
- **VIP on final or rollout** blocks all other runway use. **Airshow** blocks all arrivals from starting final.
- A departure may line up only if the runway is free, spacing is satisfied, it is first in the queue, and no arrival lands within 80 s.

### 4.4 Stands and routing
- Stands come from the OSM data (`stand_order`); a shift opens the first `stands` of them (+6 per Terminal 2 upgrade level).
- **Contact** stands have a jet bridge and need no buses. **Remote** stands need a bus for deboarding and boarding and cost 4 satisfaction points.
- On clearance the game reserves the best free stand (nearest, preferring contact) or the stand you clicked. You can reassign any time until it reaches the stand.
- Taxi routes are A* paths on the taxiway graph, replanned on a runway direction change.
- Ground collision avoidance: an aircraft yields to one directly ahead. Waiting in a queue costs nothing; a 40 s head-on standoff or a 5 minute gridlock is broken by force, and a too-close pass costs **safety -1.5**.

### 4.5 Turnaround and crews
Two tracks run in parallel; the flight is READY when both finish.

| Track | Stages (seconds, narrow-body) | Crew needed |
|---|---|---|
| **Passenger** | DEBOARD 360 (540 remote), CLEAN 300, BOARD 540 (660 remote) | Bus at remote stands only |
| **Ground** | UNLOAD 480, FUEL 600, LOAD 420 | Baggage train (unload, load), fuel truck (fuel) |

Wide-bodies take **1.5x**, turboprops **0.7x**. Shared pool: **3 buses, 4 baggage trains, 3 fuel trucks, 3 tugs** (plus upgrades).
A stage waits if its crew pool is empty. Waiting parked flights are served in order of departure time (expedited ones first).
**Lightning** stops all outdoor work and remote-stand bus work. **NH44 traffic** slows boarding to 60%.

### 4.6 Fuel
Arrivals burn fuel while INBOUND, HOLDING and FINAL (2,700 to 4,500 s of fuel at spawn).
Warning at 15 min left, **minimum-fuel emergency at 5 min (safety -4)**, exhaustion at 0 (**safety -12**). Emergencies get top priority in arbitration.

### 4.7 Aircraft types
| Type | Class | Pax | Landing fee |
|---|---|---|---|
| A320 / A20N / B738 | narrow | 180 / 186 / 189 | 0.9 / 0.9 / 0.95 |
| A321 | narrow | 222 | 1.1 |
| AT76 | turboprop | 72 | 0.35 |
| B77W / A333 / B789 | wide-body | 340 / 290 / 290 | 3.6 / 3.0 / 3.0 |
| B38M (737 MAX) | narrow | 178 | 1.0 |
| A359 (A350) | wide-body | 300 | 3.2 |
| E190 | narrow, regional | 100 | 0.5 |

Each type has its own silhouette (wing sweep, engine size and position: the E190 has rear-mounted engines, the A350 a strongly swept wing). Airlines are weighted (IndiGo, Air India, Akasa, Alliance, international carriers and more). `intl_bias` in a shift raises the international share.

---

## 5. Schedule and events

### 5.1 Schedule generation (`_gen_schedule`)
- Arrivals = `arrivals_per_hr * hours * difficulty`.
- 30% are spread randomly across the shift; 70% cluster around the shift's **banks** (peaks) using a normal distribution (`[centre minute, spread]`).
- No arrival earlier than `first_min` (default 14 min), and at least 100 s apart.
- Departure time = arrival + turnaround (45 min narrow, 70 wide, 35 turboprop) + 0 to 15 min.
- `parked` aircraft are already on stands at shift start, part-way through their turnaround.
- The seed is fixed per chapter and per free-play run, so the "You vs Auto-Dispatch" replay sees the identical schedule.

### 5.2 Events (`_gen_events`, `_start_event`)
| Event | Effect | What to do |
|---|---|---|
| **Thunderstorm** | Ramp closed at the peak (no fuelling, loading, buses); spacing +70% | Push departures out before it hits |
| **Fog** | Taxi 30% slower; spacing +50% | Do not push the runways |
| **Birds** | One runway closes (default 4 min; 90 s with Bird Patrol) | Use the other runway or dispatch the patrol (reopens in 45 to 90 s) |
| **Wind shift** | Runways swap direction when clear | Expect a short lull |
| **Aero India / airshow** | No arrival can be cleared; they hold | Clear departures; clear the queue when it ends |
| **VIP** | Runways reserved for it while on final (deadline about 18 min) | Time departures around it |
| **Medical emergency** | MAYDAY: land within 15 min or **safety -8** | Clear it immediately |
| **NH44 traffic** | Boarding at 60% | Keep stands moving |
| **Fuel truck fault** | One fuel truck out of service | Plan stand time |

Storm and fog warn ahead of time (10 minutes, +6 with Weather Radar); wind, airshow and VIP warn 5 minutes ahead.
Shifts can list fixed events, or set `rand_events` to generate about 1.6 events per hour (scaled by difficulty) at least 22 minutes apart.

---

## 6. Scoring

Computed live in `score_now()` and shown in the top bar.

| Score | Weight | How it is computed |
|---|---|---|
| **On-time** | 35% | Arrivals and departures within **15 min** of schedule, counting flights already overdue |
| **Safety** | 30% | Starts at 100. Go-around -3, taxi conflict -1.5, min-fuel emergency -4, fuel exhaustion -12, missed emergency/VIP -8 |
| **Satisfaction** | 20% | Per arrival: 100 minus lateness (0.8 per min), time held (0.9 per min), 12 per go-around; per departure: lateness (0.7 per min); remote stand -4 |
| **Revenue** | 15% | Landing fees + passengers x 0.0045 per departure, minus penalties for flights over an hour late; target = 14 per hour x difficulty |

**Grade:** S 90+, A 80+, B 68+, C 55+, otherwise D.
**Credits** = overall x 1.3 + revenue x 0.5 (see 9.9 for multipliers).

### You vs Auto-Dispatch
At the end of every shift the game replays your exact schedule with Auto-Dispatch (reaction delay 0) and shows both score sets side by side.

---

## 7. Auto-Dispatch (`dispatcher.gd`)
A built-in dispatcher with three levels, switchable any time from the top bar:
- **OFF**: you do everything.
- **DEPARTURES**: clears READY flights to the best departure runway (when a tug is free).
- **FULL**: also clears arrivals (when a stand is free).

Runway choice uses a load score: aircraft cleared to it (1.0 each, final/rollout 0.7, departing 0.8), a large penalty for a closed runway,
and for departures the taxi distance to the runway. Assist levels pay fewer credits in Free Play (see section 9).
The same code, with an optional human-like reaction delay (`auto_react`), produces the reference run and the fairness tests.

---

## 8. Rendering

### 8.1 The map (`map_view.gd`)
- A `Node2D` with a `Camera2D`. Mouse wheel zooms around the cursor, drag pans, `Home` refits. The controller's sticks pan and zoom.
- **Two ground layers:** zoomed out, the static airfield (taxiways, aprons, runways, buildings, lights) is **baked once into textures**;
  zoomed in past 0.52 the sharp vector layer (`airfield_layer.gd`) takes over. This keeps hundreds of draw commands out of every frame.
- **Aircraft** are drawn per frame from shaded meshes with a drop shadow that grows with altitude. Aircraft scale up slightly with altitude (nearer the camera).
- **Runway state** is a coloured wash: green = reserved for a landing, amber = occupied, red hatching = closed. The approach path is drawn faintly from each runway threshold.
- **Markers, not circles:** selected aircraft and those needing action get **corner brackets** (amber/red pulse for needing action, white for selected).
  Stands are small squares (orange = contact, blue = remote); a green pulsing bracket marks free stands for a selected arrival.
- **Terminals:** Terminal 2 is drawn as the "terminal in a garden" (green garden court, teal roof edge); Terminal 1 has a glass spine and a warm red edge. The VIP and cargo buildings keep their own labels.
- **Visual rewards:** a note floats up from each aircraft that lands ("LANDED") and from each departure ("DEPARTED ON TIME" in green, "DEPARTED LATE" in amber).
- **Taxiways:** each taxiway has a pale shoulder, a dark edge band and the asphalt, with a bold yellow centreline, so the network stays crisp against concrete and grass.
- **Ground vehicles:** drawn with their own shapes in airport ground-equipment colours: a yellow tug with a beacon and towbar, a white bus with a blue stripe and windows, an orange baggage tractor pulling two grey carts, a red fuel truck with a silver tank and stripe. Zoomed out they are drawn larger than life so they are still recognisable at normal zoom.
- **Motion cues:** airborne aircraft leave a fading **trail**; touchdown leaves two **rubber streaks** and a light puff of **tyre smoke**; pushback physically moves the aircraft out of its stand with service vehicles around it.
- Selecting a holding flight shows its dashed hold orbit; selecting any flight draws its taxi route.
- **Labels:** the selected flight and any flight needing action always keep a full label (with an "AWAITING CLEARANCE" or "READY FOR PUSHBACK" line); the rest get compact labels. Labels are placed so they never overlap (above, below, or to the left, with a connector line); in a crowded apron an ordinary aircraft whose label has nowhere to go is left unlabelled until the player zooms in. The traffic board carries the full detail.

### 8.2 Ground texture (`weather_fx.gd`, `BACKDROP` shader)
The grass is a world-space shader behind everything, so it scrolls correctly with the camera:
- broad colour drift between lush and tired grass, plus sun-dried straw patches and bare red-brown soil (as around real BLR)
- wide **mown stripes** with soft edges, like a maintained airfield (kept subtle so they do not compete with the taxiways)
- **blade detail** sized in screen pixels (streaky grain, fine blade speckle, clumps) that fades in as you zoom closer
- a greyer palette during rain and fog

### 8.3 Weather and day/night
`WeatherFX` draws rain streaks, fog and lightning flashes over the map, darkens for storms, and tints the world warm at dawn and dusk.
Night turns on runway edge lights, taxiway lights and aircraft nav lights and landing lights (`night` level from `hour_of_day`).

### 8.4 HUD (`hud.gd`)
Four frosted-glass panels over the map:
- **Top bar:** clock and shift name, the four scores with meters, weather chip and runway pair, Auto-Dispatch and MENU. A thin bar tracks shift progress.
- **Traffic board (right):** one flight strip per flight, grouped **Action needed / Arriving / On stand / Departing**, with tabs. Each strip has three lines:
  call sign (with MAYDAY, VIP and PRIORITY badges) and scheduled time; airline and type on the left and a **filled status pill** on the right (AWAITING CLEARANCE, READY · PUSHBACK, WAITING · FUEL, TURNAROUND, ...);
  route and stand ("BLR → DEL · Bay 23") with a labelled progress bar ("FUEL 42 MIN" for an arrival in the hold, "73% DONE" for a turnaround). Strips that are waiting on the player get a warm amber wash; emergencies a red one.
- **Interface modes:** **Beginner** hides the crews panel and the routine status messages (warnings and confirmations still show, the hint is always on); **Standard** is the full layout; **Advanced** adds runway separation and hold totals to the Ops panel.
  Set in Settings (**Interface**) or press `H` during a shift. The guided first shift always shows everything it explains, whatever the setting.
  **First-time default:** when the guide ends, a new player is switched to Beginner (with a message saying `H` shows every panel), unless they have already chosen a mode.
- **Ops panel (bottom left):** runway status, crew pool usage (waiting counts), expedite tokens, free stands.
- **Aircraft panel (bottom centre):** adapts to what the selected flight needs.
  - *Nothing selected:* hidden, so the map is clear.
  - *Compact (74 px):* a flight that needs no decision (turnaround, taxiing, already cleared) gets a two-line bar: call sign, airline, type, passengers, route, and its status, for example "TURNAROUND · PASSENGER 3/3 · GROUND 2/3". It shows what a turnaround is **waiting for**, such as "WAITING: NO FUEL TRUCK AVAILABLE" (and "ONE IS OUT OF SERVICE" when a truck is broken), so a delay always has a reason.
  - *Full (198 px):* opens by itself when the flight needs a decision (an arrival awaiting clearance, a ready departure), with LAND / DEPART per runway, AUTO and EXPEDITE, and the two turnaround tracks (passenger: deboard, clean, board; ground: unload, fuel, load).
  - Click the bar, or press `V`, to keep it open or closed. The guide always shows it full.
- **Notifications (top left):** short-lived updates, at most **two on screen** (340 px wide); the rest wait in a queue ("+3 more"). Routine messages last about 6 seconds, warnings 8. A **critical alert** (red) shows at once, jumps the queue, pushes out the oldest routine message if the stack is full, and stays 16 seconds. Beginner mode hides routine messages entirely.
- **NEXT ACTION prompt (top of the map, to the right of the notifications):** a separate panel headed "NEXT ACTION" with one sentence and the keys on a second line, in priority order: a MAYDAY first, then the arrival that has waited longest, then a ready departure
  ("Clear AI 1072 to land." / "TAB selects it · then Q / E"; once selected: "Q / E choose a runway · ENTER lets the game choose · F expedite"). During restricted airspace it says arrivals must hold. It disappears when nothing needs you; always on in Beginner, optional otherwise (Settings > **Next-action hints**).
- **Plain runway status:** the Ops panel says AIRCRAFT ON FINAL, OCCUPIED, AIRCRAFT SPACING (with the seconds left), ARRIVALS HELD or CLOSED: BIRDS ON RUNWAY, instead of internal state names.
- **Indicators:** off-screen flights that need action get edge arrows you can click.

---

## 9. Progression, modes and levels

### 9.1 Profiles and saving (`game.gd`)
- First launch asks for a name and avatar colour and creates a **profile** (40 starting credits). Up to 8 profiles per install; each has its own credits, upgrades, story progress, rank, achievements and history. Settings are shared.
- Saves go to `profiles.json` in the user folder with a `.bak` backup; writes use a temp file and swap so a crash cannot lose progress. Test and debug launches use a separate dev store.
- **Rank** from XP (each shift adds its rating, a first clear adds 40): Trainee Controller 0, Ramp Coordinator 150, Duty Manager 450, Senior Duty Manager 900, Operations Chief 1,600, AOCC Director 2,600.
- **Achievements:** On The Board, Gold Standard, Spotless, Storm Chaser, VIP Treatment, The Chair, Century, Frequent Flyer, Chaos Theory, Investor, Senior Duty Manager.

### 9.2 The guided first shift
On a brand-new install, after the name screen and welcome scene the game goes **straight into a guided first shift** (story chapter 1) and the guide
runs **on the real game screen**, not a separate page (`coach.gd`). It dims everything except the part being explained and shows a callout saying what it is and how to use it:

1. the airfield and runways, 2. stands, 3. clock, 4. the four scores, 5. weather and runway pair, 6. Auto-Dispatch and Menu, 7. traffic board, 8. ground crews, 9. control panel,
then it **waits for the first real arrival** and asks you to 10. **select it**, 11. **clear it to land**, 12. watch it land, taxi and turn around, 13. learn departures.

The clock is held during explanations. Steps that need an action advance only when you really do it. `Enter`/`Space`/`NEXT` moves on; `Esc` or **Skip Guide** ends it.
It runs once per install (a flag in settings); players who already finished shifts never see it. **Main menu > How to play** replays it; **Pause > Controls and legend** shows the static key reference.

### 9.3 Story Mode: "The Chair"
Seven chapters unlock in order. Each has an intro dialogue, a briefing (forecast, objectives), the shift, a debrief dialogue and a pass/fail goal (**overall rating AND safety**).

| # | Chapter | Start | Length | Traffic/hr | Stands | Pressure | Goal (rating / safety) |
|---|---|---|---|---|---|---|---|
| 1 | **First Light** | 06:00 | 120 min | 11 | 20 | Light traffic, one bird closure. Teaches the board | 55 / 60 |
| 2 | **Evening Bank** | 18:00 | 140 min | 15 | 22 | Peak departures, NH44 jam, medical emergency | 64 / 75 |
| 3 | **Monsoon Night** | 17:30 | 150 min | 14 | 22 | Thunderstorm closes the ramp, birds, west runway direction | 68 / 72 |
| 4 | **Aero India** | 07:00 | 150 min | 14 | 24 | Restricted airspace, two VIPs, international mix | 68 / 68 |
| 5 | **Winter Fog** | 05:30 | 150 min | 16 (x1.1) | 24 | Dense fog, fuel truck breakdown, late emergency | 78 / 80 |
| 6 | **Festival Rush** | 15:30 | 160 min | 19 (x1.15) | 22 | Crowds, NH44, random disruptions | 82 / 85 |
| 7 | **The Long Night** | 20:00 | 180 min | 15 (x1.15) | 26 | Storm, medical flight, VIP, wind shift, fuel fault, birds | 72 / 70 |

**Story twists.** Every chapter has one scripted surprise at a fixed minute. The shift pauses for a short radio exchange (the chapter's characters, with their own lines), then the effect is in play. The effects run inside the simulation, so the balance and fairness tests include them.

| # | Twist | Minute | Effect |
|---|---|---|---|
| 1 | A Second Chance | 30 | The Priority Desk adds one expedite token |
| 2 | FOD on the Runway | 55 | The second runway closes for 4 minutes (sweep) |
| 3 | Chennai Diversions | 60 | Two low-fuel diversions arrive and should be cleared first |
| 4 | The Minister Is Early | 45 | The VIP flight is brought forward |
| 5 | Localiser Fault | 70 | The first runway closes for 6 minutes (ILS fault) in the fog |
| 6 | Charter Surge | 50 | Three wide-body festival charters arrive together |
| 7 | Lights Out | 110 | Airfield lighting fails on the first runway for 5 minutes and a low-fuel diversion arrives, on top of the chapter's storm, medical flight and VIP |

Each win and lose debrief refers to the twist. Defined in the chapter's `cfg.twist` in `shifts.gd` (`at`, `title`, `effects`, `lines`); effects are applied by `Sim._apply_effect`.

Characters: **Meera Rao** (shift lead, warm and steady), **Capt. Arjun Menon** (tower, dry and precise), **Ravi Kumar** (ramp chief, protects his crews),
**Dr. Kavya Shetty** (airport director, formal). Win and lose debriefs differ per chapter. Chapter 1 also gives short in-shift tips if you replay it without the guide.

### 9.4 Free Play
Free Play runs on the **real world**. Only Story chapters are scripted. Pick a shift type, a difficulty and an assist level; the game then reads the weather over the airport and builds the shift for this exact moment.

| Shift type | Tag | Length | What it is |
|---|---|---|---|
| Steady Flow | Easy | 150 | A calm shift, a bird closure and an NH44 jam |
| Peak Hours | Medium | 150 | Heavy traffic (x1.2), medical emergency, NH44, birds |
| International Wave | Medium | 150 | Mostly wide-bodies and long-haul, fuel fault, emergency |
| VIP Visit | Hard | 160 | Restricted airspace and two VIP movements |
| Equipment Faults | Hard | 150 | Fuel truck breakdown, NH44, emergency, birds |
| Festival Rush | Extreme | 170 | Heavy traffic (x1.3) and random disruptions; its description names the next real festival |
| Bird Activity | Medium | 150 | Three runway closures and an NH44 jam |
| Open Shift | Random | 150 | Random operational disruptions all shift |

**Shift length:** **Quick** 45 game minutes (about 6 real minutes at the Standard pace), **Standard** 90 (about 13 real minutes, the default), or **Full** (the shift type's own 150 to 170 minutes, about 21+ real minutes).
Scripted events keep their relative place in a shorter or longer shift, and the traffic banks are fitted to the window. The Free Play screen shows the expected arrivals and "about N min to play". Keyboard: `L` cycles it.
**Difficulty:** Relaxed (0.85x traffic), Standard (1.0x), Chaos (1.25x). Keyboard: `D` cycles it.
**Assist:** Manual, Departures Auto, or Full Auto. Keyboard: `A` cycles it.
Free Play is fully keyboard-operable: arrows choose the shift, `D` / `A` / `L` set the options, `Enter` starts. On a controller, `LB` cycles difficulty, `X` assist and `RB` length.
Free play earns the same credits and uses the same upgrades. Your best rating per shift type is saved.

### 9.5 What is real in Free Play
Nothing is configured by hand. `Shifts.realize` and `Shifts.apply_weather` fill these in when a shift starts:

| Input | Where it comes from | What it changes |
|---|---|---|
| **Clock** | The computer's clock converted to IST (`LiveData.ist_now`) | The shift clock is set to the exact real time when you press START, so it matches the real clock at that moment; day, night, dawn and dusk lighting follow it. After that, game time runs at the game pace |
| **Weather** | Open-Meteo for the airport's coordinates (`live_data.gd`) | Current conditions start the shift; the next 3 hours are scheduled as events with the usual warning |
| **Wind** | Real wind direction | East half lands on runway 09, west half on 27; a forecast shift becomes a wind-change event |
| **Calendar** | `blr_calendar.gd`, from the real date | Crowd level, extra traffic-jam events, international mix, Aero India |
| **Time of day** | Hourly demand curve for BLR | Arrivals per hour and where the traffic banks fall in the shift window |

**Weather mapping.** Weather codes become the sim's storm and fog levels: drizzle 0.2, rain 0.4, heavy rain 0.65, thunderstorm 1.0 (the ramp closes only above 0.75, i.e. in a real thunderstorm).
Visibility under 1 km or a fog code is full fog; under 4 km is mist (0.35). Partial levels widen runway spacing proportionally (`1 + 0.7*storm + 0.5*fog`) and show as RAIN on the HUD.
A storm or fog that is already there starts the shift and lasts as long as the forecast says it continues. The forecast hours are matched to the clock by their own timestamps.
The HUD weather chip shows the real condition and temperature. Shift types contain no scripted weather, so the weather is always the real one.

**Offline.** The weather is requested once, after you pick a shift, with a 6 second timeout. With no network the shift uses a seasonal estimate for Bengaluru
(monsoon afternoons Jun to Sep, evening showers Oct to Nov, early fog Dec to Jan), fixed for that date, and the briefing says "ESTIMATED (OFFLINE)". Only the airport's coordinates are sent.

**Crowd model (`BLRCalendar.day_info`).** `crowd = 1 + festival + season + weekday`, clamped to 0.8 to 1.6:
- **Festivals** add up to their peak (Diwali 0.38, Dasara 0.34, Christmas 0.25, New Year's Eve 0.28, Ganesh Chaturthi 0.22, Ugadi 0.22, Eid 0.20, Independence Day 0.20, Sankranti 0.20, Onam, Holi, Republic Day, ...)
  scaled by the day: 3 days before 35%, 2 days before 60%, **the eve 100%**, the day 85%, then 80% and 50% for the two days after. The briefing names it ("Eve of Diwali: the big travel day").
  Fixed-date holidays are rules; lunar festivals are tabled for 2025 to 2030 (about a day accurate).
- **Seasons:** year-end holidays (20 Dec to 2 Jan) +0.12, summer holidays (10 Apr to May) +0.08.
- **Weekly pattern:** Monday morning +0.08, Friday evening +0.08, Sunday evening +0.10, Saturday +0.05.
- A festival peak of 0.15 or more adds an NH44 traffic jam; 0.20 or more raises the international share; more crowd means more aircraft already parked at the start; night adds international flights.
- **Aero India:** 10 to 14 February of odd years adds restricted airspace and a VIP movement automatically.
- Arrivals per hour = 13 x average hourly demand over the window x crowd x the shift type's intensity (clamped 5 to 26). Banks sit at BLR's real peaks (07:30, 13:00, 19:00, 22:30) that fall inside the window.
- Random disruptions are operational only (birds, NH44, fuel fault, medical emergency, VIP).

### 9.6 Optional challenges
Every shift, story or free play, lists four optional challenges in the briefing. Each one met adds a flat **+10 credits** after the normal reward and multipliers, and shows as its own line on the results screen:

| Challenge | Condition |
|---|---|
| Smooth Operator | No go-arounds |
| Safety First | Safety 95 or higher |
| Right on Time | On-time 85% or higher |
| Happy Passengers | Satisfaction 90 or higher |

They are defined in `challenges.gd` and checked in `Game.reward_breakdown` against the final scores.

### 9.7 Weekly challenges
Three more challenges that last a week, shown on the Free Play screen ("This week") with a tick when done. Everyone gets the same three in a given week (picked from a pool of seven by the week number); each pays **+40 credits once** that week and shows on the results screen as "Weekly: ...".

| Challenge | Condition |
|---|---|
| Busy Week | 25 or more arrivals in one shift |
| No Waiting | Total hold time under 10 minutes |
| Hands On | Score 80 or more with no Auto-Dispatch |
| Spotless Record | Safety 98 or higher |
| Clockwork | On-time 90% or higher |
| Under Pressure | Score 70 or more on a Hard or Extreme shift |
| Short and Sharp | Score 80 or more on a Quick (45 minute) shift |

Weeks start on Monday. Progress is per profile and resets when the week changes. Defined in `challenges.gd`; paid in `Game.record_result`.

### 9.8 Customise (cosmetic unlocks)
**Main menu > Customise.** Cosmetics change how the airport looks and never how it plays. Each is earned with credits or by an achievement, saved per profile, and you can equip one of each kind (press again to take it off).

| Unlock | Kind | How |
|---|---|---|
| Heritage Livery | Aircraft livery (warm, vintage tails) | 80 credits |
| Neon Livery | Aircraft livery (vivid tails) | 120 credits |
| Monochrome Livery | Aircraft livery (greyscale tails) | Achievement: On The Board |
| Summer Gold | Ground theme (dry golden grass) | 60 credits |
| Monsoon Lush | Ground theme (deep wet green) | Achievement: Storm Chaser |
| Cool Dusk | Ground theme (blue-green) | 100 credits |
| Golden Trails | Aircraft trails | Achievement: Gold Standard |
| Sky Trails | Aircraft trails | 50 credits |

Liveries recolour tails in `map_view.gd` (`Game.livery`), themes replace the grass palette in `weather_fx.gd`, trails recolour the ribbon. Defined in `Game.COSMETICS`.

### 9.9 Credits
`credits = overall x 1.3 + revenue x 0.5`, then:
- **Story:** x0.5 if the goal is missed; a one-time first-clear bonus of **60 + 20 x chapter**.
- **Free Play:** x shift tag (Easy 0.7, Medium 1.0, Hard 1.25, Extreme 1.5), x difficulty (Relaxed 0.8, Standard 1.0, Chaos 1.2), x assist (Manual 1.0, Departures 0.6, Full 0.25).

### 9.10 Upgrades (kept across both modes)
| Upgrade | Levels | Effect |
|---|---|---|
| Passenger Buses | 4 | +1 bus each |
| Baggage Tractors | 4 | +1 baggage train each |
| Fuel Bowsers | 3 | +1 fuel truck each |
| Pushback Tugs | 3 | +1 tug each |
| Terminal 2 Phase 2 | 4 | +6 stands each |
| Rapid Exit Taxiways | 1 | Aircraft vacate the runway sooner (1,500 m instead of 1,900 m) |
| Bird Patrol Unit | 1 | Bird closures last 90 s |
| Weather Radar | 1 | Storm and fog warnings 6 minutes earlier |
| Priority Desk | 2 | +2 expedite tokens each (base 3) |

---

## 10. Controls
| | Mouse | Keyboard | Controller |
|---|---|---|---|
| Select a flight | Click map or board | `Tab` / `Shift+Tab`, `Up` / `Down` | `LB` / `RB` |
| Clear onto runway 1 / 2 | Click the runway or LAND button | `Q` / `E` | `X` / `B` |
| Automatic best choice | AUTO button | `Enter` | `A` |
| Pick a stand | Click a free stand | | |
| Expedite | EXPEDITE button | `F` | `Y` |
| Traffic tab | Click tabs | `T` | D-pad left / right |
| Pause menu | MENU | `Space` or `Esc` | `Start` / `Back` |
| Interface mode | Settings | `H` | |
| Free Play options (on the Free Play screen) | Click the buttons | `D` difficulty, `A` assist, `L` length | `LB`, `X`, `RB` |
| Camera | Wheel zoom, drag pan, `Home` reset | | Left stick pan, right stick zoom |
| Profiles / Career / Customise | Profile chip / CAREER / CUSTOMISE | `P` | |
| Mute | | `M` | |

Settings (shared by all profiles): volumes, music, effects, ambience, fullscreen, large text, frosted glass, reduced motion, **Game pace**, **Interface mode** and **Next-action hints**.

---

## 11. Status and roadmap
An outside design review of this document listed ten priorities. This is where each stands in the actual build.

| # | Priority | Status |
|---|---|---|
| 1 | Simplify the first-time experience | **Done.** Guided first shift on the real game screen, calm start (held clock, Ready card, eased time), plain language |
| 2 | HUD clarity | **Done, then polished.** Next-action prompt, notification queue with critical alerts, adaptive aircraft panel, label placement, Next-action hint, plain runway status and Beginner / Standard / Advanced interface modes (`H` to cycle). Needs real-player confirmation that Beginner is simple enough |
| 3 | Short sessions | **Done.** Quick (about 6 min), Standard (about 13 min) and Full lengths in Free Play. Story chapters keep their fixed lengths (120 to 180 game minutes) |
| 4 | Aircraft and airport visuals | **Done in code, an artist pass would still help.** Realistic ground, trails, rubber marks and smoke, pushback, runway markings, altitude scaling, three new aircraft silhouettes, Terminal 1 and 2 styled differently, landing and departure pop-ups. All art is drawn in code, not hand-made models |
| 5 | Satisfying progression rewards | **Done.** Optional and weekly challenges plus eight cosmetic unlocks (liveries, ground themes, trails). Not done: new airport zones and special aircraft |
| 6 | Story missions and character moments | **Done.** Every chapter has a scripted twist with dialogue and a matching debrief. Not done: new cutscene art or voice |
| 7 | More optional challenges | **Done.** Four per-shift challenges and three weekly ones |
| 8 | Sound and animation polish | **Done.** New pushback tug, departure chime and challenge fanfare; every effect balanced to a measured loudness with no clipping (tested). Not done: a final check by ear on real speakers |
| 9 | Difficulty and fairness with real players | **Automated only.** Headless balance, fairness and fuzz tests pass; no outside playtesting has been done |
| 10 | Performance and bug testing across hardware | **Automated only.** Tested on one machine (NVIDIA RTX 3060 laptop); the `--perftest` benchmark exists but has not been run across hardware |

What is left needs real people and real machines: see the roadmap below.

### Roadmap to release
Work in this order. Do not add new simulation mechanics before these are done; the engine is already deeper than a new player needs.
The experience to build around: *an aircraft is arriving: find it a runway, park it, prepare it, get it flying again.*

| # | Task | Priority | Acceptance criteria | State |
|---|---|---|---|---|
| R1 | **Real-player playtest** (10 to 15 people, mixed ages, no help from the developer) | Critical | Each player finishes the guided first shift unaided; at least 80% clear their first arrival within 3 minutes of the guide ending; confusion points logged; the observed session length matches the Quick / Standard / Full estimates within a few minutes | Not started (needs real people) |
| R2 | **Performance and compatibility testing** | Critical | `--perftest` run on a low-end laptop, an integrated-GPU machine and one 4K display; average frame time under 16.6 ms on the target spec; no crash or stuck aircraft in a full shift on each | Not started (one RTX 3060 laptop only) |
| R3 | **Airport visual upgrade** | High | Terminals recognisable as BLR's Terminal 1 and 2; at least two distinct aircraft silhouettes beyond narrow, wide and turboprop; ground vehicles visibly animated; a short visual reward when a flight departs or a challenge is met | **Done** (E190, B38M and A359 silhouettes; Terminal 1 and 2 styling; landing and departure pop-ups; fanfare on challenges) |
| R4 | **Story twists per chapter** | High | Each of the seven chapters has one unique scripted event with its own dialogue and a distinct debrief; chapter 7 combines storm, medical emergency and VIP; all chapters still pass `story_balance.gd` and `fairness.gd` | **Done** (twists in `shifts.gd`, all seven chapters still pass both tests) |
| R5 | **Cosmetic rewards** | Medium | At least six unlocks (liveries, airport themes, decorations) earned through credits or achievements; none changes simulation numbers; saved per profile | **Done** (eight unlocks; `Game.COSMETICS`; covered by `--profiletest`) |
| R6 | **Audio polish** | Medium | Distinct sounds for touchdown, takeoff, pushback and challenge complete; volumes balanced | **Done** (measured: each effect is scaled to a target RMS with a peak ceiling by `SoundLevels`, covered by `live_test.gd` and `--keytest`). A last listen on real speakers is still worth doing |
| R7 | **More optional challenges** | Medium | A weekly or one-off challenge set beyond the four per-shift ones; shown on the Free Play screen | **Done** (three weekly challenges, +40 credits each) |
| R8 | **Difficulty tuning from playtest data** | Critical (after R1) | Idle player fails, careful player passes, as in `fairness.gd`, and the pass rate among testers on Chapters 1 to 3 is at least 70% | Blocked on R1 |

**HUD and map polish (a second outside review).** Done: label collision handling, notification and prompt separation, the adaptive aircraft panel with waiting reasons, calmer grass stripes, Beginner as the first-time default.
Also done: the traffic strip redesign (status pill, route and stand line, labelled progress bar), real ground-vehicle shapes at normal zoom, and stronger taxiway edges. Remaining visual ideas, none required for release: animated passengers on the apron, per-airline vehicle liveries.

Definition of release-ready: R1, R2 and R8 complete, and R3 and R4 complete or consciously deferred. R3 to R7 are now built; what remains is the work that needs other people and other machines (R1, R2, R8) plus listening tests for R6.

---

## 12. Tuning guide (where the numbers live)
| To change | Edit |
|---|---|
| Real-time speed | `Game.PACES` in `game.gd` (game seconds per real second) |
| Calm start length | `first_min` in a shift config; arrival spacing in `_gen_schedule` in `sim.gd` |
| Spacing between movements | 22 s / 28 s in `_do_rollout` / `_do_takeoff`; storm and fog multipliers in `_sep_mult` |
| Crew counts | `cap` in `sim.gd` |
| Turnaround durations | `_build_turn` |
| Score weights and grades | `score_now`, `grade_of` |
| Shifts and chapters | `shifts.gd` (`presets()`, `story()`) |
| Upgrades and credit multipliers | `UPGRADES`, `TAG_MULT`, `ASSIST_MULT` in `game.gd` |
| Grass and ground look | `BACKDROP` shader in `weather_fx.gd`; airfield markings in `airfield_layer.gd` |
| Guide steps | `_build_steps()` in `coach.gd` |
| Hint wording and priority | `Hud.next_hint()` in `hud.gd` |
| Optional challenges | `LIST`, `BONUS`, `met` in `challenges.gd` |
| Free play shift types and lengths | `base_presets()` in `shifts.gd`, `LENGTHS` in `free_play_screen.gd` |

---

## 13. Running and testing
Open the project in **Godot 4.7** and press **F5**, or run `godot --path .`.

Headless simulation tests (no window):
- `godot --headless --path . --script res://tests/sim_test.gd` one shift with Auto-Dispatch at two reaction speeds
- `.../story_balance.gd` plays every chapter with Auto-Dispatch and reports pass/fail against each goal
- `.../fairness.gd` plays each chapter as an idle, slow, careful and one-runway player to confirm nothing is impossible or free
- `.../live_test.gd` the loudness balancing maths, the story twists (they fire on time and change the shift), weekly challenges, the new aircraft types, the calendar, hourly demand, weather interpretation (storm, fog, wind, forecasts), optional challenges, a 45 minute shift, and sims started from them, with no network needed
- `.../fuzz.gd` many seeds, checks for stuck aircraft and invalid states

In-game self-tests (open a window; arguments go after `--`):
- `-- --keytest` keyboard and controller in a running shift, the audio balance of every effect, the notification limits, the compact and full aircraft panel, and the interface modes
- `-- --keytest-fresh` a fresh install: name, welcome, guided first shift, walking through the guide
- `-- --profiletest` credits, the optional and weekly challenges, cosmetics (buy, equip, achievement unlocks) and saving
- `-- --keytest-free` keyboard-only Free Play: pick a shift, options, weather step, briefing, start
- `-- --profiletest`, `-- --sizetest`, `-- --perftest`, `-- --e2e`

*Map data (c) OpenStreetMap contributors (ODbL). Icons: Phosphor Icons (MIT). Fonts: Barlow and IBM Plex Mono (SIL OFL).*
