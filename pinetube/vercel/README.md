# Pine Tube front door (Vercel)

The public address ComputerCraft talks to. It runs **no code**: `vercel.json` only
passes Pine Tube's own paths (`/health /load /info /frames /audio /request /library`)
through to the converter on the RetroMachine Pi, over the Pi's tunnel. The Pi does all
the work. Everything else, including the approval page, is not passed on.

Because it is only rewrites, it uses no serverless function time.

Set up once: Vercel dashboard, Add New, Project, import `Arcadesys/cc-binaries`,
Root Directory `pinetube/vercel`, no framework, Deploy. Project name `pinetube`.
Every push to main redeploys it.

If the Pi's tunnel address changes, change `PI_TUNNEL` addresses in `vercel.json`.
