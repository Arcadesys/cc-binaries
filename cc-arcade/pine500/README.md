# Pine 500

A driving game for CC:Tweaked: the Pine Grand Prix's cars and scenery, with you at the wheel. Walls and cars are solid, and hard hits wreck cars, in the spirit of the old *Indianapolis 500* PC simulation. Up to four players race, one computer each. Bots drive every car without a person.

## Playing together

Put a wireless, ender or wired modem on every computer and open Pine 500 on each (`pine500`, or the PINE 500 install, which boots into it).

- **The first computer hosts.** It looks for a race for a second and a half, finds none, and becomes the host.
- **Every other computer finds that race and joins it**, in the lobby or in the middle of a race (it takes over a bot's car).
- **The host starts the race** with ENTER or START, and picks the track (M) and the laps (L): 5, 10 or 20.
- **A player who drops out** is replaced by a bot and gets the same car back. A fifth player waits for a free car.
- **If the host leaves**, the others find each other and one of them hosts. That race ends; start a new one.

With no modem, or with `--solo`, it is you against three bots. `--hard` starts on HARD. `--join [ID]` never hosts. `--terminal` and `--monitor NAME` pick the screen (39 x 19 or bigger, colour).

## Easy and hard

The host picks with E, or the EASY / HARD button in the lobby. Every new game starts on **EASY**.

| | EASY | HARD |
|---|---|---|
| Gas and brakes | The car does both. BRAKE still stops it. | You do |
| Steering | It follows the road; you lean it left and right. It won't run you off the road. | Steering help can be turned off (T) |
| Top speed | About two thirds | Full |
| Walls and other cars | A bump slows you down. No damage, no spins, no wrecks. | Damage, spins and wrecks |
| Bots | Slower, and they wait for you | Racing speed |

EASY is for the people in the race; the bots can still wreck each other. Bends are called before you reach them on both: **< LEFT** or **RIGHT >** in big letters on that side, with two notes down for left and two notes up for right.

In simulated races, a pretend driver who never steers, or steers most of a second late, finishes every EASY race without a crash.

## Spectator screen

`pine500 --watch` (or the PINE 500 SCREEN install, which boots into it) shows the race to people who are not driving. Give that computer a modem and Advanced Monitors. An 8 x 6 wall is the best size; 39 x 19 characters is the smallest.

- It finds the race by itself, waits when there is none, and never hosts or takes a car. Any number of screens can watch.
- **Its home is a chase camera**, behind one car. Cars with a person in them get more time than bots.
- **It looks for things happening** and cuts to them at once: a crash, a spin, two cars close together, a new leader, and the finish. Then it goes back to chasing.
- When nothing is happening it takes a short look from another camera now and then: trackside, the driver's seat, the air, head on, the whole track.
- Everybody's place is down the left, and the car on screen is named along the bottom in its own colour, in giant letters on a wall.
- Touch it, or press V, for the next camera. Backspace quits. There is no QUIT button for passers-by to press.
- It is always free, also on a casino house station.

## Controls

| Action | Keys | Touch or mouse |
|---|---|---|
| Gas | W or Up | GAS (stays on until BRAKE) or the middle of the picture |
| Brake, then reverse | S, Down or Space | BRAKE |
| Steer | A/D or Left/Right | LEFT and RIGHT, or the sides of the picture |
| View: behind, driver, above | V | MENU, VIEW |
| Steering help on or off | T | MENU, STEER HELP |
| Menu, help | P, H | MENU, HELP |
| Quit | Backspace | MENU, QUIT |

**Steering help** starts on. The car follows most of each bend, and LEFT and RIGHT lean it gently across the road. Turn it off to do all the steering yourself; then a car can slide and spin.

## Tracks

| Track | Feel |
|---|---|
| PINE SPEEDWAY | A wide oval. Flat out all the way round, in traffic. |
| GRAND PRIX | The casino race's own circuit, a little wider. You have to brake for the bends. |
| LAGUNA SECA | The real circuit's layout: the Andretti Hairpin, the climb up the Rahal Straight and the drop through the Corkscrew. A long lap, about twice the others. |

Laguna Seca is drawn at about a third of its real size, with its hills to the same scale. The shape was measured from OpenStreetMap (© OpenStreetMap contributors, ODbL) and the heights from the AWS terrain tiles. The road is wider than life for its size, and the tightest corners are opened out a little to fit it. The hills are for the eye: cars don't slow down going up them.

## Crashing

- **Scrapes** cost damage. Damage takes away top speed, up to 18%. At 100% the car is a wreck.
- **A knock on the corner** of a car spins it round. The driver gathers it up and carries on.
- **A hard hit** on a wall or a car wrecks it. Wheels and bodywork fly off, and the biggest ones tumble. The view cuts to a trackside camera.
- **The wreck stays on the road** for 3.5 seconds, and everybody else has to miss it. Then you get a fresh car in the same place, which passes through the others for a moment.
- **YELLOW FLAG** says there is a crash ahead and on which side. **CAR LEFT** and **CAR RIGHT** say someone is beside you.
- **SLIPSTREAM**: tucked in close behind another car, you go faster.

## Sounds

Attach a speaker to hear them. They are simple beeps, buzzes and thumps in the manner of an eighties arcade racer, one for each thing:

| What you hear | What it means |
|---|---|
| A buzz that climbs | Your engine, and how fast you are going |
| A high warble | Your tyres are sliding: you are at the limit in a bend, or spinning |
| A lower chirp that falls, with a hiss | You are braking |
| A soft rumble | You are on the grass |
| A small thump | You touched something. A hard thump: that did damage |
| A long rattle of thumps | A crash |
| Two notes down, or two notes up | A bend to the left, or to the right |
| Three beeps, high then low then high | Yellow flag: a crash ahead |
| Two beeps up | A new lap. Four: the last one |

A spectator screen with a speaker plays the car it is showing.

## How it works

- `world.lua` is the whole game with no clock, screen or network: driving, walls, contact, wrecks, laps and the finish. It runs ten ticks a second, each in three steps, on the courses it lays with `derby/scene.lua` (`scene.use`).
- `bot.lua` drives the other cars with the same controls a person has.
- `net.lua` speaks rednet protocol `pine-500-v2`. The host owns the only copy of the race and sends each player a snapshot every tick; players send only what they are holding. It finds the game the way Pine Face does.
- `tv.lua` directs the spectator screen: which car, which camera, and when to cut. A screen sends `watch` instead of `join` and gets the same snapshots.
- `app.lua` guesses every car forward between snapshots (`world.glide`), so steering answers at once.
- `sound.lua` plays note blocks. `App:feel` works out what the tyres are doing from how the car moved, so nothing extra is sent over the network.
- `render.lua` draws the 3D picture, `ui.lua` the dashboard, lobby and buttons.

On a casino house station a race costs one credit and winning on HARD pays 2 iron (`casino/prizes.lua`). Everywhere else it is free.

## Tests

`python3 cc-arcade/tools/test_contracts.py --suite tests/pine500.lua` runs the driving, the crashes, whole bot races, network games between up to seven pretend computers, the controls, the screens at three sizes and the real event loop. `lua5.4 tools/screens/pine500.lua OUTDIR` (from `cc-arcade`) draws the pictures, and `tools/screens/pine500tv.lua` those of the spectator screen.

It has not been played between real Minecraft computers yet.
