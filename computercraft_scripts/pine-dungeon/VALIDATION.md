# Pine Dungeon validation

The game has four authored floors; each has a reachable exit, every locked door has a key on its floor, and floor 2's ladder can only be reached through its door. Unit checks cover combat, monster turns, healing, gold and potion pickup, stairs, victory/death, pause/help state, foreign-touch filtering, minimum button sizes, and Pine3D drawing at 39×19 and 51×19. Unit checks also cover keys and doors, chests and vault chests, the golden apple, spike timing, creeper hiss/explode/fizzle, skeleton arrows and reloading, and a sound for each. A bot player (`tests/bot.lua`) driven only through ordinary world actions wins the full four-floor campaign (98 turns, 4 hearts left).

The GUI integration runner drives the actual application dispatcher with queued keyboard or monitor-touch events. With relative movement, both modes finished the earlier three-floor campaign; the four-floor runtime run has not yet been repeated in CraftOS-PC. The monitor run also shrinks below the supported display size, restores the monitor, detaches it, resumes on the terminal, and exits with the original terminal palette restored. Actual timing results and screenshots are in the companion output bundle.

The installed CraftOS-PC application was inspected at 51×19 and in an exact 39×19 window. The first-person corridor, persistent full ASCII floor map, enlarged map, forward/backward movement, turn-in-place, and two-row tap targets were visually reviewed.

On the relative-control GUI integration run, the keyboard and monitor campaigns drew frames in the installed CraftOS-PC. The companion output bundle records their `os.epoch` draw-call measurements; these are not Minecraft frame timings.

Minecraft/ATM10 and physical Advanced Monitor validation remain separate gates.
