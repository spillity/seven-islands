# Sound effects and ambience

Every sound in `art/audio/sfx/` and `art/audio/amb/` is **original synthesis
made by this project** and is licensed **CC BY-SA 4.0** like the rest of the
art (see `LICENSE-ART.md`). No recordings or sample libraries were used. The
generators are MIT code in `tools/audio/sfx/`:

    python3 tools/audio/sfx/gen_engines.py    # engine loops + start/stop/kick
    python3 tools/audio/sfx/gen_sfx.py        # other gameplay one-shots
    python3 tools/audio/sfx/gen_ambience.py   # beds + ambience one-shots (art/audio/amb)

They need numpy, scipy and ffmpeg (libvorbis). The crowd, TV, kids and
station-PA murmur in the beds is made from lines spoken by the Kokoro TTS model
(Apache-2.0, run locally), layered by the hundred, pitch-shifted, low-passed
and drowned in synthetic reverb until no words can be made out. Without Kokoro
the script falls back to formant-noise babble.

Format: Ogg Vorbis q3. Mono 22050 Hz for everything placed in the world, stereo
32000 Hz for beds. Loops are rendered circularly (events wrap round the end,
filters run over a pre-roll copy, convolution is circular), so they cycle with
no seam: **set loop = true on import** for the files marked (loop).
Loudness targets: one-shots about -14 LUFS (UI -18 to -20, footsteps -18),
engine idles -17 and drives -14 LUFS, beds -19 to -22 LUFS. Peaks are kept to -3 dBFS.

## art/audio/sfx (mono, 22050 Hz)

Engines (loop). Each one is a train of combustion impulses at the firing rate,
with jitter, per-cylinder imbalance and cycle-to-cycle variation. The impulses
excite damped exhaust resonances and a noise "pop", plus diesel knock where it
applies, then go through exhaust-pipe peaks and a muffler low-pass. Valve ticks,
body rattle, CVT/gear/turbo whine and intake hiss are mixed on top.
Base rpm is the rpm the loop was rendered at. Pitch scale = rpm / base.

| file | engine | base rpm |
|---|---|---|
| engine_*_high / _over | the same engines near and past the red line (`tools/audio/sfx/gen_speed.py`) | |
| wind_rush, tyre_roll | air and tyres, louder with speed (`gen_speed.py`) | |
| engine_scooter_idle / _drive | 110cc 4-stroke single, CVT belt whine | 1500 / 5400 |
| engine_bike_idle / _drive | 100cc commuter single ("Daudh 100") | 1250 / 4800 |
| engine_heavy_idle / _drive | 350cc long-stroke single thump ("Garjana 350"), tappet tick | 780 / 2600 |
| engine_auto_idle / _drive | CNG auto rickshaw single, tinny body rattle | 1150 / 3300 |
| engine_taxi_idle / _drive | old 4-cyl petrol, uneven cylinders, wheezy carb hiss | 760 / 2900 |
| engine_car_idle / _drive | modern 4-cyl petrol hatchback | 850 / 3300 |
| engine_suv_idle / _drive | 4-cyl diesel, clatter + turbo whine | 800 / 2500 |
| engine_tempo_idle / _drive | single-cyl diesel goods 3-wheeler, cargo-bed rattle | 950 / 2700 |
| engine_bus_idle / _drive | 6-cyl diesel bus | 650 / 1900 |

One-shots:
- engine_start_car: geared starter-motor whine dipping on compressions, then the engine model catches, flares and settles.
- engine_start_bike: short electric-start crank, then a catch and a blip.
- kick_start: lever clack, ratchet clicks, compression thumps; the second kick catches.
- engine_stop: idle running down with a final modal shudder and a cooling tick.
- tyre_skid (loop): stick-slip squeal partials with periodic random FM, plus rubber/road noise.
- crash_light / crash_heavy: pitch-dropping body thump, inharmonic sheet-metal modes, granular crumple, glass tinkle, debris, short street reverb.
- crash_metal_scrape (loop): rub noise through grinding resonators, a screech partial and spark ticks.
- bike_fall: thump, metal clatter, short slide and plastic bits.
- door_open / door_close: latch modes, hinge creak (pulse-excited resonator), door-panel thump.
- auto_bulb_horn_pom: rubber-bulb reed horn ("pom-pom"), squarish reed tone through nasal formants.
- brake_air_hiss: high-passed noise burst with valve pop (bus air brakes).
- gear_clunk: metal modal clunk.
- splash_small / splash_big: impact thump, shaped spray noise, rising-pitch bubble resonances, droplets.
- footstep_concrete_1..4: heel and toe noise thumps with grit, varied EQ.
- footstep_wet_1..4: as concrete with a wet slap, small bubbles and a lift-off squelch.
- punch_1..3: cartoony body thuds (noise thud, pitch-drop thump, cloth slap). Not gory.
- whoosh: band-pass noise swept by a bell envelope.
- coins: inharmonic coin-mode clinks.
- cash_register: key clicks, bell "ching", drawer slide and stop, coins, thermal-printer stepper buzz.
- phone_buzz: vibration motor rattling on a hard surface, two pulses.
- phone_notify: ZipZap app ping, an original motif: a quick up-glide then FM-marimba E6, B6/G6.
- camera_shutter: mirror and curtain clicks with a small advance whir.
- ui_tap, ui_back, ui_open, ui_select: soft FM blips and a filtered-noise swoosh.
- objective_ping, checkpoint: modal bell strikes, with a sparkle on checkpoint.
- wanted_up: tension riser of beating drone, accelerating pulse and rising filtered noise, ending on a hit.
- wanted_clear: falling whoosh into a warm major chord.
- whistle_police: pea whistle at about 2.9 kHz with the pea's 34 Hz warble, short-short-long.
- bat_hit, stumps, football_kick: struck wood, clattering stumps and a boot on a ball, for the Online matches (`tools/audio/sfx/gen_sport.py`).
- gang_cheer: nine of our own street voices cheering at once, with claps (`gen_sport.py`).
- dhol_dha: dhol bass head, a circular-membrane mode set with a pitch drop, plus slap.
- dhol_tin: treble head struck with the cane, a tight crack.
- tasha_roll: snare-like tasha strikes, accelerando and crescendo, with a final accent.

## art/audio/amb

Beds (stereo 32 kHz, seamless loops of 36-50 s):
- bed_city_traffic: road rumble and tyre roar, passing vehicles panned across, about 60 distant horns (car, bike, scooter, auto, taxi, bus), street reverb.
- bed_market_crowd: about 260 layered murmur voices, hawker calls, utensil and scale clinks, faint traffic.
- bed_sea: irregular waves crashing on tetrapods (swell, crash, fizz, back-wash gurgle), gusting wind, far traffic.
- bed_chawl: TV murmur through a doorway, steel utensils, kids far off, one pressure-cooker whistle, pigeons, a crow, small-courtyard reverb.
- bed_night: seven crickets (pulsed carriers, each with its own rate), far dogs, distant traffic.
- bed_rain: heavy monsoon rain (shaped noise, drop "plips"), gutter splatter, one far thunder roll.
- bed_rain_tin: rain drumming on a corrugated tin roof (metallic modal pings, patter, sheet resonance, edge drips).
- bed_station: platform crowd murmur, vendor calls, two PA chime-plus-announcement murmurs over horn speakers, EMU motor whine and compressor chug, large-hall reverb.

Mono one-shots (22050 Hz) for random placement:
- crow_1..4: house-crow caws from a rasping harmonic source with period doubling, through formants.
- koel_1..2: Asian koel "ku-oo" calls, rising pitch with each repeat.
- pigeon_coo_1..2: low, throaty warbled coos.
- dog_bark_1..3: barks from a harsh harmonic and noise source through formants, three dog sizes.
- temple_bell_1: large bell with partials in beating doublets.
- temple_bell_2: hand-held puja ghanti rung by its clapper.
- horn_distant_1..4: distant car, bike, bus air horn and auto horns, with air absorption and reverb.
- pressure_cooker_whistle: steam whistle with the dancing weight's rattle.
- kettle_whistle_tapri: tea-stall kettle whistle rising in pitch.
- train_horn: two-tone EMU air horn.
- train_pass: a 9-coach local train passing. Rumble, roar, motor whine, wheel-on-rail-joint clatter timed from real axle spacing, and wind at the coach gaps.
- train_clatter_loop (loop): on-board loop of four rail lengths, with the "da-dum da-dum" of the bogies, body rattle and a fan.
- train_brake_squeal: wobbling squeal partials and hiss.
- thunder_1 (close crack and roll), thunder_2 (distant roll).
- wave_crash_1..2: a single wave crashing on the tetrapods.
