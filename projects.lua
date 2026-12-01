-- The list of programs in this repository. The installer (install.lua) reads
-- this file, so adding a program to the menu means adding one entry here.
-- tests/test_installer.lua checks that every folder with an installer is listed.
--
-- Fields:
--   id         short name for the command line:  install loot
--   name       shown on the menu
--   blurb      one plain sentence about what it does
--   needs      what to have ready (shown on the menu, one per line)
--   runs       "computer" or "turtle"
--   path       the project's own installer, relative to the repository root
--   dir        where it installs (the menu says "installed" when this exists)
--   subbase    optional: the installer wants --base pointing inside a folder
--   directory  optional: run the installer from this folder instead
--   after      optional: what to do next, shown once it is installed
--   example    optional: options you can add on the command line
return {
    {
        id = "fm", name = "Factory Manager",
        blurb = "Factory dashboard on a monitor: power, storage, machines, alerts, and item search with SEND.",
        needs = { "Advanced Monitor", "RS Bridge (storage)", "Chest by the bridge (for SEND)" },
        runs = "computer", path = "factory-manager/install.lua", dir = "/factory-manager",
        after = "Type fm to start it. Tap FIND, type a name, tap SEND.",
    },
    {
        id = "loot", name = "Loot Provider",
        blurb = "Listens on the wireless network. Ask for an item and it lands in a chest.",
        needs = { "RS Bridge", "Wireless Modem", "Chest touching the bridge" },
        runs = "computer", path = "loot-provider/install.lua", dir = "/loot-provider",
        after = "Run: set loot.output east   (the chest side). Then type loot.",
        example = "--startup --client",
    },
    {
        id = "vault", name = "Storage Vault",
        blurb = "A 3D show of your Refined Storage network: towers for your biggest items, cubes flying in and out.",
        needs = { "Advanced Monitor", "RS Bridge (or try demo)" },
        runs = "computer", path = "storage-vault/install.lua", dir = "/storage-vault",
        after = "It starts at boot. Type vault to start it now.",
        example = "demo",
    },
    {
        id = "wallpapers", name = "Pine Wallpapers",
        blurb = "Looping 3D scenes for a big monitor wall. Tap the monitor for the next scene.",
        needs = { "Large Advanced Monitor" },
        runs = "computer", path = "wallpapers/install.lua", dir = "/wallpapers",
    },
    {
        id = "arcade", name = "Pine Games and Arcade",
        blurb = "Slots, blackjack, bowling, golf, a dungeon crawler and more. Each cabinet runs on its own computer.",
        needs = { "Advanced Monitor", "Disk drive for card keys (casino games)" },
        runs = "computer", path = "cc-arcade/get.lua", dir = "/arcade",
        example = "pineslots --startup",
    },
    {
        id = "screensaver", name = "Screensaver",
        blurb = "A screensaver for any idle computer.",
        needs = { "Any computer" },
        runs = "computer", path = "cc-screensaver/install.lua", subbase = "/cc-screensaver",
        dir = "/cc-screensaver",
    },
    {
        id = "turtleos", name = "TurtleOS",
        blurb = "Jobs for turtles: a small operating system that runs jobs. Reboots when it finishes.",
        needs = { "A turtle" },
        runs = "turtle", path = "cc-turtleos/install.lua", dir = "/turtleos",
        example = "--no-reboot",
    },
    {
        id = "factory", name = "cc-factory",
        blurb = "Turtle automation: mining, tunnels, farms and building from a plan.",
        needs = { "A turtle", "Read SAFE_MINING.md before mining" },
        runs = "turtle", path = "cc-factory/dist/factory.lua", directory = "/cc-factory", dir = "/cc-factory",
        after = "Run: cd /cc-factory   then: turtle_os",
    },
}
