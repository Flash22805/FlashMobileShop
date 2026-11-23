#!/usr/bin/env python3
"""Bound a command, preserve combined output, and catch Godot's zero-exit errors."""
import argparse
from pathlib import Path
import re
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--log", type=Path, required=True)
    parser.add_argument("--timeout", type=int, required=True)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("a command is required")
    args.log.parent.mkdir(parents=True, exist_ok=True)
    with args.log.open("w", encoding="utf-8") as output:
        output.write(f"Command: {command!r}\n")
        output.flush()
        try:
            result = subprocess.run(command, stdout=output, stderr=subprocess.STDOUT,
                                    timeout=args.timeout, check=False)
            status = result.returncode
        except (subprocess.TimeoutExpired, OSError) as error:
            output.write(f"\nCI command failed: {error}\n")
            status = 1
    log = args.log.read_text(encoding="utf-8", errors="replace")
    print(log, end="")
    # Godot can exit 0 on script parse/load failures and runtime script errors.
    if re.search(r"(?m)^\s*(?:SCRIPT ERROR:|ERROR:|ERROR\s+\d+:)", log):
        status = status or 1
    return status


if __name__ == "__main__":
    sys.exit(main())
