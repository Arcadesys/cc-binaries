-- Factory Manager installer, on a fresh simulated 1 MB computer.
-- Run with: python3 factory-manager/tests/ccsim.py
local INSTALLER = "/src/factory-manager/install.lua"
local FILES = { "fm.lua", "data.lua", "view.lua", "view3d.lua", "search.lua", "send.lua", "sound.lua", "sounds/ask.dfpwm",
    "vendor/Pine3D.lua", "vendor/betterblittle.lua", "vendor/LICENSE" }
local VAULT = { "vault.lua", "scene.lua", "bigtext.lua" }
local STARTUP = 'shell.setAlias("fm", "/factory-manager/fm.lua")\nshell.run("/factory-manager/fm.lua")\n'

local function read(p)
    local h = fs.open(p, "r")
    if not h then return nil end
    local s = h.readAll()
    h.close()
    return s
end
local function put(p, s)
    fs.makeDir(fs.getDir(p))
    local h = fs.open(p, "w")
    h.write(s)
    h.close()
end
local function screen() return __screen.text() end
local function installed(T)
    for _, f in ipairs(FILES) do
        T.eq(read("/factory-manager/" .. f), read("/src/factory-manager/" .. f), "installed " .. f)
    end
    for _, f in ipairs(VAULT) do
        T.eq(read("/factory-manager/vault/" .. f), read("/src/storage-vault/" .. f), "installed vault " .. f)
    end
end

-- What ArcadeOS left on Austen's computer: about 870K of files and a startup.lua.
local function oldArcadeOS()
    put("/startup.lua", 'shell.run("/arcadeos/boot.lua")\n')
    put("/arcadeos/boot.lua", "-- old")
    for i = 1, 8 do put("/pkg/arcade/big" .. i .. ".lua", ("x"):rep(105000)) end
    put("/home/notes.txt", "keep me")
end

-- A small factory: RS Bridge, an induction matrix, a busy and an idle machine,
-- and a 39x19 Advanced Monitor.
local function factory()
    local mon = __newScreen(39, 19, true)
    local base = { 39, 19 }
    mon.setTextScale = function(s)
        mon.scale = s
        mon.resize(math.floor(base[1] / s), math.floor(base[2] / s))
    end
    _G.__devices = {
        rs_bridge_0 = { types = { "rs_bridge" }, methods = {
            getItems = function() return { { name = "minecraft:iron_ingot", count = 500 } } end,
            getUsedItemStorage = function() return 100 end,
            getTotalItemStorage = function() return 1000 end,
        } },
        inductionPort_0 = { types = { "inductionPort" }, methods = {
            getEnergy = function() return 800 end, getMaxEnergy = function() return 1000 end,
            getEnergyFilledPercentage = function() return 0.8 end,
        } },
        crusher_0 = { types = { "crusher" }, methods = { getEnergyUsage = function() return 40 end } },
        crusher_1 = { types = { "crusher" }, methods = { getEnergyUsage = function() return 0 end } },
        monitor_0 = { types = { "monitor" }, obj = mon },
    }
    return mon
end

return {
    { "fresh computer: one command installs and starts it, no reboot", function(T)
        T.ok(shell.run(INSTALLER), "installer ran")
        installed(T)
        T.eq(read("/startup.lua"), STARTUP, "starts at boot")
        T.eq(shell.resolveProgram("fm"), "factory-manager/fm.lua", "fm command")
        T.ok(screen():find("Factory Manager stopped.", 1, true), screen())
        T.ok(fs.getFreeSpace("/") > 700000, "uses little space: " .. fs.getFreeSpace("/"))
    end, script = { { "char", "q" } } },

    { "old ArcadeOS is removed when asked, user files kept", function(T)
        oldArcadeOS()
        _G.__answers = { "y" }
        T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
        T.ok(not fs.exists("/arcadeos"), "arcadeos gone")
        T.ok(not fs.exists("/pkg"), "pkg gone")
        T.eq(read("/home/notes.txt"), "keep me", "home kept")
        T.ok(not fs.exists("/startup.lua.bak"), "the ArcadeOS startup is not kept")
        T.eq(read("/startup.lua"), STARTUP, "starts at boot")
        installed(T)
        T.ok(screen():find("ArcadeOS removed.", 1, true), screen())
    end },

    { "answering N keeps ArcadeOS; the install still fits or says why", function(T)
        oldArcadeOS()
        _G.__answers = { "n" }
        local ok = shell.run(INSTALLER, "--no-run")
        T.ok(fs.exists("/arcadeos/boot.lua"), "arcadeos kept")
        if ok then
            installed(T)
        else
            T.ok(screen():find("Not enough disk space.", 1, true), screen())
            T.ok(not fs.exists("/factory-manager"), "nothing half-installed")
        end
    end },

    { "another program's startup.lua is saved, not lost", function(T)
        put("/startup.lua", "print('mine')\n")
        put("/startup.lua.bak", "older")
        T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
        T.eq(read("/startup.lua.bak"), "older", "old backup untouched")
        T.eq(read("/startup.lua.bak2"), "print('mine')\n", "saved")
        T.eq(read("/startup.lua"), STARTUP, "ours")
    end },

    { "running it twice is fine", function(T)
        T.ok(shell.run(INSTALLER, "--no-run"), "first")
        T.ok(shell.run(INSTALLER, "--no-run"), "second")
        T.ok(not fs.exists("/startup.lua.bak"), "no backup of our own startup")
        installed(T)
    end },

    { "a failed download changes nothing", function(T)
        put("/startup.lua", "print('mine')\n")
        local ok = shell.run(INSTALLER, "--base", "https://example.invalid/none", "--no-run")
        T.ok(not ok, "reports failure")
        T.ok(screen():find("Nothing was changed.", 1, true), screen())
        T.ok(not fs.exists("/factory-manager"), "no files")
        T.eq(read("/startup.lua"), "print('mine')\n", "startup untouched")
    end },

    (function()
        local mon
        local function lit()
            local n = 0
            for _, c in pairs(mon.cells) do if c[3] ~= colors.black then n = n + 1 end end
            return n
        end
        return { "after install: Storage Vault on the monitor, tap the bottom row for text, Q quits", function(T)
            mon = factory()
            T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
            T.ok(shell.run("fm"), "fm ran")
        end, script = {
            function()
                assert(mon.scale == 0.5, "the vault uses the sharpest text size, got " .. tostring(mon.scale))
                assert(lit() > 200, "vault picture drawn: " .. lit())
                local panel = __screen.text()
                assert(panel:find("FACTORY MANAGER", 1, true), panel)
                assert(panel:find("Page: VAULT", 1, true), panel)
                local _, h = mon.getSize()
                os.queueEvent("monitor_touch", "monitor_0", 5, h)
            end,
            function()
                local text = mon.text()
                assert(text:find("POWER 80%", 1, true), text)
                assert(text:find("1 OF 2 BUSY", 1, true), text)
                assert(__screen.text():find("Page: STATUS", 1, true), __screen.text())
            end,
            { "char", "q" },
        } }
    end)(),

    { "on boot, startup.lua starts it", function(T)
        local mon = factory()
        T.ok(shell.run(INSTALLER, "--no-run", "--yes"), "installer ran")
        -- reboot: a new shell runs startup.lua
        shell.setAlias("fm", nil)
        T.ok(shell.run("/startup.lua"), "startup ran")
        local panel = screen()
        T.ok(panel:find("Factory Manager stopped.", 1, true), panel)
    end, script = { { "char", "q" } } },
}
