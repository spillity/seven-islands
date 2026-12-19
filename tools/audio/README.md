# Game audio

Every sound in the game is original: synthesised by the scripts here or
voiced with Kokoro-82M TTS (Apache-2.0 weights; output used under CC BY-SA 4.0
with the rest of the art). No recordings, sample packs or soundfonts.

| Folder | What | Made by |
|---|---|---|
| art/audio/*.wav | horns, siren | `python3 tools/audio/gen_horns.py` |
| art/audio/sfx/ | engines (idle/drive loops per vehicle), crashes, skids, doors, footsteps, UI, phone, dhol hits | `tools/audio/sfx/gen_engines.py`, `gen_sfx.py` |
| art/audio/amb/ | stereo beds (traffic, market, sea, chawl, night, rain, station) and one-shots (crows, koels, dogs, bells, trains, thunder) | `tools/audio/sfx/gen_ambience.py` |
| art/audio/music/ | title theme, stings, chase/tension/explore/festival loops, dhol practice backing, 3 radio stations (9 tracks + idents) | `tools/audio/music/compose.py` |
| art/audio/voice/ | every story line, `<md5("Speaker|text")[:12]>.ogg` | `tools/audio/voice/gen_voices.py` |
| art/audio/barks/ + data/audio/barks.json | NPC barks in Hindi/Marathi/English with Clean/Mild/Full levels | `tools/audio/voice/barks.py` + `gen_voices.py` |

## After editing dialogue

Run `python3 tools/audio/voice/gen_voices.py` (only new lines are rendered,
deleted lines' files are removed), then let Godot import. The unit test
`tests/unit/test_audio.gd` fails if more than 2% of story lines are unvoiced.
Lines with format codes (`%d`) are never voiced. Kokoro setup: `pip install
kokoro-onnx soundfile`, model files from the kokoro-onnx GitHub release
`model-files-v1.0` into `~/tts` (or `KOKORO_DIR`). The cast (voice, pitch,
speed per speaker) is `CAST` in gen_voices.py.

## In game

`Audio` autoload (src/audio/audio_director.gd): buses, dialogue voice with
ducking, barks, music and stings that follow missions and heat, ambience
beds by place, monsoon rain in July, car radio (R cycles stations), street
language filter (F7 cycles Clean / Mild / Full, saved in user://audio.cfg).
Engines: VehicleAudio on each Vehicle.
