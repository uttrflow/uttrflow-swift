#!/usr/bin/env python3
"""Fail when an http(s) link in README.md or CONTRIBUTING.md is dead (404, 410, no DNS).

Usage: link_audit.py [--self-test] [file ...]
Rate limits (429) and server errors (5xx) only warn, since they say nothing about the link.
"""
import re
import sys
import urllib.error
import urllib.request

FILES = ["README.md", "CONTRIBUTING.md"]
URL = re.compile(r"https?://[^\s)>\]\"'`]+")
DEAD = {404, 410}


def links(path):
    out = []
    with open(path, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            for m in URL.findall(line):
                out.append((n, m.rstrip(".,;:")))
    return out


def status(url):
    """Return an HTTP status, or 0 when the host does not resolve or refuses."""
    for method in ("HEAD", "GET"):
        req = urllib.request.Request(url, method=method, headers={"User-Agent": "link-audit"})
        for _ in range(2):
            try:
                with urllib.request.urlopen(req, timeout=10) as r:
                    return r.status
            except urllib.error.HTTPError as e:
                code = e.code
                break
            except (urllib.error.URLError, TimeoutError, OSError):
                code = 0
        if method == "HEAD" and code in DEAD | {0, 403, 405}:
            continue
        return code
    return code


def audit(paths):
    bad = 0
    for path in paths:
        for n, url in links(path):
            code = status(url)
            if code == 0 or code in DEAD:
                print(f"{path}:{n}: dead link {url} ({code or 'no response'})")
                bad += 1
            elif code == 429 or code >= 500:
                print(f"{path}:{n}: warning, {url} answered {code}")
    return bad


def self_test():
    import os
    import tempfile
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "x.md")
        with open(p, "w", encoding="utf-8") as f:
            f.write("[a](https://example.invalid/missing)\n")
        if audit([p]) != 1:
            print("self-test failed: a .invalid host passed")
            return 1
    print("link_audit self-test ok")
    return 0


if __name__ == "__main__":
    args = sys.argv[1:]
    if args == ["--self-test"]:
        sys.exit(self_test())
    sys.exit(1 if audit(args or FILES) else 0)
