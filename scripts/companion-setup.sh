#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$ROOT"

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "The Nightjar desktop companion currently supports Linux only." >&2
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "Python 3 is required. Install python3, then rerun npm run companion:setup." >&2
  exit 1
fi

missing=""
for tool in grim ydotool ydotoold; do
  if ! command -v "$tool" >/dev/null 2>&1; then missing="$missing $tool"; fi
done
if [[ -n "$missing" ]]; then
  echo "Missing desktop tools:$missing"
  install_kind=""
  if command -v pacman >/dev/null 2>&1; then
    install_kind=pacman
  elif command -v apt-get >/dev/null 2>&1; then
    install_kind=apt
  elif command -v dnf >/dev/null 2>&1; then
    install_kind=dnf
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
import secrets, sys, os, tempfile
path = Path(sys.argv[1])
lines = path.read_text(encoding='utf-8').splitlines() if path.exists() else []
key = 'DESKTOP_COMPANION_SECRET'
existing = next((line.partition('=')[2].strip().strip("\"'") for line in lines if '=' in line and line.partition('=')[0].strip() == key and not line.lstrip().startswith('#')), None)
if existing is None:
    lines.append(f'{key}={secrets.token_hex(32)}')
    data = ('\n'.join(lines).rstrip() + '\n').encode()
    fd, temp = tempfile.mkstemp(prefix='.env.', dir=str(path.parent))
    try:
        with os.fdopen(fd, 'wb') as stream:
            stream.write(data)
        os.chmod(temp, 0o600)
        os.replace(temp, path)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)
    print('Created a private DESKTOP_COMPANION_SECRET in .env.')
elif len(existing) != 64 or any(char not in '0123456789abcdefABCDEF' for char in existing):
    raise SystemExit('The existing DESKTOP_COMPANION_SECRET is invalid. Replace its value with 64 hexadecimal characters, then rerun setup.')
else:
    print('Existing DESKTOP_COMPANION_SECRET found; left it unchanged.')
PY

socket_dir="$(printenv XDG_RUNTIME_DIR 2>/dev/null || printf /tmp)"
socket_path="$socket_dir/nightjar-ydotool.sock"
daemon_pid=""
if [[ ! -S "$socket_path" ]]; then
  ydotoold --socket-path="$socket_path" --socket-perm=0600 >/dev/null 2>&1 &
  daemon_pid=$!
  export YDOTOOL_SOCKET="$socket_path"
  for _ in {1..20}; do
    [[ -S "$socket_path" ]] && break
    sleep 0.1
  done
  if [[ ! -S "$socket_path" ]]; then
    kill "$daemon_pid" >/dev/null 2>&1 || true
    daemon_pid=""
    echo "Note: ydotoold could not start (often /dev/uinput permissions). Screen viewing may still work; remote input may need local Linux permission setup."
  fi
fi
cleanup() {
  if [[ -n "$daemon_pid" ]]; then
    kill "$daemon_pid" >/dev/null 2>&1 || true
    wait "$daemon_pid" 2>/dev/null || true
    rm -f "$socket_path"
  fi
}
trap cleanup EXIT INT TERM

port="$(printenv PORT 2>/dev/null || printf 4173)"
echo "Starting Nightjar companion. Keep this terminal open while using the desktop panel."
echo "Open Nightjar on this same PC at http://localhost:$port or http://127.0.0.1:$port."
python3 "$ROOT/desktop-companion/companion.py"
