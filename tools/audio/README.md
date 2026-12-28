# Game audio

Three kinds of sound, all free to redistribute:

- Synthesised by the scripts here: effects, music, radio, most ambience (CC BY-SA 4.0).
- Real recordings made in Mumbai: market, stations, Marine Drive, crows, autos,
  Ganpati drums. Each keeps its own licence, listed in `art/audio/real/CREDITS.md`
  and shown under Credits in the pause menu.
- Generated voices (VoxCPM2 and Kokoro-82M, both Apache-2.0). They belong to
  nobody: no real person's voice is copied. A real person's take, once added,
  is played instead.

No sample packs, soundfonts, film songs or religious recordings.

| Folder | What | Made by |
|---|---|---|
| art/audio/*.wav | horns, siren | `python3 tools/audio/gen_horns.py` |
| art/audio/sfx/ | engines (idle/drive loops per vehicle), crashes, skids, doors, footsteps, UI, phone, dhol hits | `tools/audio/sfx/gen_engines.py`, `gen_sfx.py` |
| art/audio/amb/ | stereo beds (traffic, market, sea, chawl, night, rain, station) and one-shots (crows, koels, dogs, bells, trains, thunder) | `tools/audio/sfx/gen_ambience.py` |
| art/audio/music/ | stings, dhol practice backing (the game has no background music: the title theme and chase/tension/explore loops the script also makes are not kept), 3 radio stations (9 tracks + idents) | `tools/audio/music/compose.py` |
| art/audio/real/ | real recordings, mostly Mumbai; a file here replaces the one of the same name in amb/, music/ or sfx/ (those shadowed copies are not kept). `call_<place>_<n>` are real people heard in the street, five to a place; `bed_*_b` is a second take of a street bed | `tools/audio/field/cut_field.py` |
| art/audio/voice/ | every story line, `<md5("Speaker|text")[:12]>.ogg` | `tools/audio/voice/gen_vox.py`, `gen_voices.py` |
| art/audio/barks/ + data/audio/barks.json | NPC barks in Hindi/Marathi/English with Clean/Mild/Full levels | `tools/audio/voice/barks.py` + `gen_vox.py --barks` |
| art/audio/human/ | takes by real people; these win over both generated kinds | `tools/audio/booth/` |

## After editing dialogue

Subtitles are the English text in `src/`. What is said is the Bombay Hindi in
`data/audio/spoken.json`: `key: [speaker, English, Hindi in Devanagari, mood]`. Lines
with no entry are spoken as written; the visitors' entries are in English.

1. Add the new line's Hindi to `spoken.json`.
2. `python3 tools/audio/voice/gen_voices.py` gives new lines a quick Kokoro
   voice (about 5 s each) and removes the files of deleted lines.
3. `python3 tools/audio/voice/gen_vox.py --story [SPEAKER...]` replaces them with
   the better VoxCPM2 voice (30 s or more each on a CPU). It resumes where it stopped.
4. Let Godot import. `tests/unit/test_audio.gd` fails if more than 2% of story
   lines are unvoiced. Lines with format codes (`%d`) are never voiced.

To change a line's Hindi only, delete its .ogg first; `gen_vox.py` notices by itself.

Kokoro setup: `pip install kokoro-onnx soundfile`, model files from the
kokoro-onnx GitHub release `model-files-v1.0` into `~/tts` (or `KOKORO_DIR`);
its cast is `CAST` in gen_voices.py. VoxCPM2 setup is at the top of gen_vox.py;
its cast is `DESIGN` there, with one sample per voice in `voice/refs/`.

Moods (`MOODS` in gen_vox.py) set how a line is acted, its pace and loudness.
Street quarrels (`near_miss`, `bump`, `road_rage`, `honked_at`) have every line
in three tones: annoyed, angry, furious. `Audio.rage` picks the tone: it rises
each time Adi provokes someone and cools down in half a minute.

## Real voices

`tools/audio/booth/booth.html` is a page that opens in any browser. It shows
the lines of one character at a time, records them, and saves a zip with the
speaker's name and consent. `python3 tools/audio/booth/import_takes.py takes.zip`
puts them in `art/audio/human/` and adds the credit. Rebuild the page with
`make_booth.py` after changing lines or barks.

## In game

`Audio` autoload (src/audio/audio_director.gd): buses, dialogue voice with
ducking, barks, music and stings that follow missions and heat, ambience
beds by place, monsoon rain in July, car radio (R cycles stations), street
language filter (F7 cycles Clean / Mild / Full, saved in user://audio.cfg).
Engines: VehicleAudio on each Vehicle.
