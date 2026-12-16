# PhaseFlipper (working name)

An original 2D side-view stunt bike game for Roblox: ride a glowing cyan line, flip off ramps, land clean to keep your chain, and phase through indigo neon spikes.

The name isn't trademark-cleared yet. To rename the game, change `Config.GAME_NAME` in `src/shared/Config.luau` (plus `name` in `default.project.json` if you want the place file renamed too).

## Run it

1. Install the tools: [Aftman](https://github.com/LPGhatguy/aftman) (`aftman install`) or Rokit. This gives you Rojo, Selene and StyLua.
2. `rojo serve`, then connect from the Rojo plugin in Roblox Studio. Or build a place file with `rojo build -o PhaseFlipper.rbxl` and open it.
3. Press Play. The run starts straight away.

Saving personal bests needs a published place with **Enable Studio Access to API Services** turned on. Without it, bests last only for the session, and the server prints a warning.

## Controls

| | PC | Mobile |
|---|---|---|
| Accelerate (ground) / flip (air) | Hold left mouse (or W / Up) | Hold anywhere |
| Phase | Space | PHASE button |
| Retry | Click | Tap |

## What works

- **Riding and flipping.** Hold to speed up on the ground. Hold in the air to backflip; let go and the spin slows. A flip counts once you're within 25 degrees of a full turn.
- **Landing rule.** Land within 50 degrees of the slope and the flips bank into your chain. Land worse than that, or hit your head, and the run ends. A run also ends if you hit a spike without phase, or fall into a gap.
- **Scoring and chains.** The nth flip in a chain is worth 100 × n. A perfect landing (within 12 degrees) adds a bonus. The chain resets after 3 seconds on the ground without a new flip.
- **Flip effects.** Every completed flip pops cyan outlines off the bike. The more flips in the chain, the more outlines stack (up to 5). At 3+ flips the wheels go white-hot neon with sparks, and the bike stays cyan.
- **Phase.** The meter fills as you move forward and starts empty on every run. With a full meter, phase passes you through spikes and gives a speed boost, plus a little extra for each spike you pass. Teal phase blocks refill the meter.
- **Personal ghost.** When you finish faster than your best, that run becomes your ghost. It rides alongside you on later runs, and your best time shows top right.
- **Level 1 is a tutorial.** On-screen tips along the track teach riding, flipping, landing and phase (with mobile wording on touch devices). Curved kickers, a big drop, a long launch, and three spike floors that each need phase.
- **Look.** Dim cyan neon track (kept dim so you can read the landing surface), indigo spikes, teal glow over black, soft bloom. The bike has a dim glow and soft white wheels; only effects like flip outlines and white-hot wheels are bright.

## How it fits together

```
src/shared   pure Luau, used by both sides
  Config         every tuning number and the game name
  BikeSim        deterministic fixed-step simulation (60 Hz)
  Track          ground queries over the level polylines
  Prediction     client prediction with rewind/replay
  Levels/Level1  level data (polylines, spikes, phase blocks, finish)
  Ghost, InputCodec, LevelRegistry, Net, Types
src/server
  RunManager     authoritative runs: replays client inputs, scores, ends runs
  BestTimes      personal best + ghost in a DataStore (UpdateAsync keeps the faster)
src/client
  RunController  input -> prediction -> HUD/effects; rewinds on server mismatch
  BikeView, LevelView, Hud, CameraController, InputController, Theme
```

**The server decides the score.** The client sends only its inputs: one digit per tick for hold and phase. The server runs those inputs through the same `BikeSim`, so flips, score, crashes and finish times are all the server's results. Some limits on top of that:

- Inputs can't run ahead of the server's clock by more than half a second.
- Over-long or malformed batches end the run.
- A run that falls more than 5 seconds behind real time is ended, which blocks slow-motion play.

The client predicts locally so controls feel instant. Ten times a second the server sends its state. If the client's state for that tick differs, the client snaps to the server's state and replays its own inputs from there.

## Tests and checks

These run without Studio, using Node and a WebAssembly build of Luau:

```
cd tools
npm install
node luau.mjs test    # simulation tests, including a bot that finishes the level
node luau.mjs check   # strict type check of src/ against the Roblox API definitions
```

The headless checker can't type the giant `Enum` table, so it treats `Enum.*` as `any`. Studio and luau-lsp check those normally. Run `selene src` and `stylua --check src tests` for linting and formatting. CI runs the tests and the type check.

## Not done yet

- Not yet run inside Roblox Studio. It was built and checked headless (Rojo build, strict types, simulation tests). Test it in Studio before anything else, and tune the feel there.
- Moving obstacles, more levels, infinite mode.
- Duels, live ghosts and any other multiplayer.
- Cars and cosmetics, shards, XP, milestone loot boxes.
- Sound and music.
- A start countdown and a level select. Today it's one level, and it starts as soon as you join.
- Phase can be used anywhere when the meter is full. The design doc leaves "anywhere vs. set zones" open.
- A bot that sends perfect inputs at real-time speed would still be accepted. Input-only authority can't stop that; leaderboards would need extra checks.
- Trademark check on the name.
