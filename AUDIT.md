# BLR Airport Ops: 100-point audit

Deadserpent Studios. Status as of this build.

**How to read it.** PASS = shown working by a test or measurement. PASS* = works as far as tests and screenshots can show, but nobody has judged it by hand. HUMAN CHECK = only a person can judge it. NEEDS IMPROVEMENT = works, but is weak.

## Summary

- PASS: 39
- PASS*: 36
- HUMAN CHECK: 7
- NEEDS IMPROVEMENT: 18
- FAIL: 0
- NOT IMPLEMENTED: 0
- NOT APPLICABLE: 0

## Evidence behind the PASS results

| Test | Result |
|---|---|
| Soak + fuzz (`tests/fuzz.gd`): 8 shifts x 3 assist levels x 2 seeds, random player commands, consistency checks | 48 runs, 893,000 steps, 0 failures |
| Profile, credits, save, recovery (`--profiletest`) | 27 / 27 |
| Clean install to end of chapter 1, real screens (`--e2e`) | 14 / 14 |
| Keyboard + controller in a shift (`--keytest`) | 12 / 12 |
| Keyboard-only Free Play (`--keytest-free`) | 8 / 8 |
| Fresh install, keyboard-only (`--keytest-fresh`) | 9 / 9 |
| Story balance (`tests/story_balance.gd`) | all 7 chapters pass at 3 reaction speeds |
| Fairness (`tests/fairness.gd`) | idle fails, careful passes, one runway fails chapter 4 |
| Performance (`--perftest`, 1600x900, Festival Rush, Full Auto, 4x) | 60 fps avg, p99 38 fps, 681 draw calls, 172 MB |

## Bugs this audit found and fixed

- Two aircraft could be given the same stand (found by the fuzz test).
- Frame rate was 22 fps with about 6,900 draw calls: now 60 fps with 681 (baked airfield layer, mesh and label caching, cheaper aircraft at small size).
- Aircraft waiting behind a stopped aircraft were counted as taxi conflicts (about 7 per shift), costing safety unfairly.
- Expedite could spend a token on a flight that could not benefit.
- Name screen controls overlapped; the colour swatches covered their label.
- Earlier test runs were writing to the real save file; tests now use a separate file.

## Items

| # | Item | Status | Evidence |
|---|---|---|---|
| 1 | Main objective immediately understandable | PASS* | Briefing objectives, How To Play, chapter-1 tips. Not tested on a new player. |
| 2 | Enjoyable within the first five minutes | HUMAN CHECK | Only a person can judge this. |
| 3 | Clear gameplay loop | PASS | Arrive, clear, park, turn around, depart, score. Whole loop runs in the end-to-end test. |
| 4 | Enough variety | NEEDS IMPROVEMENT | 8 shifts and 10 disruption types, but the player's actions are the same throughout; chapters add rules, not new mechanics. |
| 5 | Meaningful decisions | PASS* | Runway choice, stand choice, expedite tokens, when to release departures. Random-command fuzzing showed they change outcomes. |
| 6 | Avoids unnecessary complexity | PASS* | Two runways, three click types. Keyboard, mouse and controller all reach the same actions. |
| 7 | Difficulty balanced | PASS | Fairness test: idle player scores 20/0, careful player passes all 7 chapters, one-runway play fails chapter 4. Goals sit under Auto-Dispatch scores. |
| 8 | Rewards good decisions | PASS | Rating, credits, XP, ranks, first-clear bonus, achievements. 27 credit/rank checks pass. |
| 9 | Clear consequences for mistakes | PASS | Go-around -3, fuel emergency -4/-12, missed MAYDAY -8; the Debrief lists the incidents. |
| 10 | Entertaining after several playthroughs | HUMAN CHECK | 7 chapters, 8 shifts, replay comparison and achievements exist; whether it stays fun is a human judgement. |
| 11 | Main menu attractive | HUMAN CHECK | Looks consistent in screenshots; taste is yours to judge. |
| 12 | Game logo displayed correctly | PASS | Flat 2D vector badge on the menu sign and as the window icon. |
| 13 | Studio branding consistent | PASS* | Deadserpent splash, menu logo and footer. The two logo images are your supplied artwork. |
| 14 | Menu buttons easy to understand | PASS* | Label plus icon plus key hint on every button. |
| 15 | Buttons aligned and spaced | PASS | Checked at 1280x720, 1600x900 and 1920x1080. Overlaps found on the name screen were fixed. |
| 16 | Hover, focus and pressed states | PASS | Buttons rise on hover, sink when pressed, white focus ring on keyboard focus. |
| 17 | Smooth menu transitions | PASS* | 0.25 s fades; turned off by Reduced Motion. |
| 18 | Settings menu easy to navigate | PASS* | Two columns; mouse and keyboard. Not covered by an automated test. |
| 19 | Pause menu functional | PASS* | Resume, restart, how to play, settings, leave. Space/Esc behaviour tested; the buttons were not clicked by a test. |
| 20 | Exit confirmation | PASS* | Quit and Leave Shift now ask first (Y/N/Enter/Esc/mouse). Added this session; no automated test yet. |
| 21 | Aircraft spawn correctly | PASS | Fuzz: 48 shifts, 893,000 steps, no failures; up to 58 flights alive at once. |
| 22 | Arrival / departure schedules work | PASS | Arrivals per hour and banks by shift; departures follow turnaround. Verified in balance and fuzz runs. |
| 23 | Select aircraft easily | PASS | Click on map or strip, Tab, arrows, LB/RB. Input tests 12/12. |
| 24 | Runway assignment works | PASS | Click, Q/E, Enter, controller X/B/A; keytest passes; fuzz issues random assignments. |
| 25 | Runway occupancy rules | PASS | Fuzz checks runway occupancy every 10 s of game time: no violations. Spacing grows in storm and fog. |
| 26 | Landing animation smooth | PASS* | Smooth flight path, tyre smoke and touchdown sound; judged from frames, not live. |
| 27 | Taxiing believable | PASS* | Follows the real taxiway graph with turn slow-downs; taxi-conflict false alarms fixed (7 per shift to 1 in 7 chapters). |
| 28 | Stand allocation works | PASS | Fuzz found two aircraft on one stand when a stand was requested; fixed and re-run clean. |
| 29 | Turnaround processes work | PASS | Passenger and ground tracks, shared crews, wide-body and turboprop multipliers. |
| 30 | Pushback works | PASS | Needs a free tug (150 s); exercised in every fuzz run. |
| 31 | Airport layout visually appealing | HUMAN CHECK | Real OSM layout with apron slabs, trees, car parks. Taste is yours. |
| 32 | Runways positioned correctly | PASS | Real BLR runway coordinates: 4 km, 092/272, staggered. |
| 33 | Taxiways connected properly | PASS | Routing graph built from OSM; every fuzz run completed with no stuck aircraft. |
| 34 | Stands clearly identifiable | PASS* | Contact stands orange, remote blue, free ones ringed; names visible when zoomed in. |
| 35 | Terminals distinguishable | PASS* | Terminal 1, VIP, and cargo terminal names now come from the map data. Terminal 2 is not mapped as a building in OSM; its label sits at the centre of its mapped gates (C and D). |
| 36 | Ground vehicles positioned correctly | PASS* | Vehicles drive in along the apron (along the aircraft, then turn in) with heading following the motion. They still do not use mapped service roads. |
| 37 | Aircraft follow valid taxi routes | PASS | A* routes on the OSM taxiway network. |
| 38 | No overlapping map objects | NEEDS IMPROVEMENT | Car parks are placed by a rule, not from data; flight labels can still crowd near the terminals. |
| 39 | Enough visual clarity | PASS* | Readable at 1280x720; dense areas rely on label spreading. |
| 40 | Zoom and pan without problems | PASS* | Wheel, drag, Home, stick. Not covered by an automated test. |
| 41 | Different aircraft types | PASS | 8 types (A320, A20N, A321, B738, AT76, B77W, A333, B789) and 21 airlines. |
| 42 | Aircraft visually distinguishable | PASS* | Each of the 8 types has its own planform: wing sweep, fuselage width, tailplane, engine size; turboprop has a straight wing and prop discs. Judged from frames. |
| 43 | Proportions consistent | PASS | Real lengths and wingspans. |
| 44 | Aircraft animations smooth | PASS* | Judged from frames. |
| 45 | Turn and move naturally | PASS* | Turn-rate limited; heading follows the path. |
| 46 | Baggage vehicles | NEEDS IMPROVEMENT | Simple boxes, shown only when zoomed in. |
| 47 | Fuel trucks | NEEDS IMPROVEMENT | Simple box, shown only when zoomed in. |
| 48 | Passenger buses | NEEDS IMPROVEMENT | Simple box, shown only when zoomed in; jet bridge and walking passengers are drawn for contact stands. |
| 49 | Pushback tugs | NEEDS IMPROVEMENT | Simple box in front of the aircraft. |
| 50 | Vehicles follow correct paths | PASS* | Vehicles follow a two-leg path (parallel to the aircraft, then turn in). Not on mapped roads. |
| 51 | Simulation consistent | PASS | Deterministic by seed; 893,000 fuzz steps; identical results on re-runs. |
| 52 | Shared ground resources allocated correctly | PASS | Crew pool counts checked in fuzz: never negative or over capacity. |
| 53 | Resource queues function | PASS | Flights wait for buses, fuel, baggage, tugs; the strip shows who is waiting. |
| 54 | Flight priorities work | PASS | Expedite and emergency ranking; expedite refuses no-op cases and keeps the token. |
| 55 | Aircraft wait for unavailable resources | PASS | Shown as WAITING on the strip and the crew cell turns red at zero. |
| 56 | Runway closures handled | PASS | Bird closures, go-arounds, patrol reopening; fuzz issues random patrol commands. |
| 57 | Weather disruptions | PASS* | Storm, fog, wind shift implemented and run in every preset; looked at in frames. |
| 58 | Emergency events | PASS | MAYDAY, VIP, low-fuel, deadline scoring; chapter runs pass. |
| 59 | Fuel warnings understandable | PASS* | Fuel bar, 15 min and 5 min alerts, MIN FUEL chip. |
| 60 | Pause and resume | PASS | Space pauses and resumes in the keytest. |
| 61 | Consistent visual style | PASS* | One flat 2D vector set for icons, avatars and logo, per your choice. |
| 62 | Textures sharp | PASS* | Icons rendered at 256 px, logo 512 px. |
| 63 | Lighting and shadows attractive | PASS* | Soft shadows, day/night grade, runway and aircraft night lights. |
| 64 | Aircraft animation polished | NEEDS IMPROVEMENT | No gear, flaps or engine effects. |
| 65 | Vehicle animation polished | NEEDS IMPROVEMENT | Ease-in only. |
| 66 | UI animations smooth | PASS* | Flip board, strip stamp, fades. |
| 67 | Weather effects convincing | PASS* | Rain streaks, fog, lightning, wet runway sheen. |
| 68 | Particle effects appropriate | PASS* | Tyre smoke only; used sparingly. |
| 69 | Transitions and camera smooth | PASS* | Eased camera. |
| 70 | Polished rather than unfinished | HUMAN CHECK | Your call. |
| 71 | Background music appropriate | PASS* | Generated ambient loop (26.7 s, no clipping). Not listened to by a person. |
| 72 | Aircraft sound effects | PASS* | Touchdown, take-off roar, thunder, tones. |
| 73 | Landing and take-off sounds | PASS* | Touchdown thump and take-off roar, quieter when off screen. |
| 74 | Ground vehicle sounds | NEEDS IMPROVEMENT | Only a pushback beep; no engines. |
| 75 | Interface button sounds | PASS | Hover, click, confirm, error, tick. |
| 76 | Weather sounds | PASS | Rain is broadband noise with droplets (spectrum checked; the earlier whistle is gone), wind, thunder. |
| 77 | Distinguishable notification sounds | PASS* | Alert, confirm, error and tick are different tones. |
| 78 | Audio volume balanced | HUMAN CHECK | Levels are set by ear. |
| 79 | Independent music and effects volume | PASS | Master, music and effects sliders plus toggles. |
| 80 | Mute works | PASS | M key and the switches. |
| 81 | Tutorial understandable | PASS* | How To Play and chapter-1 tips. Not tested on a new player. |
| 82 | Story progresses naturally | HUMAN CHECK | Written arc over 7 chapters. |
| 83 | Characters introduced properly | PASS* | Four characters, introduced in chapters 1 to 3, with portraits. |
| 84 | Each chapter introduces something new | PASS | Each adds a disruption or rule. |
| 85 | Mission objectives clear | PASS | Briefing shows goals, forecast, conditions. |
| 86 | Rewards appropriate | PASS | Formula and multipliers tested. |
| 87 | Upgrades useful | NEEDS IMPROVEMENT | 9 upgrades with real effects, but their value has not been measured. |
| 88 | Progress saved correctly | PASS | Per-profile save, reload round-trip tested. |
| 89 | Achievements and milestones | PASS* | 11 achievements added this session; only 'On The Board' is exercised by a test. |
| 90 | Encourages replaying | PASS* | Best grades, first-clear bonus, Debrief, achievements. No daily or random challenge. |
| 91 | Stable FPS | PASS | 60 fps average, 38 fps p99, in the heaviest shift at 4x. Measured on one RTX 3060 laptop only. |
| 92 | Memory reasonable | PASS | 172 MB static, 117 MB textures. |
| 93 | No crashes or freezes | PASS* | None in 893,000 fuzz steps or 70 automated checks. No hours-long session test. |
| 94 | No game-breaking bugs | PASS* | Fuzz found one real bug (two aircraft on one stand); fixed. Others found and fixed this session. None known open. |
| 95 | Different screen resolutions | NEEDS IMPROVEMENT | 1280x720, 1600x900, 1920x1080 checked in screenshots. Ultrawide checked by layout values only. Below 1280x720 unsupported. |
| 96 | Keyboard and controller responsive | PASS* | Keyboard and simulated controller tested; no physical controller. |
| 97 | Text readable | NEEDS IMPROVEMENT | Many labels are 10 to 12 px; the Large Text option helps. |
| 98 | Accessibility options adequate | NEEDS IMPROVEMENT | Reduced motion, large text, mute, separate volumes. No colour-blind mode. |
| 99 | Save/load and recovery | PASS | Atomic save with backup; corrupted file recovers (tested). |
| 100 | Complete game tested start to finish | NEEDS IMPROVEMENT | Automated clean install to end of chapter 1 passes (14/14) and Auto-Dispatch plays all 7 chapters. No human has played to the final mission. |
