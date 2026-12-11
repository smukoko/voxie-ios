"""Print the UDID of the newest available iPhone simulator (prefers a plain 'iPhone NN' model)."""
import json
import re
import subprocess

data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
best = None
for runtime, devices in data["devices"].items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in devices:
        name = d["name"]
        if not name.startswith("iPhone"):
            continue
        plain = re.fullmatch(r"iPhone \d+", name) is not None
        key = (version, plain, name)
        if best is None or key > best[0]:
            best = (key, d["udid"])
if best is None:
    raise SystemExit("no iPhone simulator found")
print(best[1])
