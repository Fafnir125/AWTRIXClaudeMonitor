#!/bin/bash
# Gives the monitor its own long-lived Claude token (from `claude setup-token`), kept in
# the keychain apart from the Claude Code login. The Claude desktop app can invalidate
# that login, so with this token the monitor no longer depends on it.
#   ./setup_token.sh          runs `claude setup-token` and takes the token from it
#   ./setup_token.sh --paste  asks you to paste a token instead
SERVICE="AWTRIXClaudeMonitor-token"
CLI=$(command -v claude || echo "$HOME/.local/bin/claude")

if [ "$1" = "--paste" ]; then
  read -r -s -p "Paste the token here (it stays hidden) and press Return: " TOKEN
  # `claude setup-token` wraps the token over two lines; pick up the rest of the paste.
  while read -r -s -t 1 MORE; do TOKEN="$TOKEN$MORE"; done
  echo
else
  echo "Starting claude setup-token - confirm in the browser, then come back here."
  echo
  OUT=$(mktemp)
  chmod 600 "$OUT"
  trap 'rm -f "$OUT"' EXIT
  # `script` gives the CLI a real terminal and keeps a copy of what it prints.
  script -q "$OUT" "$CLI" setup-token
  # Drop colour codes and line breaks, then pick the token out of the output.
  TOKEN=$(sed -E $'s/\x1b\\[[0-9;?]*[A-Za-z]//g' "$OUT" | tr -d '[:space:]' |
    grep -oE 'sk-ant-oat[0-9]+-[A-Za-z0-9_-]+' | head -1)
  # The output continues with "Store this token…" right after the token.
  TOKEN=${TOKEN%Store*}
  echo
fi

TOKEN=$(printf '%s' "$TOKEN" | tr -d '[:space:]')
[ -n "$TOKEN" ] || { echo "No token found - nothing changed."; exit 1; }
echo "Read a token of ${#TOKEN} characters. Testing it with one tiny request…"

# The same minimal request the monitor makes: no tools, hooks, MCP servers or history.
REPORT=$(cd /tmp && env -i HOME="$HOME" USER="$USER" PATH="$PATH" AWTRIX_CLAUDE_MONITOR=1 \
  CLAUDE_CODE_OAUTH_TOKEN="$TOKEN" "$CLI" -p "Reply with OK" --model haiku \
  --output-format stream-json --verbose --system-prompt "Reply with OK." --tools "" \
  --strict-mcp-config --disable-slash-commands --no-session-persistence \
  --settings '{"disableAllHooks": true}' 2>&1 | python3 -c '
import json, sys
found = False
for line in sys.stdin:
    try:
        msg = json.loads(line)
    except ValueError:
        continue
    if msg.get("type") == "rate_limit_event":
        found = True
        print("  limit info:", json.dumps(msg.get("rate_limit_info")))
    elif msg.get("type") == "result":
        u = msg.get("usage") or {}
        print("  result:", msg.get("subtype"), "| error:", msg.get("is_error"),
              "| tokens in/out/cache:", u.get("input_tokens"), u.get("output_tokens"),
              (u.get("cache_read_input_tokens") or 0) + (u.get("cache_creation_input_tokens") or 0))
print("FOUND" if found else "NONE")
')
echo "$REPORT" | grep -vE '^(FOUND|NONE)$'

if [ "$(echo "$REPORT" | tail -1)" != "FOUND" ]; then
  echo "Test failed: the request carried no limit information. Nothing was stored."
  exit 1
fi
security add-generic-password -U -s "$SERVICE" -a "$USER" -w "$TOKEN" &&
  echo "Test passed and the token is stored."
