#!/usr/bin/env python3
"""Refresh the configured dynv6 zones from the deployment host."""

import ipaddress
import json
import os
from pathlib import Path
import subprocess
import sys
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import urlopen


def main():
    if len(sys.argv) < 3:
        sys.exit("Usage: update-dynv6.py INTERFACE ZONE [ZONE ...]")
    interface = sys.argv[1]
    addresses = json.loads(subprocess.check_output(
        ["ip", "-j", "-6", "address", "show", "dev", interface, "scope", "global"]
    ))
    candidates = [
        ipaddress.IPv6Address(info["local"])
        for link in addresses
        for info in link["addr_info"]
        if "local" in info and ipaddress.IPv6Address(info["local"]).is_global
        and not any(info.get(flag) for flag in ("temporary", "deprecated", "tentative", "dadfailed"))
        and info.get("preferred_life_time", 1) != 0
    ]
    token = (Path(os.environ["CREDENTIALS_DIRECTORY"]) / "dynv6-token").read_text().strip()
    if not token:
        sys.exit("The dynv6 credential is empty")
    success = True
    for zone in sys.argv[2:]:
        params = {"zone": zone, "token": token, "ipv4": "auto"}
        if len(candidates) == 1:
            params["ipv6"] = str(candidates[0])
        try:
            with urlopen("https://ipv4.dynv6.com/api/update?" + urlencode(params), timeout=15):
                print(f"dynv6 accepted the update for {zone}")
        except HTTPError as error:
            print(f"{zone}: dynv6 rejected the update (HTTP {error.code})", file=sys.stderr)
            success = False
        except (OSError, ValueError):
            print(f"{zone}: could not reach the dynv6 update endpoint", file=sys.stderr)
            success = False
    if len(candidates) != 1:
        sys.exit("IPv6 needs exactly one preferred public address")
    if not success:
        sys.exit(1)


if __name__ == "__main__":
    main()
