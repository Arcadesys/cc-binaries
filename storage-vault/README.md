# Storage Vault

A 3D show of your Refined Storage network on an Advanced Monitor, drawn with Pine3D.

It looks like the cyberspace city in *Hackers* (1995): a black void, a glowing blue grid
for a floor, dark towers traced in neon edges, and a disk drive outlined in cyan. Dull
item colours (grey, brown, dark blue) are swapped for bright ones so every tower glows.

- **The disk drive** stands in the middle. Its 8 disks light up as the network fills:
  green while filling, yellow past three quarters, red when full. The bridge only reports
  the whole network's fill, so the disks show that total, filling in order. They are not
  your real disks one by one.
- **Item towers** stand behind it, one for each of your 8 biggest items. Each crate is
  10 times more than the one below: 1 crate is under 10 items, 6 crates is about a million.
- **Flying cubes:** when an item goes up, cubes fly from its tower into the drive. When it
  goes down, they fly out.
- **Camera:** it cuts between shots like a sports broadcast. First a slow orbit of the
  whole vault, then a close-up of the drive, then the items that changed most. A yellow
  plate marks the item on screen.
- **Big words:** under the picture, the item's name and count in big letters, with the
  change since the last scan (for example `+1,024`). Nothing depends on colour alone.

Tap the monitor for the next shot. Press `Q` on the computer to stop.

## Install

On the computer, type:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/storage-vault/install.lua
```

To try it without a network, add `demo` to the end of that line. It starts on its own
whenever the computer turns on. Afterwards, type `vault` (or `vault demo`) to start it.

## What to connect

- An **Advanced Monitor**. Bigger is better; 4 x 3 blocks or more looks good.
- An **RS Bridge** from Advanced Peripherals, next to the computer or on a wired modem.
  An ME Bridge works too.

It reads the bridge every 5 seconds with `getItems` (or `listItems`), `isOnline`,
`getUsedItemStorage` and `getTotalItemStorage` (on Advanced Peripherals 0.8, as in ATM10,
the total is `getMaxItemStorage`, which it also reads).

## Tests

From this folder: `lua5.4 tests/run.lua`. Add a folder name to also save screen dumps,
then turn them into pictures with `python3 ../cc-arcade/tools/screens/png.py FOLDER`.
These use a pretend monitor and bridge, not a real network.
