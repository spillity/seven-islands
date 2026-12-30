# Bombay Tera Adda: the story (playable build)

About 4 hours of main story, June to September, with three endings. The spine
is one question from Adi's mother ("What are you going to DO?"), one app
(KhataKhat) and one bad habit: Adi says yes to everybody. In June that gets
him a loan shark. In September he says yes once on purpose, and it saves the
city.

**The rule every mission follows:** it has one thing to do that no other
mission has, the person who gave it wants something funny, and it goes wrong
in the middle. Nobody only drives from A to B: there is somebody to talk to,
something to spill, or somebody behind.

## Cast (invented names, placeholders)

| Speaker name (exact) | Who |
|---|---|
| Adi | Aditya More, 21, ZipZap delivery rider from a Girgaon chawl. Says yes to everything. Teal shirt, backpack. Funny, kind, avoids hard talks. |
| Aai | His mum. Loving, savage, WhatsApp-forward energy. Set the deadline: by Visarjan, tell the family what you'll DO. |
| Tanvi | His sister, 17, makes reels, fees due Visarjan week. Took a loan-app loan secretly. |
| Juhi | Best friend, orange kurta, braid, tote. Wants to be an assistant director in films. Calls out Adi's nonsense. |
| Pandu-kaka | Chaiwala, 40 years at his tapri by Girgaon maidan. A builder wants his spot. |
| Bhau | Leads the dhol-tasha troupe. Gruff, warm, Thursday practice. |
| Pinto | The fixer: a comic lawyer-dalaal in a shiny blazer. Talks in "settings". Offers fast money. **He is the secret owner of KhataKhat**, so the debt Adi works off for him is a debt he made. |
| Havaldar Shinde | Tired, decent constable. Knows Adi's family. |
| Rhea | Bandra influencer who wants a "raw local" for her reels. Satire punches at hype, never at locals. |
| Salim-chacha | Old Pankhudi taxi driver, the last one on his stand. |
| Mehta-sir | Harried film director at a shoot near The Terminus. |
| ZipZap | The delivery app's voice (order texts). |
| Raju | KhataKhat loan-app recovery agent. Comic menace, not violent on screen. |
| Captain, Team Manager, Kit Man | The visiting cricket team. Invented, no country named, never the joke: the joke is what they have to wear. |
| Dhobi-mama | Runs the stones at Kapda Ghat, the open-air laundry. |
| Runaway Bride, Doorman, Red File Man | One scene each, and they come back (the bride at the parade). |
| others | One-off speakers are fine (Uncle, Jeweller, Auntie, Rider, Constable...). |

Rules: no real brands, politicians, real police insignia or real people.
No jokes about deities, rituals, caste or communities. Satire punches up
(apps, hype, builders, bureaucracy). Hindi in Devanagari where it is
Hindi; English and Hinglish in Latin. Light swearing in Hindi is OK
("साला", "अबे"), nothing sexual or slur-based. No guns, no gore.

## Acts

District opens by month: June Girgaon + Marine Drive, July Fort, August
Colaba, September mills. A mission's `month` must match where it happens.

**Act 1, June: yes to everybody.** home_1 (Aai's deadline: an answer by
Visarjan), rider_1, tapri_1 (red car chase), creator_1 (record Tanvi's
reels), dhol_1 (tabla/dhol rhythm). Then:
- `a1_juhi` Pillion Promise: Juhi rehearses her film pitch on the back seat.
- `a1_debt` KhataKhat: Tanvi's ₹40,000 app loan; Raju takes her phone. Last
  shot: Raju has nineteen doors to visit in this building.
- `a1_seacurve` Sea Curve Night: chase Raju, get the phone, lose the police.

**Act 2, July: the setting.**
- `a2_pinto` Full Setting: **tail** the man with the red file. He meets the
  builder's son and talks about people signing over their doors.
- `a2_monsoon` Monsoon Surge: rain deliveries where the soup **spills**.
- `a2_extra` Background Artist: extra on a film, then the **stunt** ride.
- `a2_tarp` Tarpaulin Run: tarps before the rain, then the whole road runs
  under the tapri: the **chai rush**.
- `a2_sona` Sona Lane Switch: **bluff** the jeweller, **swap** the necklace
  behind his back, run, lose the police. Keep the cut or give it to Aai.

**Act 3, August: the bill comes.**
- `a3_pankhudi` Last Pankhudi: Salim's taxi; a **runaway bride** climbs in
  through the window with her uncles' cars behind.
- `a3_rhea` Raw Local: three **live dares** (12 chais at a run, a drum battle,
  walking into the grand hotel like you own it).
- `a3_dock` Dock Pass: lie to Shinde or tell him the truth.
- `a3_katta` Safety Setting: optional, the gun arc.
- `a3_paniraat` Pani Raat: the flood. **Haul** a fridge out of a doorway, then
  rescue people (`flood_rescue`) or lift the builder's ledger
  (`flood_ledger`).
- `a3_cost` Someone Pays: page 41 of the ledger is a list, *Shanti Niwas,
  nineteen doors*. Tanvi finds out who owns the app: P. Pinto.

**Act 4, September: yes, once, on purpose.** (act4.gd, match.gd)
- `a4_dhol`, `a4_convoy`, `a4_aai`; `a4_mill` is optional and closes once
  a4_bus is done (`until`).
- `a4_yes` Yes, Partner: become Pinto's partner with a phone recording. The
  plan: the Harbour Cup final. Every slip in the city sits on KhataKhat, and
  if the visitors don't turn up, the house keeps it all. His juicer ruins the
  recording. Adi gets the only FORFEIT slip (`bet_forfeit`, ₹2 lakh).
- `a4_kit` Kit Bag: wash in rhythm at Kapda Ghat, swap the team's kit for a
  brass band's uniforms, get away with the bag. Aai washes it properly.
- `a4_bus` The Wrong Bus: Adi drives the visitors' bus and must **waste their
  time without them noticing**. On the radio his own street has bet its
  savings. He turns the bus round: three minutes to the stadium with Pinto's
  cars ramming him and the riders holding the signals green. In front of
  1.4 million live viewers he gets Pinto to boast that he owns it all. The
  match is a tie, and with a tie every slip is paid back.
- `a4_parade` Open Top: Marine Drive is closed, for him.
- `a4_visarjan` Visarjan: Adi leads the procession, Raju and the box, the sea,
  and Aai's question. Three endings: `ending_family` (hub job, fix it from
  the inside), `ending_pinto` (sell the face, "Adi Instant Loans"),
  `ending_own` (film school with Juhi). Then everybody he was good or bad to
  comes by.

**Mumbai Moments** (story/moments.gd, MomentDirector): after rider_1, while
nothing else is going on, someone waves every few minutes (pink marker) with
something that takes a minute or two: a ball in a sleeping aunty's window, a
dropped wallet, an auto in a pothole, somebody's lunch, a tourist, a wedding
short of a drummer, 300 eggs, a tea stall for two minutes, a thief, a race, a
fan. A kind never comes twice in a row and new ones come first. Between them
people call out about what Adi has done so far (`ECHOES`).

## Mission data format

Each act file is `src/game/story/actN.gd`:

```gdscript
class_name StoryAct2
extends RefCounted

static func missions() -> Array[Dictionary]:
	return [pinto_intro(), ...]

static func pinto_intro() -> Dictionary:
	var at := MissionDefs.at   # at(place_id, metres_east := 0, metres_south := 0) -> footpath point
	return {
		"id": "a2_pinto", "title": "Full Setting", "strand": "Fixer", "type": "Talk",
		"giver": "Pinto", "start": at.call("fort_fountain"), "reward": 0,
		"month": 7, "requires": ["a1_seacurve"],
		"steps": [ ... ],
	}
```

Mission fields: `id`, `title`, `strand` (Home, Rider, Tapri, Dhol, Fixer,
Extra, Creator, Meter), `type` (a label), `giver` (one of the speaker names
above; the giver stands at `start`), `start`, `reward` (rupees on
completion), `month` (6-9, the district must be open), `requires` (ids),
optional `advance_month` (jumps the calendar to that month on completion,
which opens the next district), optional `final: true`.

Also optional: `until: id` (the mission is no longer offered once that one is
done), `sets: [flags]` on completion.

Step types:
- `tail` `{who, path: Places.walk_route(from, metres, seed, month), near, far,
  text, spotted}`: follow him; suspicion rises when too close, or moving while
  he looks back.
- `stall` `{minutes, spots: [{name, pos, minutes, lines}], text, spotted}`:
  drive passengers about; sights eat time and buy goodwill, standing still or
  passing the same corner twice does not.
- `sneak` `{who, item, text, asleep, nerve, seconds, pass, fail}`: hold SPACE
  to reach for it, let go when they look.
- `serve` `{orders, seconds, who, text, pass, fail}`: the chai counter.
- `haul` `{what: fridge|door|auto, flood, seconds, who, text, pass, fail}`: A and D in
  turn, SPACE to hold on.
- A `talk` with `timer: seconds` is a bluff: its choices carry `sus` (0 to 1,
  adding up over the timed talks in a row; at 1 it starts over). Exactly one
  answer per question is safe. `then: [lines]` on any choice is the reply to it.
- On `goto` and `run`: `banter: [[who, text]...]` (talk while driving),
  `load: {name, meter, fragile, tip, lost}` (spills when driven roughly),
  `pursuit: 1-3` (Pinto's cars), `bring: kind` (a vehicle waits there),
  `meet: who` (somebody stands at the next stop),
  `weather: {rain, flood, dark}` on a mission or step (0..1, metres,
  0..1; holds until a later step changes it), `dressing: "film_set"` on a
  mission, `parade: {kind: "troupe"|"wash", who}` under a rhythm step,
  `late` and `boxed` (what the failure says).
- On `rhythm`: `title`, `labels`, `sounds`, `fail`, and
  `parade: {kind: bus|truck, from, to, who, banner}`.
- `talk` `{speaker, lines: [[who, text], ...], choices: [{text, flag, rep}]}`
  choices optional (2-3), `flag` is remembered for the rest of the game,
  `rep` is a strand name.
- `cutscene` `{shots: [{cam: Vector3, look: Vector3, lines: [[who, text]...], time: seconds}]}`
  a letterboxed film shot from `cam` looking at `look`; plays the lines as
  subtitles (tap to advance), or holds `time` seconds when there are no
  lines. Use `MissionDefs.cam(place, east, south, height)` for a camera
  point and `MissionDefs.sight(place)` / `at` for the look point. 2-4 shots.
- `goto` `{pos, radius, text, need: "foot"|"vehicle"|"any", vehicle: kind}`.
  Vehicle kinds: scooter, motorbike, taxi, hatch, tempo, auto, police_jeep.
  Parked: scooter at adi_chawl, motorbike near tanvi, taxi at sea_flat,
  hatch at grant_road, tempo at zipzap_hub, auto at the tapri. Any traffic
  vehicle can be borrowed too.
- `run` goto with `time` seconds (fail when it runs out). Allow about
  1 s per 8 m of distance plus 25 s.
- `chase` `{path: Places.street_route(start_pos, length_m, seed), speed, catch, lose, text}`
  on foot the runner is speed 5.0, catch 2.2, lose 60; for a bike chase use
  speed 9-11, catch 4.5, lose 90, length 600-900.
- `snap` `{targets: [{id, name, pos: MissionDefs.sight(place), range}], text}`
- `rhythm` `{bpm, bars, pass, text}`
- `escape` `{level: 1-3, text}`: the police come; done when the heat is
  gone (lose them, or pay chai-paani if caught).
- `pay` `{amount, text}`: Adi hands over money (debt instalments).
- Any step can have `if_flag: "x"` or `unless_flag: "x"` to run only when a
  flag was (or was not) chosen earlier in the game.

Place ids (`MissionDefs.at`): June: adi_chawl, tanvi, tapri, dhol_maidan,
zipzap_hub, kalbadevi, market_hall, sea_flat, sea_curve, chowpatty,
grant_road, malabar_hill, thana. July: the_terminus, fort_fountain,
azad_maidan, oval_maidan, nariman_point. August: colaba_causeway,
waterfront_palace, colaba_tip. September: mills, byculla, tardeo,
racecourse, haji_ali. Give offsets in metres to spread people out.

Pacing: each mission 5-10 minutes; 3-8 lines per talk; every mission
mixes at least two step types; a tentpole has a cutscene, a chase or
escape, and a choice. Rewards: ₹80-400 normal, ₹1,000-15,000 tentpoles.

Check your file: `~/godot/Godot_v4.8-stable_linux.x86_64 --headless --path . --import`
once, then `~/godot/Godot_v4.8-stable_linux.x86_64 --headless --path . -s res://tools/check_story.gd`.

Look at single steps without playing up to them:
`-- --new-game --story-from=a4_bus --try=a4_bus:3,5 --try-secs=10 --shots-out=/tmp/x`
(or `--try=moment_eggs:1`). Prints how each ended and saves pictures.
