# Music — Bombay Tera Adda

All tracks in this folder are **original works by the Bombay Tera Adda project**, licensed
**CC BY-SA 4.0** like the rest of `art/`. They are composed and synthesised in code
(`tools/audio/music/`: `instruments.py`, `score.py`, `compose.py`, `compose_more.py`). The
instruments are made with numpy/scipy maths: no samples, no soundfonts and no loops or recordings
taken from anyone else. All melodies are original; none imitate an existing song or artist.

Where it says **voice**, the voice is from **Kokoro-82M TTS, Apache-2.0** (`kokoro-v1.0.onnx`,
voices `hf_alpha`, `hf_beta`, `hm_omega`, `hm_psi`). The lyrics and chants are original.

Format: Ogg Vorbis, stereo, 32 kHz, q2–2.5. Peaks are at or below −1 dBFS. Music beds sit at about
−17 to −19 dB RMS, radio tracks and stings at about −15 dB.
Rebuild everything with `python3 tools/audio/music/compose.py`, or a single track with
`python3 tools/audio/music/compose.py loop_tension`. The build is deterministic because it uses
fixed seeds. TTS phrases are cached in `/home/user/scratch_music/tts_cache`, and without Kokoro
the vocal layers are skipped.
Check levels and loop seams with `python3 tools/audio/music/check_music.py`.

**Loops** are seamless. Their reverb tails are folded back onto the start, so set the importer
to loop the whole file. `dhol_practice_100` loops from 2.0 s, after a 2 s lead-in.

## Score

| file | dur | bpm | key / raag flavour | notes |
|---|---|---|---|---|
| title_theme.ogg | 90.0 s | 80 | D, Yaman (Lydian) | loop. Bansuri, santoor, harmonium, strings, tabla keherwa, wordless voices |
| loop_explore_day.ogg | 50.0 s | 96 | G major (Bilawal) | loop. Warm daytime driving: e-piano, santoor arps, dholak, shaker, bansuri tune |
| loop_explore_night.ogg | 49.2 s | 78 | A, Kafi (Dorian) | loop. Mellow lo-fi: e-piano 9th chords, swung boom-bap, sitar-like pluck melody, tabla, vinyl crackle |
| loop_tension.ogg | 53.3 s | 90 | C, Bhairavi (Phrygian) | loop. Sneaky: low tabla bayan slides, plucked bass creep, low string drone, sitar question / shehnai answer |
| loop_chase.ogg | 54.9 s | 140 | E, phrygian dominant (Basant Mukhari-ish) | loop. Chase / wanted |
| loop_festival.ogg | 55.4 s | 104 | C, Khamaj | loop. Ganeshotsav street band. Voice: crowd chant (Kokoro) |
| dhol_practice_100.ogg | 21.2 s | 100 | (percussion) | dhol-tasha practice pattern for the rhythm mission. Loops from 2.0 s |
| sting_mission_start.ogg | 4.5 s | 120 | D, Yaman | |
| sting_mission_pass.ogg | 5.0 s | 132 | D major | |
| sting_mission_fail.ogg | 4.6 s | 100 | (comic "wah-wah" descent) | |
| sting_wanted.ogg | 4.2 s | 140 | (dissonant strings hit, tasha roll) | |
| sting_cleared.ogg | 4.8 s | 90 | D major | |
| sting_chapter.ogg | 8.0 s | 100 | D, Yaman | dhol-tasha flourish |

## Radio (invented stations)

### Bambai Beat 98.3 — filmi-style pop
| file | dur | bpm | key / raag flavour | notes |
|---|---|---|---|---|
| ident_bambai.ogg | 6.0 s | 120 | E major | santoor, strings, shehnai. Voice (Kokoro `hf_alpha`, English): "Bambai Beat, ninety-eight point three!" |
| radio_bambai_1.ogg | 91.5 s | 112 | E major | dholak + kick/clap loop, synth strings, shehnai hook, wordless vocal pad, sitar intro |
| radio_bambai_2.ogg | 96.3 s | 96 | A, Asavari (minor) | romantic ballad: harmonium, strings, wordless "aa" vocal hook doubled by bansuri, sitar break |
| radio_bambai_3.ogg | 82.8 s | 124 | D, Khamaj | dance number: synth lead hook, shehnai verse, santoor intro |

### Gully Signal 91.1 — desi hip-hop
| file | dur | bpm | key / raag flavour | notes |
|---|---|---|---|---|
| ident_gully.ogg | 5.1 s | 90 | C#, Bhairavi | boom-bap hits, 808 glide, sitar. Voice (Kokoro `hm_psi`, English): "Gully Signal, nine one one!" |
| radio_gully_1.ogg | 81.1 s | 90 | C#, Bhairavi | boom-bap, tabla chops, sitar riff, dark pad. Voice: original Hindi hook and lines (Kokoro `hm_psi`, `hm_omega`) |
| radio_gully_2.ogg | 93.6 s | 140 (half-time) | F, Asavari (minor) | trap: 808 bass, hat rolls, synth lead riff, tabla chops. Voice: original Hindi hook and lines (Kokoro `hm_omega`, `hf_alpha`) |
| radio_gully_3.ogg | 86.8 s | 84 | G, Kafi (Dorian) | laid-back boom-bap, shehnai riff, tabla. Voice: original Hindi hook and lines (Kokoro `hf_beta`, `hm_psi`) |

### Koliwada FM 104 — Koli / Marathi folk feel
| file | dur | bpm | key / raag flavour | notes |
|---|---|---|---|---|
| ident_koli.ogg | 5.6 s | 76 (6/8) | G, Khamaj | dholki, shehnai, harmonium. Voice (Kokoro `hm_omega`, Devanagari): "कोळीवाडा एफ एम, एकशे चार" |
| radio_koli_1.ogg | 85.6 s | 76 (6/8) | G, Khamaj | boat song: shehnai calls, answered by mandolin, bansuri and wordless voices. Dholki, manjira, harmonium, waves |
| radio_koli_2.ogg | 85.6 s | 132 | A, Khamaj | fast lavani-style dholki, harmonium lead, shehnai, ghungroo, tuntuna drone |
| radio_koli_3.ogg | 92.1 s | 112 | E, Khamaj | Koli dance: dhol, dholak, mandolin "banjo" tremolo, call and response with voices. Voice: "होय!" shouts (Kokoro) |
