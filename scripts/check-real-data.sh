#!/usr/bin/env bash
# Block real environment data from being committed (see CONTRIBUTING.md).
#
# 1. Generic (public): any IPv4 address outside the documentation/special ranges,
#    and any MAC address (use the XX:XX:XX:XX:XX:XX placeholder instead).
# 2. Private: extended regex patterns, one per line (# comments allowed), read from
#    $REAL_DATA_PATTERNS or .real-data-patterns (gitignored, never committed).
#    Put real hostnames, domains, usernames and subnets there.
#
# A line containing "real-data: allow" is skipped by the generic checks
# (e.g. a four-part version number that looks like an IPv4 address).
#
# Usage: check-real-data.sh FILE...   (pre-commit passes the staged files)
set -euo pipefail

status=0

ipv4_allowed='^(192\.0\.2\.|198\.51\.100\.|203\.0\.113\.|127\.|0\.0\.0\.0$|255\.255\.255\.)'
ipv4_re='(^|[^0-9.])([0-9]{1,3}(\.[0-9]{1,3}){3})($|[^0-9.])'
mac_re='([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}'

for file in "$@"; do
  [[ -f "$file" ]] || continue
  lineno=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    lineno=$((lineno + 1))
    [[ "$line" == *"real-data: allow"* ]] && continue
    rest="$line"
    while [[ "$rest" =~ $ipv4_re ]]; do
      ip="${BASH_REMATCH[2]}"
      if ! [[ "$ip" =~ $ipv4_allowed ]]; then
        echo "$file:$lineno: IPv4 address $ip is not a documentation address (use 192.0.2.0/24, 198.51.100.0/24 or 203.0.113.0/24)"
        status=1
      fi
      rest="${rest#*"$ip"}"
    done
    if [[ "$line" =~ $mac_re ]]; then
      echo "$file:$lineno: MAC address found (use XX:XX:XX:XX:XX:XX or omit it)"
      status=1
    fi
  done < "$file"
done

patterns_file="${REAL_DATA_PATTERNS:-.real-data-patterns}"
if [[ -f "$patterns_file" && $# -gt 0 ]]; then
  patterns=$(grep -Ev '^[[:space:]]*(#|$)' "$patterns_file" || true)
  if [[ -n "$patterns" ]]; then
    # Report only file:line, never the matched text, so real data stays out of logs.
    matches=$(grep -EinH -f <(printf '%s\n' "$patterns") -- "$@" 2>/dev/null | cut -d: -f1,2 || true)
    if [[ -n "$matches" ]]; then
      while IFS= read -r m; do
        echo "$m: matches a private real-data pattern"
      done <<< "$matches"
      status=1
    fi
  fi
fi

exit "$status"
