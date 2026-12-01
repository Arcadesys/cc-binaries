#!/usr/bin/env bash
# Pine Tube converter on a Raspberry Pi (Raspberry Pi OS / Debian), as a service that
# starts on boot. Run it on the Pi as your normal user (it asks for sudo once):
#
#   curl -fsSL https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/pinetube/server/setup-pi.sh | bash
#
# Run it again any time to update. What it does:
#   * installs ffmpeg if it is missing (apt)
#   * puts the converter in ~/pinetube with its own yt-dlp (a Python venv)
#   * uses Node as yt-dlp's JavaScript runtime if the Pi has it, else installs deno
#   * adds the systemd service "pinetube": starts on boot, runs at low priority so
#     games stay smooth, updates yt-dlp each time it starts and restarts once a week
#   * prints the converter address and your approval page
#
# Settings (optional, as environment variables):
#   PINETUBE_NAME=house.local   this Pi's name on the home network (default: hostname.local)
#   PINETUBE_PORT=8460          the converter; point a tunnel here
#   PINETUBE_ADMIN_PORT=8461    the approval page; home network only, never tunnel it
#   PINETUBE_MEDIA=~/Videos     also play your own video files from this folder
#   PINETUBE_FUNNEL=0           don't open the Tailscale Funnel tunnel to port 8460
set -euo pipefail

DIR="$HOME/pinetube"
PORT="${PINETUBE_PORT:-8460}"
ADMIN_PORT="${PINETUBE_ADMIN_PORT:-8461}"
NAME="${PINETUBE_NAME:-$(hostname).local}"
RAW="https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/pinetube/server/pinetube_server.py"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"

say() { printf '\n\033[1;33m%s\033[0m\n' "$*"; }

say "1/5 ffmpeg"
if ! command -v ffmpeg >/dev/null; then
  sudo apt-get update -q && sudo apt-get install -y -q ffmpeg
fi
if ! python3 -c 'import venv, ensurepip' 2>/dev/null; then
  sudo apt-get install -y -q python3-venv
fi
ffmpeg -version | head -1

say "2/5 the converter in $DIR"
mkdir -p "$DIR/cache"
if [ -n "$HERE" ] && [ -f "$HERE/pinetube_server.py" ]; then
  cp "$HERE/pinetube_server.py" "$DIR/pinetube_server.py"
else
  curl -fsSL "$RAW" -o "$DIR/pinetube_server.py.new" && mv "$DIR/pinetube_server.py.new" "$DIR/pinetube_server.py"
fi

say "3/5 yt-dlp"
[ -x "$DIR/venv/bin/python3" ] || python3 -m venv "$DIR/venv"
"$DIR/venv/bin/pip" install -q -U pip "yt-dlp[default]"
if command -v node >/dev/null; then
  echo "JavaScript runtime: node $(node --version)"
elif ! command -v deno >/dev/null; then
  "$DIR/venv/bin/pip" install -q -U deno
  echo "JavaScript runtime: deno (pip)"
fi
"$DIR/venv/bin/yt-dlp" --version

say "4/5 the pinetube service"
MEDIA_ARG=""
if [ -n "${PINETUBE_MEDIA:-}" ]; then MEDIA_ARG="--media ${PINETUBE_MEDIA/#\~/$HOME}"; fi
sudo tee /etc/systemd/system/pinetube.service >/dev/null <<UNIT
[Unit]
Description=Pine Tube converter (YouTube for ComputerCraft)
Wants=network-online.target
After=network-online.target

[Service]
User=$USER
WorkingDirectory=$DIR
Environment=PATH=$DIR/venv/bin:/usr/local/bin:/usr/bin:/bin
# A fresh yt-dlp each start: YouTube changes often and old ones stop working.
ExecStartPre=-$DIR/venv/bin/pip install -q -U "yt-dlp[default]"
ExecStart=$DIR/venv/bin/python3 -u $DIR/pinetube_server.py --port $PORT --admin-port $ADMIN_PORT --cache $DIR/cache --name $NAME $MEDIA_ARG
Restart=always
RestartSec=10
# Restart weekly (which updates yt-dlp again).
RuntimeMaxSec=7d
# Lower priority than games and video on this Pi.
Nice=10
IOSchedulingClass=idle

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable pinetube >/dev/null 2>&1
sudo systemctl restart pinetube

say "5/5 checking"
for _ in $(seq 1 60); do
  if curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then break; fi
  sleep 2
done
if ! curl -fsS "http://127.0.0.1:$PORT/health"; then
  echo "The converter did not answer. See: journalctl -u pinetube -n 50"
  exit 1
fi
TUNNEL=""
if [ "${PINETUBE_FUNNEL:-1}" != 0 ] && command -v tailscale >/dev/null; then
  say "Tunnel: Tailscale Funnel to port $PORT (the approval page stays private)"
  if sudo tailscale funnel --bg "$PORT" >/dev/null; then
    TUNNEL="https://$(tailscale status --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')"
    sleep 3
    curl -fsS "$TUNNEL/health" >/dev/null 2>&1 && echo "Tunnel answers: $TUNNEL" || echo "Tunnel set up; it can take a minute to answer: $TUNNEL"
  else
    echo "Funnel didn't start. It may need turning on for your tailnet: https://login.tailscale.com/admin/acls"
  fi
fi
KEY="$(cat "$DIR/cache/admin-key.txt")"
IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
cat <<DONE


  Pine Tube converter is running.

  CONVERTER:          http://localhost:$PORT on this Pi
                      (home network: http://$NAME:$PORT or http://$IP:$PORT)
  APPROVE REQUESTS:   http://$NAME:$ADMIN_PORT/admin?key=$KEY

  Bookmark the approval page. Players ask for videos in Minecraft, and only the
  ones you approve there play. It only answers on your home network.

  TUNNEL (public):    ${TUNNEL:-none. Point your tunnel at http://localhost:$PORT, never $ADMIN_PORT}

  The Vercel front door (pinetube/vercel/vercel.json in cc-binaries) forwards to
  the tunnel address. If it changed, put the new one there.

  Minecraft server on this network: allow the Pi in the world's
  serverconfig/computercraft-server.toml, above the \$private deny rule:

  [[http.rules]]
      host = "$IP"
      action = "allow"

  and restart the Minecraft server. Logs: journalctl -u pinetube -f
DONE
