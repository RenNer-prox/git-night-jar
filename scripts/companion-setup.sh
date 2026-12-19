#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$ROOT"
if [[ "$(uname -s)" != "Linux" ]]; then
  echo "The desktop companion setup currently supports Linux only." >&2
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "Python 3 is required. Install it, then rerun npm run companion:setup." >&2
  exit 1
fi
missing=""
for tool in grim ydotool ydotoold; do
  command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
done
if [[ -n "$missing" ]]; then
  echo "Missing desktop tools:$missing"
  install_kind=""
  if command -v pacman >/dev/null 2>&1; then install_kind=pacman
  elif command -v apt-get >/dev/null 2>&1; then install_kind=apt
  elif command -v dnf >/dev/null 2>&1; then install_kind=dnf
  fi
  if [[ -z "$install_kind" ]]; then
    echo "Install grim and ydotool with your distribution package manager, then rerun setup." >&2
    exit 1
  fi
  case "$install_kind" in
    pacman) install_display='sudo pacman -S --needed grim ydotool' ;;
    apt) install_display='sudo apt-get install grim ydotool' ;;
    dnf) install_display='sudo dnf install grim ydotool' ;;
  esac
  printf 'Install the missing packages with: %s\n' "$install_display"
  read -r -p 'Run that install command now? [y/N] ' answer
  if [[ ! "$answer" =~ ^[Yy]$ ]]; then
    echo "Install the packages, then rerun npm run companion:setup."
    exit 1
  fi
  case "$install_kind" in
    pacman) sudo pacman -S --needed grim ydotool ;;
    apt) sudo apt-get install grim ydotool ;;
    dnf) sudo dnf install grim ydotool ;;
  esac
fi
python3 - "$ROOT/.env" <<'PY'
from pathlib import Path
import os, secrets, sys, tempfile
path = Path(sys.argv[1])
lines = path.read_text(encoding="utf-8").splitlines() if path.exists() else []
key = "DESKTOP_COMPANION_SECRET"
existing = next((line.partition("=")[2].strip().strip("\"'") for line in lines
                 if "=" in line and line.partition("=")[0].strip() == key
                 and not line.lstrip().startswith("#")), None)
if existing is None:
    lines.append(f"{key}={secrets.token_hex(32)}")
    data = ("\n".join(lines).rstrip() + "\n").encode()
    fd, temp = tempfile.mkstemp(prefix=".env.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
        os.chmod(temp, 0o600)
        os.replace(temp, path)
    finally:
        if os.path.exists(temp): os.unlink(temp)
    print("Created a private DESKTOP_COMPANION_SECRET in .env.")
elif len(existing) != 64 or any(char not in "0123456789abcdefABCDEF" for char in existing):
    raise SystemExit("The existing DESKTOP_COMPANION_SECRET is invalid. Replace it with 64 hexadecimal characters, then rerun setup.")
else:
    print("Existing DESKTOP_COMPANION_SECRET found; left it unchanged.")
PY
echo
echo "Setup complete. The desktop companion will start automatically with Flux."
echo "Start Flux normally with: npm start"
echo "For development mode, use: npm run dev"
echo "The companion runs only in this local Wayland session and stays loopback-only."
