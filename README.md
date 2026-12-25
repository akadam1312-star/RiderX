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
| Retry / next level | Click | Tap |
| Pick a level | LEVELS button (top right) | LEVELS button |
| Everything else (shop, achievements, settings...) | MENU button (top left) | MENU button |

## What works

- **Riding and flipping.** Hold to speed up on the ground. Hold in the air to backflip; let go and the spin slows. A flip counts once you're within 25 degrees of a full turn.
- **Landing rule.** Land within 50 degrees of the slope and the flips bank into your chain. Land worse than that, or hit your head, and the run ends. A run also ends if you hit a spike without phase, or fall into a gap.
- **Scoring and chains.** Every flip is 1 point, so a double flip is 2, a triple 3, a quadruple 4. A perfect landing (within 12 degrees) adds 1 more. The chain counter resets after 3 seconds on the ground without a new flip.
- **Rides look.** Two-wheelers and the trike carry a crouched rider (helmet, gloves and boots in the ride's accent colour). Wheels are rims of short segments with turning spokes, see-through on bikes; cars have dark tyres with turning spokes, wheel wells, windows with a helmeted driver behind the glass, and lights. Every body is a side profile (`hull` in shared/Vehicles), painted in layers, so details sit just in front of the panel behind them; ghosts and flip outlines use only the silhouette layers.
- **Flip effects.** Kept subtle, like the reference. Every completed flip pops a clean outline off the bike: the ride's silhouette traced as a few slim cyan lines (shared/Outline works it out once per ride), and later flips in a chain stack a few more (up to 3). At 3+ flips in a chain the wheels catch white fire: a burning band round the back of each rim, flame tongues that curl back and up (a soft outer flame with a bright core) and keep changing shape, and a few embers drifting off. A perfect landing sends a white outline of the bike swelling out. Landing text ("double flip!", "perfect flip!") is small, slim and tilted, and pops out where you landed.
- **Phase.** The meter fills as you move forward and starts empty on every run. With a full meter, phase passes you through spikes and gives a speed boost, plus a little extra for each spike you pass. Teal phase blocks refill the meter.
- **Mythic phase effects.** While a mythic phases, its body fades smoothly into the dark (its glowing trim stays lit) and a spirit drawn in slim strokes of light takes over, instead of the usual flicker and afterimages. Dreadwake's is a shark that surfaces from under the road, swims with the car, then surges ahead, snaps its jaws and dives. Jade Wyrm's is a long dragon that coils round the car, then unwinds and flies on. Krampus's is Krampus himself (`shared/KrampusSpirit`), painted in full: a hooded giant in a fur-trimmed red robe who puts himself together out of cinders, eyes first, and looms over the car with his beard and broken chains streaming, birch switches raised and a sack of burning coal spilling out behind; then he brings the switches down, which leaves burning marks in the air, and burns away. Rothoof's is a dead reindeer (`shared/ReindeerSpirit`) that climbs out of the ground and gallops along with a light beating behind its bare ribs, a string of Christmas lights flying from its antlers and a red nose that lights the way, then drops its head, charges and falls to bones. Things drift off them the whole time (`shared/SpiritAura`): wisps peel off the body, motes and eye sparkles are left behind in the air, the eyes drag out a fading streak of light, a breathing aura surrounds the body, and it breaks up into motes as it goes. A ride gets one from `spirit` in shared/Vehicles, in colours worked out from its own paint (`PhaseSpirit.palette`): black rides are black smoke, white ones are white all through, the rest glow in their own colour. The spirit lies along the path the ride has taken, so it bends over hills and round loops and doesn't spin with a flip. All but the dragon stay behind the track. Low graphics leaves out the body fill, the aura, small details and most of the motes and wisps. The movement is pure maths in `shared/PhaseSpirit`; `client/BikeView` draws it.
- **Personal ghost.** When you finish faster than your best, that run becomes your ghost. It rides alongside you on later runs, and your best time shows top right.
- **Tutorial.** Boards behind the track teach one thing at a time: a little bike acts it out next to the button to press, under a short title. A board rides along above you while its lesson matters, then stays behind. The first jump is drawn life-size in the air (hold, let go), the track lights up where to phase, and a crash says what to do better. On a phone a hand on the screen shows the move as you ride: it holds, lets go, and taps the real PHASE button when it's time (shared/TapGuide decides, client/TapView draws). The first jump and the first spikes run in slow motion until you've done each once, on any device. Levels that bring something new (popping spikes, lifts, saws, cubes, loops, discs, curves, falling track, bars, anti-gravity) open with a board too. shared/LessonArt draws the pictures, client/LessonView shows them; `LevelKit.lesson` adds one to a level. tests/Tutorial.spec checks they're true and readable.
- **30 levels after the tutorial.** Finishing a level offers the next one; the LEVELS button jumps to any level. Each level keeps its own best time and ghost.
  - 1 to 3 (Rolling Start, Momentum, Big Air): terrain only. Spikes you jump over off a ramp, spikes that pop up and down so you time them, a phase jump (teal chevrons: phase on the run-up or you won't clear the gap), and a big drop finale for a crazy flip.
  - 4 to 6 (Lifts, Shuttles, Pistons): moving ground. Platforms ride up and down or slide across gaps. Few phase blocks, so you have to save your phase.
  - 7 to 11 (Saws, Cube Jumps, Spiked Squares, Turning Cubes, Gauntlet): bridges of rotating squares and triangles over spike pits that you ride across (Level 8 instead has spaced cube and triangle jumps you hop between, each after a flat run-in), some squares spiked so you phase through those, plus saws. Level 10 is cubes only, no spikes. Level 11 mixes everything; each of its spiked bridges has one spiked square. Phase blocks sit just before each group, plus one stretch of pop-up spikes with no phase block. Pop-up spike blocks are short (2-3 spikes) and stay hidden for about a third of their cycle.
  - 17 to 20 (Orbit, Float, Rollercoaster, Skylift): swinging and orbiting bars to time, anti-gravity, back-to-back loops and bowls, and a climb on lifts and updrafts with a float back down.
  - 21 to 25 (Broken Bridge, Freefall, Moonwalk, Sawmill, What Now?): crumbling islands, bigger and bigger drops, long low-gravity floats, saw rows to phase (one in mid-air), and terrain puzzles (a well, a paperclip, a pillar) where you work out whether to hold or let go.
  - 26 to 30 (Warp Speed, Clockwork, Carousel, Overdrive, The Summit): phase jumps too wide without a phase, a timing level with no phase blocks, long runs of moving discs, a mix of everything, and a finale that climbs a mountain and jumps off it.
- **Infinite mode.** Once you've finished the tutorial, PLAY starts it (it is in the LEVELS menu too; before that, PLAY rides the tutorial or the last level you picked). Every run is a new random course that never ends: the server picks a seed and builds the track a page (4 sections) at a time as you ride, and tells your client the score each page was built at so it builds the same one. Sections are simplified bits of the levels plus harder ones only found here (spiked square pairs, fast squares, spiked triangles, double shuttles, a row of bobbing saws, a pair of spinning bars), and momentum terrain: loop-de-loops (you need speed going in or you come off), a loop that throws you into a kicker, and swoops, where you jump onto the top of a deep curve that sweeps up into a launch ramp for a big jump. **The higher your score, the harder the next page**: near 0 it's mostly easy terrain and loops, around 15 points the moving ground, spin bars and swoops take over, around 45 the squares, spiked pairs and discs, by 70 it's as hard as levels 21-30 (broken bridges, freefalls, saws, five triangles), and by 150 it's the hardest daily levels (the tower wall, green lights, saw loops, narrow gaps, heavy air). `Infinite.CURVE` sets the pace; the sections from 70 on are in `shared/InfiniteHard`. Score is flip points plus points for every section you get past: 2 for an easy one up to 7 for the hardest (a "+N CLEARED" pops up), so both flipping and getting through obstacles score, and your high score is saved. **Shards** sit on the run-up before sections: none at the very start, then more (up to 4 per section) as your score climbs. Infinite shards bank at the end of every run, crash or not. After a phase section there's always a longer run-out, so phase speed wears off before the next jump. The score sits big near the top centre.
- **Race mode and duels.** RACE on the main menu opens the race panel. START RACE opens a race, and everyone on the server who has finished the tutorial gets a card with a JOIN button (at most one such call a minute). Once two players are in, it waits 15 seconds for more (up to 8), then everyone picks a map, and after a 4-second countdown it's GO. **Server races:** with 3 or more riders on the server, a race also opens by itself every 10 minutes. **Race bonus:** winning one of these server races with a 3-star finish pays 20 shards, if 3 or more riders were at the start; races a player starts and duels never pay it. All of these numbers are in `Config.Race`. **Map select:** for 8 seconds (`Config.Race.selectTime`) everyone sees all 30 levels as tiles, each with a small drawing of the level (shared/MapSketch), and the level you point at or pick flies past behind the tiles. Picks show live and can be changed until time runs out. The most picked map wins and a tie is drawn at random, if only some riders picked those picks count, and if nobody did it's any level; the rule is `MapVote.decide`. The debug menu has TEST MAP SELECT to see it alone. You see the other racers as see-through bikes with their names. A crash puts you back at the start and the race goes on, but your race clock keeps running from GO through every crash until you finish, so the time is how long the whole race took you. The race ends when everyone has finished, 30 seconds after the first finisher, or after 4 minutes; standings rank finishers by time, then everyone else by how far they got. The winner gets 100 bonus XP, second 50. **Win animations:** buy them in the shop (common Squish 40 and Fireworks 55, rare Breakthrough 80 and Liftoff 110, epic Reassemble 150 and Stunt Slam 210, legendary Monster Truck 300, Head On 420 and Black Hole 600 shards) and equip one; it plays when you win a race and when you finish a level (there it plays low on the screen, behind your time, stars and points; skipped with Reduced Motion on). With none equipped a race win gets a plain YOU WON with a glow pop. HEAD ON is seen from the front: the camera swings round, you charge straight at it and stop just short between fire jets. The first four are: MONSTER TRUCK (the finish bar sweeps past and you grow into a huge glowing monster truck with fire wheels), REASSEMBLE (you blow apart, the pieces slam back together up high with an impact frame, then swing glowing like a pendulum), SQUISH (the bar falls and squishes you flat, YOU WON rises out of the squished ride), BREAKTHROUGH (you smash through the bar and ride off in flames, fire left burning on the ground). Debug users can try any of them from the debug menu (TRY WIN cycles through them). DUEL challenges one player in the server; if they accept within 30 seconds, it's a 1v1 race. INVITE FRIENDS opens Roblox's friend picker; a friend who joins from that invite challenges you as soon as they're in (and is moved to your server if they landed in another). The list shows how often you've duelled each player and how many you won and lost, also for past opponents who are away; the score between you two is on the invite, the countdown and the result too. A duel counts from GO: leaving it is a loss, and if neither rider finishes it's played but won by nobody. Records are in the profile (shared/Rivals), the last 100 opponents. Each racer's run is still an ordinary server-checked run, so times can't be faked.
- **Moving things have their own colour.** Moving ground is magenta, spinning or moving spikes are pink-red; static track stays cyan and static spikes indigo.
- **Shards.** Every level holds 5 shards on the riding line (one over the jump-the-spikes gap). You pick them up while riding, but they only bank when you finish the level, and each shard banks once per player: replaying a level only offers the ones you missed. Banked shards show faint.
- **Achievement shards.** Hard achievements pay shards when they unlock, once per player: 15 for the milder ones (50 perfect landings) up to 60 for a quintuple flip or 100 points in infinite, and 100 for finishing every level, 520 in all. Easy ones pay nothing. The amounts are the `shards` fields in `shared/Achievements.luau`; the profile saves what each one paid, so changing an amount never touches shards already given. Players who had one before it paid get its shards the next time they join.
- **Star ratings.** Finishing a level earns 1 to 3 stars, rated on your score plus a time bonus (1 point for every second under the level's par time). Each level has its own thresholds in `shared/Stars.luau`, set from the test bot's runs: par is the bot's time + 10 s, 3 stars is 80% of the bot's rating, 2 stars at least 11 points, so a clean finish with no flips is 1 star. Stars pay shards: a level pays 2 / 5 / 10 in total for a best of 1 / 2 / 3 stars, and only the improvement is paid (going from 1 to 3 stars pays 8, replaying for the same stars pays nothing). The server rates the run from its own replay and the profile keeps each level's best. The finish screen says what the next star needs; the level picker shows your best stars under each level. Levels.spec checks the bot still earns 3 stars everywhere.
- **Rides and the shop.** 29 original rides besides the secret ones, all cosmetic (same physics, so runs stay fair):
  - Common: Phaser (starter), Pedal Pusher (bicycle), Torque (motorbike), Volt Cruiser (e-bike), Tri-Rider (3-wheeler), Furrow (tractor), Daily Driver (car).
  - Rare: Starline Coupe (car with a star emblem), Long Hauler (stretched chopper), Grand Stretch (limo), Workhorse (pickup truck).
  - Epic: Crusher (monster truck), Long Haul (cargo truck), Little Loco (mini train).
  - Legendary: Vortex GT, Aurora V12, Shadow Interceptor, Sunlance (endurance prototype), Riptide (electric speedster), Cinder Rally, Dune Baron (desert raider), Violet Regent (grand coupe), Moonliner (art deco streamliner). These are original supercars on purpose: real brand names, logos and characters can get a game taken down.
  - Mythic: Dreadwake (a black deep-sea prowler with a jet, a shark's fin and teeth), Jade Wyrm (a dragon with horns, folded wings and a barbed tail). Not always on sale: they turn up in the legendary market for one hour a day, and very rarely in loot boxes.
  - **Christmas rides.** Grim Sleigh (a red sleigh with a scythe and something in the sack) and Gingerdread (a hungry gingerbread house), both legendary, and two mythics: Krampus (ram's horns, chains, embers in his jaw) and Rothoof (a zombie reindeer with Christmas lights caught in its antlers). From December 1 to January 6 (UTC, every year; `shared/Season`), an hour has a 15% chance (`Market.CHRISTMAS_CHANCE`) that one of the legendary market's three places goes to one of them; 1 in 5 of those is Krampus and 1 in 5 Rothoof (`Market.CHRISTMAS_MYTHIC` covers both). They start at the usual 250 and 800 shards, are never in loot boxes and are sold at no other time, but stay yours. The shop shows them only while they're in stock, and they count towards your collection only once you own one.
  - **Recolors.** Every ride you can win or buy has one rare second paint job (Albino Dreadwake, Obsidian Wyrm, Toxic Crusher...), with coloured wheels no ordinary ride has. A ride out of a loot box is its recolor 10% of the time, and each ride that comes into the legendary market is one 5% of the time (mythics too), for that hour and at the usual starting price. A recolor is a ride of its own: saved, equipped and shown apart in the inventory, but it doesn't count towards the number of rides you have. The colours and both odds are in `shared/Recolors.luau`. In the loot box it comes out in the ordinary paint, then its own sweeps over it. The debug menu can unlock them all or preview a box with one. Keep odds in mind if boxes are ever sold, for Robux or for shards (which can be bought with Robux): Roblox has rules for paid random items, such as showing the odds first.
  - Prices (shards): common 2, rare 5, epic 10, set in `shared/Vehicles.luau`. These are always on sale.
  - **Legendary market.** Legendaries have their own shop tab. Three are on sale at a time, the same three everywhere, and they change every hour (dealt from a shuffled deck in `shared/Market`, so none comes back until the others have had a turn). Each starts at 250 shards, and every one sold makes that ride 10% dearer for the next buyer on any server, until the hour is over. The climb stops at 5 times the starting price (1250 shards, after 17 sales). For one random hour a day a mythic takes the middle place, starting at 800 shards and climbing the same way (up to 4000); the mythics take turns by the day. Sales are counted in MemoryStore (`server/LegendaryMarket`) with atomic updates; without it (Studio without API access) a server counts its own. The client sends the price it showed, and the server refuses if it has gone up since.
- **Level end sequence.** Your points fly in on a diagonal and slam down, the time bonus comes from the other side and crashes into them, and the total counts up, lighting each star as it reaches it. Then the XP and shards fly to their counters bottom left, which show a "+75 XP" and "+13" as they land. A click moves on at any moment and the counters go straight to their real numbers. The timing is pure maths in `shared/FinishShow`; `client/FinishUi` draws it. Races and crashes only show the plus beside the counters. Reduced Motion shows the end state straight away.
- **Infinite end screen.** Your points sit in the middle of a big rev counter. Flips, sections and distance slam in underneath one by one and throw their points up into the number, and the dial climbs towards a gold marker at your high score. Pass it and the whole dial turns gold; fall short and it says how many more you need. Then the XP and shards fly to their counters. The first click jumps to the full score, the next one rides again (infinite no longer restarts by itself). The server sends where the points came from (`Infinite.breakdown`). The timing is pure maths in `shared/InfiniteShow`; `client/InfiniteEndUi` draws it, and `client/Payout` is the XP and shard flight it shares with the level end.
- **Player levels and loot boxes.** Runs give XP: 5 per flip, plus 50 for finishing a level, or 1 per 50 studs in infinite (max 600 per run). Level n needs 100 + 25 × (n − 1) XP to go up. Every 5 levels earns a loot box, opened from the shop: 70% shards (3 to 8), 30% a ride (common 60%, rare 28%, epic 10%, legendary 2%, mythic 0.5%), and a legendary box has a 1 in 5 chance to hold a mythic instead. Overall that is about 1 box in 370 for a mythic and 1 in 210 for a legendary. A box ride you already bought refunds its price. What each box holds is decided by your user id and the box number, so the profile only stores XP and boxes opened, and saves from two servers can't hand out different prizes. Opening one shows a 3D crate that drops in; each tap makes it hop and pops the lid wider with more light pouring out. The light climbs through the rarity colours and only the last tap shows the real one; rarer prizes take more taps (shards 2 up to mythic 6). Then it winds up, the walls blow open and the prize rises out as a shape of light that cools into its real colours, with confetti for epic and legendary. The movement is pure maths in `shared/BoxShow`; `client/BoxOpening` draws it. Reduced Motion turns off the shake, flashes and sparks.
- **Daily and weekly challenges.** ACHIEVEMENTS on the main menu has a CHALLENGES button, which shows three daily tasks ("Land 20 flips", 2 / 3 / 5 shards) and three harder weekly ones (8 / 12 / 20 shards), the same for every player. Days reset at midnight UTC, weeks on Monday. The server counts them from its own replay of each run in every mode (server/ChallengeService) and pays the moment one is done, with a small card sliding in from the left. The tasks, goals and shards are the pools in shared/Challenges (tests/Challenges.spec checks that weekly ones stay harder, no task repeats two days running, and nothing pays twice). They are separate from any special daily courses.
- **GUI motion.** `client/Motion` holds every shared GUI movement (hover and press on buttons, light sweeps, slides, cascades, counting numbers, the light running round panel edges); its maths is in `shared/UiMotion`. Open and close panels only with `Hud.openPanel`, `Hud.closePanels` and `Hud.togglePanel`, and listen to the panel's `Open` attribute rather than `Visible`, which stays on while a panel slides away. Roblox's Reduced Motion setting turns the movement off.
- **Impact.** Every hit in a run (landing, crash, phase start) is sized once by `shared/Impact` and that one recipe drives the camera shake, kick and zoom snap (`shared/Shake`, `client/CameraController`), the sparks, shock rings (`shared/Rings`) and picture flash (`client/Fx`), and how far the body sinks on its wheels. Tune oomph there. Flashes are capped and at least half a second apart; Reduced Motion turns off the flash and camera hits.
- **The menu opens up step by step.** A new player sees only PLAY (the tutorial) and what opens next. Finishing the tutorial adds LEVELS and INFINITE, then each further level finished adds the next: SHOP and INVENTORY, ACHIEVEMENTS and CHALLENGES, LEADERBOARD, DAILY LEVELS, RACE. Reaching a player level does it too (2 to 7), so infinite players aren't left out. Each step shows a popup and a NEW tag on its cards. The order and pace are the `STEPS` list in `shared/Unlocks`, nothing else. What you've opened is saved and never closes again, and profiles from before v1.00 have everything open. Challenges only count, and races and duels only take you, once they're on your menu. TRY MENU in the debug menu shows every step without touching your profile.
- **Glass GUI.** PLAY, INFINITE and the level buttons crack under your finger and shatter when you let go: 3D pieces and loose letters fly past while the rest of the menu is blown away and the camera rushes in. The run is requested in the same frame, so none of it adds waiting. The break itself is `shared/Shatter` (pure, tested), drawn by `client/GlassFx`; use `GlassFx.breakable` and `GlassFx.shatter` for buttons that send you somewhere, and leave everyday buttons with the small spark ring that `Motion.button` adds by itself. The main menu also pulses with the music (`Music.loudness`, `UiMotion.hear`), lights the cards near the cursor, plays a note per card, and its title letters backflip when touched.
- **GUI skins.** The shop's GUI SKINS tab sells looks for the phase bar and the rest of the GUI (text outlines, buttons, panel edges, menu cards): Overgrown 20, Tidal 25, Laser Sight 30, Molten 30, Dark Goop 35, Thunder 35, 8-Bit 40, Cosmos 50 shards, always in stock. Hover a card to watch its bar charge, fill and go off; equip owned ones there or in the inventory. shared/HudSkins holds names, prices and colours, shared/BarArt draws the bars from plain and faded shapes (tests/BarArt.spec checks each one stays readable and clear of the text). To add a skin: an entry in HudSkins and a painter in BarArt.
- **Worlds.** The GUI skin that's on also changes the game world: track, obstacles, sky, background scenery, the specks in the air, sparks and lighting. Overgrown is a forest at night, Tidal is under the sea, Laser Sight a blacked-out city, Molten a volcano, Dark Goop a cave with things in it, Thunder a storm, 8-Bit a pixel sunset, Cosmos deep space; Classic keeps the original look. shared/WorldSkins holds the colours, shared/Scenery says what stands where, client/World hands out the colours that are on. tests/WorldSkins.spec checks that hazards, track, moving track, crumbling track, phase blocks and shards can't be mixed up (also colour-blind) and that white text stays readable. Level hints write `[giver]` and `[crumble]` instead of naming a colour. To add a world: an entry in WorldSkins and a painter in Scenery.
- **Debug menu.** A DEBUG button for the user ids in `Config.DEBUG_USER_IDS` (and anyone in Studio): +100 shards, +500 XP (loot boxes), unlock all rides, unlock all recolors, unlock all win animations or GUI skins, complete the next challenge, reset challenges, reset picked-up shards, reset profile, plus client-only buttons: TRY WIN (play any win animation), TRY SKIN (wear any GUI skin) and TEST LOOT BOX (play the opening for a shards/common/rare/epic/legendary/mythic prize without granting it). The server checks the id on every action.
- **Profiles are safe to save from two servers at once.** The shard balance isn't stored; it's worked out from banked shards minus prices of owned rides, and saves merge by union, so nothing is lost or duplicated.
- **Moving pieces are part of the simulation.** Platforms and hazards move as a function of run time, so the client and server agree on exactly where they are.
- **Look.** Dim cyan neon track (kept dim so you can read the landing surface), indigo spikes, teal glow over black, soft bloom. The bike has a dim glow and soft white wheels; only the flip outlines and phase are bright. All HUD text is white.

## How it fits together

```
src/shared   pure Luau, used by both sides
  Config         every tuning number and the game name
  BikeSim        deterministic fixed-step simulation (60 Hz)
  Track          ground queries over the level polylines, plus a spatial index so long
                 courses only check what's near the bike
  Prediction     client prediction with rewind/replay
  LevelKit       cursor-style helpers for writing levels (hills, kickers, gaps, platforms, hazards)
  Curve          curved track geometry: lines and arcs that can go past vertical and upside down
  Levels/        Tutorial and Level01-Level30 data
  Infinite       infinite mode: section list, difficulty weighting, seeded course builder, score
  InfiniteHard   its hard sections, from levels 21-30 and the hardest daily levels
  Vehicles       every ride: rarity, price and look (plain data)
  Recolors       the rare repaints: their colours, and how often one turns up
  PhaseSpirit    the spirits mythic rides turn into while phasing (SpiritKit: what they're drawn with)
  SpiritAura     wisps, motes and eye light that drift off those spirits
  ShardPacks     shard packs sold for Robux (sizes, developer product ids)
  Rivals         duel record against each player: counting, merging, the text shown (tested)
  Market         the hourly legendary market: which three are in, how prices climb
  Progression    XP per run, level curve, loot box rewards
  FinishShow     level end sequence: how the points, time bonus, XP and shards move
  BoxShow        loot box opening: how the crate, its pieces and the prize move
  Ghost, InputCodec, LevelRegistry, MapSketch, MapVote, Net, Types
src/server
  RunManager     authoritative runs: replays client inputs, scores, ends runs, banks shards
  Profiles       shards banked, rides owned/equipped (DataStore, merge-safe)
  WinAnims       win animations for sale (ids, names, prices)
  Ink            drawing with strokes of light, for the biggest win animations (pure);
                 Accretion (black hole), CutStorm and DragonRide use it, client/Brush shows it
  HudSkins       GUI skins for sale (ids, names, prices, colours)
  BarArt         draws the phase bar for each GUI skin (pure, tested)
  PhasePad       how the phone's PHASE button moves and looks (pure, tested); client/PhasePadView
                 shows it and vibrates the phone
  WorldSkins     colours of the game world for each GUI skin (tested)
  Scenery        background and sky of each world, and how they move (pure, tested)
  LegendaryMarket  legendaries sold this hour, shared by all servers (MemoryStore)
  Purchases      shard packs bought with Robux: ProcessReceipt and the purchase DataStore
  Receipts       the rules for handing out a purchase exactly once (pure, tested)
  ShopService    profile on join, shop and debug requests (all validated here)
  BestTimes      personal best + ghost in a DataStore (UpdateAsync keeps the faster)
  Leaderboards   infinite and daily level boards: rank, riders beaten, top list
  RaceService    race queue, duel invites, map select, countdown, rider positions, standings
  DuelService    duel records between players, friends who join from a duel invite
src/client
  RunController  input -> prediction -> HUD/effects; rewinds on server mismatch
  BikeView, LevelView, Hud, FinishUi, ShopUi, ShardsUi, BoxOpening, DebugUi, RaceUi, DuelUi, MapSelectUi, RaceView, CameraController,
  InputController, Theme, Skin, World
  (LevelView builds the level in 100-stud tiles around the camera and drops the ones
  behind it, so long courses never hold more than a screen or two of parts)
```

**The server decides the score.** The client sends only its inputs: one digit per tick for hold and phase. The server runs those inputs through the same `BikeSim`, so flips, score, crashes and finish times are all the server's results. Some limits on top of that:

- Inputs can't run ahead of the server's clock by more than half a second.
- Over-long or malformed batches end the run.
- A run that falls more than 5 seconds behind real time is ended, which blocks slow-motion play.

The client predicts locally so controls feel instant. Ten times a second the server sends its state. If the client's state for that tick differs, the client snaps to the server's state and replays its own inputs from there.

## Selling shards for Robux

Shard packs are listed in `src/shared/ShardPacks.luau`: 50 shards for 49 Robux, 130 for 99, 375 for 249, 850 for 499. Each needs a developer product:

1. Publish the game, then open it on the [Creator Hub](https://create.roblox.com/dashboard/creations) and go to **Monetization > Developer Products**.
2. Create one product per pack and set its price there. That is the price players pay.
3. Copy each product's id into `productId` in `ShardPacks.luau`. Packs with id 0 show as COMING SOON. All four packs have theirs since v1.24.

Purchases are saved in their own DataStore (`Purchases_v1`), one entry per purchase id, and Roblox is only told a purchase went through after that save worked. A repeated receipt never pays twice. To test in Studio, turn on **Game Settings > Security > Enable Studio Access to API Services**; purchases made in Studio are free.

## Tests and checks

These run without Studio, using Node and a WebAssembly build of Luau:

```
cd tools
npm install
node luau.mjs test    # simulation tests, including a bot that must finish every level
                      # (and must fail levels 7-10 without phasing, and fail a
                      # phase jump without phasing; every hazard group must fit
                      # inside one phase, so nothing deadly waits where it runs out;
                      # the bot also rides 28 random infinite courses, easy and hard)
node luau.mjs check   # strict type check of src/ against the Roblox API definitions
```

The headless checker can't type the giant `Enum` table, so it treats `Enum.*` as `any`. Studio and luau-lsp check those normally. Run `selene src` and `stylua --check src tests` for linting and formatting. CI runs the tests and the type check.

## Not done yet

- Levels 1 to 30 are checked by a bot in the simulation, not by a person. Expect to retune gaps and hazard timing after play-testing.
- Races and duels are within one server; no cross-server matchmaking yet.
- Sound and music.
- A start countdown. A run starts as soon as a level loads.
- Phase can be used anywhere when the meter is full. The design doc leaves "anywhere vs. set zones" open.
- A bot that sends perfect inputs at real-time speed would still be accepted. Input-only authority can't stop that; it would also get onto the leaderboards.
- Trademark check on the name.
