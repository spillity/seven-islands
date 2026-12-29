# Online: friends in the same city

Two modes on the first screen (`scenes/title.tscn`, `src/ui/title_screen.gd`):
**Story**, the game as it was, and **Online**, up to 8 friends in one city with
guns and vehicles, no police, no missions, no money and few people about.

## How it fits together

```
 game A ──┐                              every game runs its own player, the
 game B ──┼── room server ── game D      vehicles it last used and a share of
 game C ──┘  (passes packets on)         the people and traffic near it
```

* **The line** (`NetLink`) is a plain WebSocket, because a browser can open
  nothing else. It lives under the root, `NetLink.current` is null in the story,
  and everything Online hangs off that.
* **The room server** knows nothing about the game. There are two that must stay
  alike: `src/net/room_server.gd` inside a computer's game, for friends on one
  Wi-Fi, and `tools/net/worker/worker.js` for the internet on Cloudflare's free
  plan, where a room is a five-letter code. `NetServer.ROOMS` holds its address;
  while that is empty only the Wi-Fi kind is offered.
* **Nobody is in charge.** Each game tells the others about its own things 15
  times a second (`Online._send`) and shows theirs a moment late
  (`NetTrack`, 0.12 s plus however much the line wobbles), so they move smoothly.
  Anybody can leave at any time and takes only their own things with them. (In a
  Wi-Fi room the server is inside the game of whoever opened it: when they quit,
  the room closes and the others go back to the first screen.)
* **Whoever is hit decides.** The shooter's game sees the hit on its own screen
  and says so; the victim's game takes the health, and says when it fell.
* **Taking a friend's car**: touching or entering an empty one, or a car in
  their traffic, makes it yours at once (`CLAIM`). If somebody was quicker the
  old owner says no (`DENY`).
* **Packets** (`NetPack`) come from strangers' computers: a reader never trusts
  them, a short or silly one is dropped. Change `PROTO` (also in worker.js) with
  any change of the format; different versions refuse each other politely.
* **The story is safe**: `StoryState.for_keeps` is false Online, and then
  nothing writes a save.

About 2 KB/s goes out from each player. 24 people and 22 cars in all are shared
out between the games (`Online.PEOPLE`, `Online.CARS`).

## Cheat codes

Enter (or /) opens a box; type the word, Enter. With more than one friend a
number picks who gets it. `src/net/cheats.gd` does them, `cheat_box.gd` is the
box. Their packets are 60 to 62. PROTO did not change: an older copy just
ignores them.

| Word | What it does | Again after |
|---|---|---|
| UPARSE | orbital strike on a friend: 3 s of siren, then a red ring goes off | 60 s |
| CHAPPAL | a flying chappal hunts a friend until it hits | 30 s |
| KAUWA | crows follow a friend and mess up their screen for 15 s | 40 s |
| VADAPAV | you are a giant for 20 s | 45 s |
| NAACHO | everybody drops their guns and dances for 5 s | 60 s |

Whoever was just picked cannot be picked again for 30 s, unless somebody else
is picked first. The codes leave
matches alone: no box while you play, nobody in a match can be picked, and
NAACHO passes them by. A race can switch them off altogether:
`online.cheats.off = "Not during a race."`, and "" to switch them on again.

## On the road together

Getting to a game is meant to be as good as the game (Aarsh, Dec 29 2026: "the
main fun part is driving to diff games in online with ur friends").

* **Chalo** (`src/net/chalo.gd`). G lists the games by distance; picking one
  calls everybody, and G again comes along. All get the same route and a list of
  who is how far. The first car there wins 3 points, the next 2, the rest 1
  (friends in one car share its place; the "1st" column of the score). The game
  begins when all are in, or 45 s after the first, also for whoever is still on
  the road. A card at the end says who slid most, hit most or came without a
  scratch. Nobody runs a trip: everyone says which one they are on, how far
  they have to go and when they got there, and all computers come to the same
  end. A new game with a place in `GroundGames` is in the list by itself.
  "Play a game now" in the pause menu still puts you there at once.
* **Full cars** (`Companion.seats`, `friend_seat`). Three ride along in a car or
  an auto, two behind the rider of a scooter. Whoever rides along can take a gun
  out (1 to 6 or Q) and shoot, never at the friends they sit with.
* **Chai** (`road_chai.gd`). Sliding, a friend's wind, close passes and staying
  within 28 m of a friend fill the cup, a crash spills some, Shift drinks it.
  Whoever is behind on a trip gets half as much again.
* **Bumps** (`Online._bump`, `_hear_bump`). My screen works out what two loose
  cars would do, I keep my share and the friend is sent theirs. Till their word
  is back their car gives way here by itself (`nudged`).
* **T** puts a stuck vehicle back on the road, pointing along the route. An
  engine recovers by itself, dents stay.

The packets are BUMP (70) and MORE (71: my seat, my trip points, my trip), last
in a packet; `PROTO` unchanged. Tests: `tests/unit/test_chalo.gd`;
`try_online.py --players tripper,tripper1,tripper2` rams a friend, fills a car
and drives everybody to the kites (about 100 s). `-- --online-host --trip-bot
[--trip-kinds=hatch,auto] [--trip-legs=FIRST,HOW_MANY]` drives from game to game
with real keys and says where time was lost, and `--net-bot=poser,1
--shots-out=DIR` takes pictures of full cars and of every list.

## Cricket and football

Gully cricket in Sagar Stadium and four-a-side football on the ground behind it
(`src/net/games/`). Eight places each: friends take them as they join, computer
players have the rest. E at the ground, "Play a game" in the pause menu, or J after a friend's
call begins or joins a match; joining takes you there.

- `GroundGames` hangs in `Online`, holds both matches and is all the rest of
  the game talks to: my keys (`take_input`), my camera, the pins, the packets.
- `GroundMatch` is what both have in common. Whoever began the match is its
  *umpire*: their computer runs the computer players and the score and says how
  things stand with every packet (`GAME`, about 250 bytes). The others ask it
  for things (`GAME_ASK`). If the umpire leaves or goes quiet for long, the
  friend with the lowest number carries on from the last word.
- A ball is a `BallFlight`: how it set off, from which every computer works out
  the same path on the room's clock. Bat on ball is judged on the batter's own
  computer, a kick on the kicker's, so a slow line does not spoil the timing.
- `SportPose` plays the moves (bat, bowl, dive) on top of anybody's skeleton,
  `GroundSet` is the stumps, lines, goals and boards.

Cricket keys: hold Space for power and let go as the ball arrives (held too long,
the bat comes down by itself, late); A, S or D has to match the side the ball
lands on (`CricketMatch.reads`). The rope is an oval, 48 by 40 m. Football keys:
WASD, Shift to sprint, Space for a slide tackle, hold Q to shoot and P to pass
the way you face; it has its own view up the pitch, so W is always towards their
goal. Computer players stand off whoever has the ball and go in now and then
(`STAND_OFF`, `ROOM`).

Both chunks go last in a packet and carry their own length, so `PROTO` stayed
the same: a copy from before them reads everything else as usual.

## Holi and dahi handi

Both are `GroundMatch` games like cricket and football (eight places, friends
and computer players, E at the place, the pause menu, J after a friend's call).

- **Holi** (kind 3, on the green by Chowpatty, `holi_match.gd`): water balloons,
  two minutes, two teams. Hold the button, let go to throw where you look; a
  ring shows where it will burst. A splash is a point, a direct hit two, and it
  colours whoever it wets (`holi_paint.gdshader`, a second skin). Six balloons,
  blue drums fill them up, saris hung up stop them, and a gold matka in the
  middle gives one throw that drenches everybody near. The umpire flies the
  balloons and judges the hits.
- **Dahi handi** (kind 4, a maidan among the chawls at Grant Road,
  `handi_match.gd`): each team keeps the story's dhol beat (J and K) and its
  pyramid climbs; misses make it sway and fall. Twelve beats in a row earn a pot
  of water for the other pyramid (E). At four tiers one of the team stands on
  top and swings at the pot (Space, when the mark is in the green). Every
  computer judges its own beats and sends the count, so a slow line costs
  nobody their timing.

`PartyFx` makes their splashes. No new packet types; `PROTO` is unchanged.
`tests/unit/test_party_games.gd` plays both in seconds, and
`tools/net/try_online.py --match holi|handi --players a,b` plays them for real.

## Kites, carrom and fishing

Three more in the same frame (`GroundMatch`), begun and joined the same way,
places without a friend played by the computer.

- **Kites** (`kite_match.gd`, kind 5), Chowpatty, 8 places, everyone for
  themselves, 2:30. W A S D fly, left mouse hauls the string in (and saws; it
  takes breath), right mouse lets it out. The kites fly on one flat sheet of
  sky, so two strings cross or they do not. Each flies its own kite and says
  where it is; the umpire alone wears strings down and gives the points
  (2 a cut, 1 for catching a loose kite). Gusts come from the room's clock.
- **Carrom** (`carrom_match.gd`, `carrom_sim.gd`, kind 6), the yard by Adi's
  building, 4 places. A strike is one message: every computer rolls the same
  discs in the same fixed steps from it, and the umpire's board is the last word.
  22 s without a strike and the computer strikes for you.
- **Fishing** (`fishing_match.gd`, kind 7), a 3 minute contest, heaviest basket
  wins. From the shore only: Darya Darwaza, Sea Curve and Machhi Bandar
  (`SPOTS`; places are found along the quay by the map's water). Cast, strike
  when the float goes under, reel without tearing the line. My own bites and
  fights are mine to work out, the umpire is told what was landed.

`SportPose` 40 and up are their moves. `tests/unit/test_small_games.gd` plays
whole matches; `try_online.py --match kites|carrom|fishing --players a,b`.

## City races and the local train dash

Both are `RoamMatch` (`src/net/games/roam_match.gd`), a `GroundMatch` that goes
through the city: no ball, no teams, one `Run` a place, nobody gets in once it
has set off, and computer players only fill up to 5 or 6. Kinds 9 and 10, no new
packet types, `PROTO` unchanged. They start from the pause menu, J, or E at
their pin.

* **City race** (`city_race.gd`). Keys 1 to 5 vote for a course while it gathers
  (`race_course.gd`: hatchbacks, autos, scooters, taxis, motorbikes; each course
  is worked out from the map alike on every computer). Everybody gets the same
  vehicle. Sliding, sitting in a rival's wind and slipping past traffic fill the
  chai meter, Shift burns it. A dabba holds one thing, E uses it: chai (speed),
  kela (a peel on the road) or Horn OK please (spins whoever is near). Whoever
  is behind gets the better ones. Gas in the last 0.75 s before CHALO is a
  perfect start; T puts you back on the road. Everybody's own computer drives
  them and tells the umpire when they crossed the line. The umpire moves the
  computer racers along the line; they ease off or hurry with the friends' place.
* **Train dash** (`train_dash.gd`). Rides a real timetabled local, which the
  room's clock keeps the same for all. When it stops, run up the platform (Shift
  spends dum, Space jumps luggage, chai gives dum, click shoves) and get in as
  far forward as you dare: miss it and an auto drops you at the back of the next
  platform. In the door it is a rhythm game: D in from the pole, A out for the
  vada pav, Space to hold; eight in a row moves you one door forward. Hop off at
  the second stop to get further up, or stay. At the third jump while it brakes
  (under 6.5 m/s is clean) and run for the exit. The umpire only gives out doors
  and runs the computer players. Platforms squeezed by a road are left out.
  Holding forward follows a platform round its bend. `SHUT` and `LATE` in
  `train_dash.gd` name the platforms with a building across them: after a map
  change near a station, run along its platforms again.

`tests/unit/test_roam_games.gd` plays both in seconds, and `tools/net/try_online.py
--match race --course 0..4` or `--match dash` with `--players a,b` for real.

## Auto football and the Baraat Express

Aarsh picked these two out of ten ideas on Dec 29 2026.

* **Auto football** (`auto_football.gd`, kind 11, a `GroundMatch`). On Anda
  Maidan, two sides of autos and a ball as tall as they are, 3 minutes and then
  up to a minute until somebody scores. Everybody drives a real auto. Whoever's
  auto meets the ball works out where it goes (`strike`, on the driver's own
  computer, so it answers at once) and tells the umpire, as with a boot in
  football; the ball is a `BallFlight`. Shift is chai (five cups on the pitch
  fill it), E hops, T turns the camera that keeps the ball in view on and off.
  Computer players make three a side; places 6 and 7 are only there for friends.
  The boards are solid only on the computer of somebody who plays.
  `areas.json`, "auto_ground", keeps the trees off the pitch.
* **Baraat Express** (`baraat.gd`, `baraat_props.gd`, kind 12, a `CityRace`
  without gates, dabbas and peels). Everybody on one side: one friend drives the
  pickup with the groom and the cake, the others ride ahead on motorbikes.
  Cows go when somebody holds the horn, barricades when a bike goes through
  them (the pickup can too, but the cake feels it), relatives for sweets (E).
  Crows come for the cake until an escort honks beside it. Three stars: there,
  in time, four tiers left. The next round somebody else drives; if the driver
  leaves, the next friend climbs in where the pickup stood. Computer escorts
  fill up to four, and are slower to clear a block a friend is close to.
  `RaceCourse.BARAAT` has the three ways to go, `Baraat.blocks_of` puts the
  blocks in the same places on every computer, so only who cleared which is
  sent. The cake is a spring (`Baraat.swing`) on the driver's computer.

`tests/unit/test_auto_games.gd` plays both with the umpire alone;
`try_online.py --match autofootball` or `--match baraat --course 0..2`, with
`--players a,b`, for real.

## Adding an activity

Races, train dash, Holi, kites, football, cricket, boats and fishing, dahi handi
and carrom come one at a time. Give each its own file in `src/net/` with its own
packet numbers from 40 up, started by one player and joined by the rest; use
`link.room_age` as the clock that all share, and let each player's own game
decide what happened to that player.

## Testing

* `tests/unit/test_online.gd`: packets, smoothing, the room server, no saving.
* `tools/net/try_online.py` starts real copies of the game with bots, compares
  where each saw the others with where they were, and checks riding, shooting,
  taking a car and being run over. `--lag 80,60`, `--kill rider@30`,
  `--shots watcher:DIR`, `--url ws://127.0.0.1:8787/room/ABCDE`.
  `--ride 7` is the other plan, a full room of 8: riders get on and off scooters
  and taxis while one friend shoots at the first. `--stall "biker:6,4"` freezes
  that copy for 4 s every 6 s, as a browser does while it loads streets.
  `--gun rocket` has the shooter use another gun (names in `weapon_defs.gd`).
  "The rider was never run over" is usually the bot driving past: run it again.
* `-- --new-game --gun-bot [--gun-only=ladi,rocket] [--shots-out=DIR]` fires every
  gun at three goons, prints shots, hits and time to the first fall, and tries a
  rocket jump. The katta misses its mark often, by design.
* A browser that loads says nothing for seconds. A friend's vehicle therefore
  stays until its owner, talking, leaves it out (`Online._follow`), and their
  name says "(loading)". Hits wait on the line until their game goes on.
* `tools/net/try_online.py --players caster,mark` uses every cheat code.
* `tools/net/try_menu.gd`: opens and joins a room by the buttons of the first screen,
  on the live server.
* By hand: `godot --path . -- --online-host --name=A` and
  `godot --path . -- --online-join=127.0.0.1 --name=B`.
* The internet server on this computer: `cd tools/net/worker && npx wrangler dev`.

`tools/net/try_online.py --match cricket --players a,b,c` (or `football`) has that
many copies play one whole match, 5 to 8 minutes, and checks they agree on the
score. `tests/unit/test_ground_games.gd` plays whole matches in seconds.

## The internet server

It runs on Aarsh's free Cloudflare plan at the address in
`src/net/net_server.gd`. To put a new version up: `cd tools/net/worker`,
`npx wrangler login` (Aarsh presses Allow), `npx wrangler deploy`,
`npx wrangler logout`. If Cloudflare ever asks for a card, stop there.

## The browser version for friends

https://bta.bombay-adda.workers.dev, on the same free plan as a Worker with only
files. `?room=QWERT` behind it fills in the room. To put a new version up:

    godot --headless --export-release Web /tmp/web/index.html
    godot --headless -s res://tools/web/sound_pack.gd -- /tmp/web/sound.pck
    python3 tools/web/pack.py /tmp/web /tmp/bta
    cd /tmp/bta && npx wrangler deploy      # sign in and out as above

Give friends a new version whenever `NetPack.PROTO` changes: different versions
refuse each other.
