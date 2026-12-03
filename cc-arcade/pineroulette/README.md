# Pine Roulette

A touchscreen roulette table with a Pine3D wheel. The wheel has 16 pockets, 0 to 15. Tap the betting board to put chips on bets, then SPIN: the wheel turns, the ball runs the other way round the track, drops in and rides its pocket round to the gold pointer. Run `pineroulette` on an Advanced Computer or Advanced Monitor (39×19 minimum; 100×40 or larger shows the board in big letters). Use `--terminal` or `--monitor NAME` to pick the display.

Nothing is said by colour alone. The result is written under the wheel ("13 ODD"), tiles with chips say BET 10, and after a spin the tiles say WON 8 or LOST 5.

## Bets and payouts

0 is GREEN. Odd numbers are RED and even numbers are BLACK, and they alternate round the wheel. Because colour goes with odd and even, there is no separate RED or BLACK bet (Austen): the ODD tile is red and the EVEN tile is black, like the wheel. **0 loses every bet except a bet on 0.**

| Bet | Numbers | Pays | House edge |
|---|---|---|---|
| 0 | 1 | 14 to 1 | 6.25% |
| 1-5, 6-10, 11-15 | 5 each | 2 to 1 | 6.25% |
| EVEN (black) | 7 | 6 to 5 | 3.75% |
| ODD (red) | 8 | 4 to 5 | 10% |

"6 to 5" means a bet of 5 wins 6 (and gets its 5 back). EVEN covers seven numbers and ODD eight, because 1 to 15 has seven even numbers and eight odd ones, so ODD can't pay even money and still give the house its edge. Chips come in 5, 10, 20, 25 and 50 so every win is whole credits. To change a payout, edit `pays` in [`rules.lua`](rules.lua); `tests/roulette.lua` checks that every bet still favours the house.

## Controls

Tap a tile to put a chip of the current size on it; tap again to add another. The buttons along the bottom:

| Button | Does |
|---|---|
| CHIP 5 | Steps the chip size: 5, 10, 20, 25, 50 (inside the casino's `/casino-limits.json`) |
| CLEAR | Takes every chip back off the board (shown when there are chips) |
| SPIN | Spins (shown when there are chips) |
| SIGN OUT | Signs the player out (RESET on the practice meter). With nobody signed in, SIGN IN opens WHO ARE YOU? |

Bets stay on the board after a spin, so SPIN again repeats them. The whole board is capped at the casino's `maxBet` (64 by default). Keyboard: Z X C G for 1-5, 6-10, 11-15 and 0; E and O for EVEN and ODD; S or Space to spin; 1 to 4 for the buttons; Q to leave between spins.

## Money

Pine Roulette uses the same house wallet as Pine Jack and Pine Slots: on a house station it plays from the signed-in player's account, with PRACTICE when nobody is signed in or the house is offline; elsewhere, or with `--demo`, it uses a 100-credit practice meter. SPIN reserves the chips on the board plus the most the board could pay on any pocket, and settles once when the wheel stops. If the house misses the settlement, the table holds on RETRY until the payout is confirmed.

## Development

`python3 cc-arcade/tools/test_contracts.py --suite tests/roulette.lua` checks the wheel, the payouts and house edge, the reservation, and whole spins through the real game loop on a pretend monitor (small and big). `lua5.4 tools/screens/shoot.lua OUT 51 19 pineroulette` (from `cc-arcade`) renders screenshots.
