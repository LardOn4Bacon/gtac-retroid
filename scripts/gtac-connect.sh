#!/usr/bin/env bash
# Read host:port from the server file and start the GTA Connected launcher.
# An empty file gets a commented example and this script exits. It does not
# pick a server on its own.
set -u

CONFIG_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/gtac-retroid
SERVER_FILE=$CONFIG_DIR/server
HERE=$(dirname -- "$(readlink -f "$0")")

write_example() {
  mkdir -p "$CONFIG_DIR"
  cat >"$SERVER_FILE" <<'EOF'
# GTA Connected server, one host:port line.
# Example (documentation address, not a server this repo contacts):
# 203.0.113.10:22000
EOF
}

server_line() {
  local line
  server=""
  while IFS= read -r line || [ -n "$line" ]; do
    case $line in
      '' | [[:space:]]'#'* | '#'*)
        continue
        ;;
    esac
    # Trim surrounding whitespace.
    line=${line#"${line%%[![:space:]]*}"}
    line=${line%"${line##*[![:space:]]}"}
    case $line in
      '' | '#'*)
        continue
        ;;
    esac
    server=$line
    return 0
  done <"$SERVER_FILE"
  return 1
}

if [ ! -s "$SERVER_FILE" ]; then
  write_example
  echo "No server is set. Edit $SERVER_FILE and put a host:port on its own line."
  exit 1
fi

server=""
if ! server_line; then
  echo "No server is set. Edit $SERVER_FILE and put a host:port on its own line."
  exit 1
fi

case $server in
  *:*)
    ;;
  *)
    echo "Server line must look like host:port: $SERVER_FILE"
    exit 1
    ;;
esac

exec "$HERE/gtac-launch.sh" /iv /connect "$server"
