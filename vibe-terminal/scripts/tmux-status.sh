#!/bin/bash

# tmux-status.sh — status bar data for Vibe Terminal. Must be fast (<1s).

auth_status() {
    local env_file="${VIBE_HOME:-$HOME/.vibe}/.env"
    if [ -n "${MISTRAL_API_KEY:-}" ] \
        || { [ -f "$env_file" ] && grep -q '^MISTRAL_API_KEY=.' "$env_file" 2>/dev/null; }; then
        echo "#[fg=colour114]Mistral"
    else
        echo "#[fg=colour203]Mistral"
    fi
}

ha_status() {
    if [ -z "${SUPERVISOR_TOKEN:-}" ]; then
        echo "#[fg=colour245]HA"
        return
    fi
    local http_code
    http_code=$(curl -s -o /dev/null -w "%{http_code}" -m 2 \
        -H "Authorization: Bearer $SUPERVISOR_TOKEN" \
        "http://supervisor/core/api/" 2>/dev/null)
    if [ "$http_code" = "200" ] || [ "$http_code" = "201" ]; then
        echo "#[fg=colour114]HA"
    else
        echo "#[fg=colour208]HA"
    fi
}

vibe_tokens() {
    local store="${VIBE_HOME:-$HOME/.vibe}/logs/session/unified"
    [ -d "$store" ] || return 0
    python3 - "$store" <<'PY' 2>/dev/null || true
import json
import os
import sys

store = sys.argv[1]
sessions = []
for name in os.listdir(store):
    meta = os.path.join(store, name, "meta.json")
    if os.path.isfile(meta):
        try:
            sessions.append((os.path.getmtime(meta), os.path.join(store, name)))
        except OSError:
            pass
if not sessions:
    sys.exit(0)
session = max(sessions)[1]

total = 0
seen = set()
jdir = os.path.join(session, "journal")
if os.path.isdir(jdir):
    for fn in os.listdir(jdir):
        if not fn.endswith(".jsonl"):
            continue
        try:
            with open(os.path.join(jdir, fn), "rb") as f:
                for line in f:
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        rec = json.loads(line)
                    except ValueError:
                        continue
                    if rec.get("type") != "action_result":
                        continue
                    sha = rec.get("record_sha256")
                    if sha is not None:
                        if sha in seen:
                            continue
                        seen.add(sha)
                    usage = (((rec.get("payload") or {}).get("result") or {}).get("result") or {}).get("usage") or {}
                    total += int(usage.get("total_tokens") or 0)
        except OSError:
            continue
if total <= 0:
    sys.exit(0)
if total >= 1_000_000:
    print(f"{total / 1_000_000:.1f}M")
elif total >= 1_000:
    print(f"{total / 1_000:.1f}k")
else:
    print(total)
PY
}

tokens_part=""
tokens="$(vibe_tokens)"
if [ -n "$tokens" ]; then
    tokens_part="#[fg=colour245]| #[fg=colour117]tok $tokens "
fi

echo "$(auth_status) #[fg=colour245]| $(ha_status) ${tokens_part}#[fg=colour252]$(date '+%a %d/%m %H:%M')"
