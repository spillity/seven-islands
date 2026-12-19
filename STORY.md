# Bombay Tera Adda: the story (playable build)

One evening's playthrough, about 2 to 3 hours, start to finish, with the
ending. Source: GDD v1 (coming-of-age spine, Ganpati Visarjan deadline,
comic hustle missions, one optional crime-drift arc with the fixer Pinto).
More missions can fill in later; this is the spine.

## Cast (invented names, placeholders)

| Speaker name (exact) | Who |
|---|---|
| Adi | Aditya More, 21, ZipZap delivery rider from a Girgaon chawl. Says yes to everything. Teal shirt, backpack. Funny, kind, avoids hard talks. |
| Aai | His mum. Loving, savage, WhatsApp-forward energy. Set the deadline: by Visarjan, tell the family what you'll DO. |
| Tanvi | His sister, 17, makes reels, fees due Visarjan week. Took a loan-app loan secretly. |
| Juhi | Best friend, orange kurta, braid, tote. Wants to be an assistant director in films. Calls out Adi's nonsense. |
| Pandu-kaka | Chaiwala, 40 years at his tapri by Girgaon maidan. A builder wants his spot. |
| Bhau | Leads the dhol-tasha troupe. Gruff, warm, Thursday practice. |
| Pinto | The fixer: a comic lawyer-dalaal in a shiny blazer, not a gangster. Talks in "settings". Offers fast money. |
| Havaldar Shinde | Tired, decent constable. Knows Adi's family. |
| Rhea | Bandra influencer who wants a "raw local" for her reels. Satire punches at hype, never at locals. |
| Salim-chacha | Old Pankhudi taxi driver, the last one on his stand. |
| Mehta-sir | Harried film director at a shoot near The Terminus. |
| ZipZap | The delivery app's voice (order texts). |
| Raju | KhataKhat loan-app recovery agent. Comic menace, not violent on screen. |
| others | One-off speakers are fine (Uncle, Jeweller, Auntie, Rider, Constable...). |

Rules: no real brands, politicians, real police insignia or real people.
No jokes about deities, rituals, caste or communities. Satire punches up
(apps, hype, builders, bureaucracy). Hindi in Devanagari where it is
Hindi; English and Hinglish in Latin. Light swearing in Hindi is OK
("साला", "अबे"), nothing sexual or slur-based. No guns, no gore.

## Acts

District opens by month: June Girgaon + Marine Drive, July Fort, August
Colaba, September mills. A mission's `month` must match where it happens.

**Act 1, June (Girgaon + Marine Drive).** Existing: home_1 (Aai's
deadline), rider_1, tapri_1, creator_1, dhol_1. New (act1.gd):
1. `a1_juhi` "Pillion Promise" (Juhi): ride Juhi to her first audition at
   Chowpatty on the scooter. She bombs it, laughs it off. Seeds her dream.
2. `a1_debt` "KhataKhat" (Aai, requires a1_juhi + rider_1): cutscene at the
   chawl, Raju the recovery agent at the door. Tanvi confesses a ₹40,000
   loan-app debt (fees plus interest). Raju takes Tanvi's phone "as
   security" and rides off.
3. `a1_seacurve` "Sea Curve Night" (Tanvi, requires a1_debt), tentpole:
   chase Raju's bike along Marine Drive, grab the phone, then shake the
   cop who saw the scuffle (escape level 1). Ends on Raju: "₹40,000 by
   Visarjan, hero." `advance_month: 7`.

**Act 2, July (Fort).** act2.gd:
1. `a2_pinto` "Full Setting" (Pinto at fort_fountain, requires a1_seacurve): Pinto
   offers to "settle" the debt in instalments for odd jobs.
2. `a2_monsoon` "Monsoon Surge" (ZipZap at the_terminus): two timed rain deliveries in Fort.
3. `a2_extra` "Background Artist" (Mehta-sir at azad_maidan): Juhi got
   Adi a day as an extra; hit your marks on foot, ruin one take, save another.
4. `a2_tarp` "Tarpaulin Run" (Pandu-kaka at tapri, month 7): drive the delivery
   tempo with tarps to Pandu-kaka before the rain; builder's men are watching.
5. `a2_sona` "Sona Lane Switch" (Pinto at kalbadevi, requires a2_pinto +
   one other a2), tentpole: Pinto's "harmless" job swapping a fake necklace
   back for a real one at a jeweller's (Pinto says it's the owner's own). Distract,
   swap, chase out, escape level 2. Pinto pays; choice: give it to Aai for the
   debt (flag `paid_debt_part`) or keep it (flag `kept_cut`). Pinto: "one big
   setting next month." `advance_month: 8`.

**Act 3, August (Colaba).** act3.gd:
1. `a3_pankhudi` "Last Pankhudi" (Salim-chacha at colaba_causeway): drive his old
   taxi on fares while his knee rests (goto with vehicle "taxi"; the taxi is
   wherever the player left it or any traffic taxi can be borrowed).
2. `a3_rhea` "Raw Local" (Rhea at waterfront_palace): reel shoot, snap three
   shots; the reel goes viral with Adi's face. Fame and trouble.
3. `a3_dock` "Dock Pass" (Pinto at colaba_tip, requires a2_sona): drive the tempo with
   Pinto's "printer cartridges" to the dock; Havaldar Shinde stops you:
   choice lie (flag `lied_shinde`, then escape level 2) or tell the truth
   (flag `told_shinde`, Shinde lets you go with a warning, Pinto is furious).
4. `a3_paniraat` "Pani Raat" (Juhi, requires a3_dock), tentpole: flood night.
   Choice A: rescue people (timed runs to the chawl, the tapri, the market;
   flag `flood_rescue`). Choice B: grab the builder's ledger for Pinto
   (goto, escape level 3; flag `flood_ledger`). Use `if_flag` on steps.
5. `a3_cost` "Someone Pays" (Pandu-kaka, requires a3_paniraat): if
   `flood_ledger`, Pinto sold the ledger to the builder and the tapri gets
   sealed; if `flood_rescue`, Juhi lost her film job because Adi missed
   her shoot that night. Cutscene + talk. `advance_month: 9`.

**Act 4, September (mills) and the finale.** act4.gd:
1. `a4_dhol` "Mandal Night" (Bhau at mills): harder rhythm (bpm 116, 12 bars).
2. `a4_convoy` "Rider Convoy" (ZipZap at byculla): riders Adi helped come
   together; a timed run; they promise to help on Visarjan.
3. `a4_aai` "Balcony" (Aai at adi_chawl): night cutscene on the chawl
   balcony; Tanvi apologises; Aai says she was scared, not angry. Sets up
   the choice.
4. `a4_visarjan` "Visarjan" (Bhau at mills, requires a4_aai + a4_dhol,
   `final: true`): cutscene of the procession, play dhol in it (rhythm),
   Raju tries to snatch the mandal's collection box (chase), lead the
   procession to Chowpatty (goto), the final talk with three choices that set
   `ending_family` (steady job, pay the debt, stay), `ending_pinto` (Pinto's
   partnership, money now), `ending_own` (film school with Juhi, own path).
   Then one ending cutscene per flag (`if_flag`) calling back 3-4 earlier
   choices (`promise_aai`, `tapri_apprentice`, `dhol_member`,
   `paid_debt_part`, `told_shinde`, `flood_rescue`...), then an epilogue
   talk: the city stays open.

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

Step types:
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
