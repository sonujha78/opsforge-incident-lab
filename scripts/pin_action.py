#!/usr/bin/env python3
"""Print 'owner/repo@<commit-sha> # <tag>' for the newest stable release at least 14 days old."""
import json
import re
import subprocess
import sys
import urllib.request
from datetime import datetime, timedelta, timezone

repo = sys.argv[1]
url = f"https://api.github.com/repos/{repo}/releases?per_page=50"
req = urllib.request.Request(
    url, headers={"Accept": "application/vnd.github+json", "User-Agent": "pin-action"}
)
releases = json.load(urllib.request.urlopen(req, timeout=20))

cutoff = datetime.now(timezone.utc) - timedelta(days=14)
candidates = []
for r in releases:
    m = re.fullmatch(r"v(\d+)\.(\d+)\.(\d+)", r["tag_name"])
    if not m or r["draft"] or r["prerelease"]:
        continue
    published = datetime.fromisoformat(r["published_at"].replace("Z", "+00:00"))
    if published <= cutoff:
        candidates.append((tuple(map(int, m.groups())), r["tag_name"]))

if not candidates:
    sys.exit(f"no suitable release found for {repo}")

tag = max(candidates)[1]
out = subprocess.run(
    ["git", "ls-remote", f"https://github.com/{repo}.git",
     f"refs/tags/{tag}", f"refs/tags/{tag}^{{}}"],
    capture_output=True, text=True, check=True,
).stdout
refs = {}
for line in out.splitlines():
    sha, ref = line.split("\t")
    refs[ref] = sha
sha = refs.get(f"refs/tags/{tag}^{{}}") or refs[f"refs/tags/{tag}"]
print(f"{repo}@{sha} # {tag}")
