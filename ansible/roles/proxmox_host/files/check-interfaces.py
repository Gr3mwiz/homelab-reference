#!/usr/bin/env python3
"""Check that a pending network configuration only adds the given bridges.

Usage: check-interfaces.py CURRENT PENDING BRIDGE...

Compares the settings in both files and ignores comments, blank lines and
indentation. Exits with 1 if anything else would change.
"""

import sys


def read_stanzas(path):
    """Return {stanza: [settings]}, e.g. {"iface vmbr0 inet static": [...]}."""
    stanzas = {}
    current = None
    with open(path, encoding="utf-8") as file:
        for raw in file:
            line = " ".join(raw.split())
            if not line or line.startswith("#"):
                continue
            if line.split()[0] in ("iface", "auto", "allow-hotplug", "source", "source-directory"):
                current = stanzas.setdefault(line, [])
            elif current is None:
                sys.exit(f"{path}: setting outside of an interface: {line}")
            else:
                current.append(line)
    return {name: sorted(settings) for name, settings in stanzas.items()}


current = read_stanzas(sys.argv[1])
pending = read_stanzas(sys.argv[2])
bridges = sys.argv[3:]
problems = []

for name, settings in current.items():
    if name not in pending:
        problems.append(f"removed: {name}")
    elif pending[name] != settings:
        problems.append(f"changed: {name}: {settings} -> {pending[name]}")

for name, settings in pending.items():
    if name in current or name.split()[1] in bridges:
        continue
    # Proxmox VE lists every network card it finds. Without "auto" and without
    # settings, such an entry has no effect.
    if name.startswith("iface ") and name.endswith(" inet manual") and not settings:
        continue
    problems.append(f"added: {name}: {settings}")

if problems:
    sys.exit("\n".join(problems))
