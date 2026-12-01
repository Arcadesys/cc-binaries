-- Runs one command line in a fresh shell set up like a booted computer (program
-- paths, aliases) but without running /startup.lua. Used by smoke.lua's T.start.
local allow = settings.get("shell.allow_startup")
settings.set("shell.allow_startup", false)
shell.run("/rom/startup.lua")
settings.set("shell.allow_startup", allow)
shell.run(...)
