"""Uploads files to VirusTotal, waits for the scans and writes a Markdown table of the results, with report links.

  VIRUSTOTAL_API_KEY=... python3 tools/virustotal.py --markdown out.md FILE...

The VirusTotal workflow (.github/workflows/virustotal.yml) runs it on each release's downloads and the program inside
each, then adds the table to the release notes. A file VirusTotal already knows (same SHA-256) isn't uploaded again;
its last scan is reported. Calls are spaced 16 s apart to stay within the free API's 4 requests a minute, so eight files
take about 13 minutes. The key goes to curl on stdin, never on its command line.
"""
import argparse
import hashlib
import json
import os
import subprocess
import sys
import time

API = "https://www.virustotal.com/api/v3"
GAP = 16  # seconds between calls
WAIT = 30 * 60  # longest wait for one file's scan before reporting it as still running

_key = ""
_last_call = 0.0


def call(method: str, url: str, upload: str = "") -> tuple[int, dict]:
    global _last_call
    while True:
        time.sleep(max(0.0, GAP - (time.time() - _last_call)))
        _last_call = time.time()
        cmd = ["curl", "-sS", "-X", method, "-H", "@-", "-H", "accept: application/json", "-w", "\n%{http_code}",
               "--max-time", "900"]
        if upload:
            cmd += ["-F", f"file=@{upload}"]
        r = subprocess.run(cmd + [url], input=f"x-apikey: {_key}\n", capture_output=True, text=True)
        body, _, code = r.stdout.rpartition("\n")
        if not code.isdigit() or int(code) == 0:
            sys.exit(f"curl failed: {r.stderr.strip()}")
        if int(code) == 429:
            print("  over the request quota, waiting a minute", flush=True)
            time.sleep(60)
            continue
        try:
            return int(code), json.loads(body) if body else {}
        except json.JSONDecodeError:
            return int(code), {"error": body[:300]}


def sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def submit(path: str) -> dict:
    """Uploads one file (unless VirusTotal has it already) and returns {name, sha256, analysis}."""
    name = os.path.basename(path)
    digest = sha256(path)
    print(f"{name}  {digest}", flush=True)
    entry = {"name": name, "sha256": digest, "analysis": ""}
    code, data = call("GET", f"{API}/files/{digest}")
    if code == 401:
        sys.exit(f"VirusTotal refused the API key: {data.get('error')}")
    if code == 200 and data["data"]["attributes"].get("last_analysis_results"):
        print("  already on VirusTotal", flush=True)
        return entry
    # Files over 32 MB need an upload URL of their own; it takes any size up to 650 MB, so it's used for every file.
    code, data = call("GET", f"{API}/files/upload_url")
    if code != 200:
        sys.exit(f"no upload URL ({code}): {data}")
    print(f"  uploading {os.path.getsize(path) / 1e6:.0f} MB", flush=True)
    code, data = call("POST", data["data"], upload=path)
    if code != 200:
        sys.exit(f"upload of {name} failed ({code}): {data}")
    entry["analysis"] = data["data"]["id"]
    return entry


def result(entry: dict) -> dict:
    """Waits for the file's scan, then adds its counts and the engines that flagged it."""
    if entry["analysis"]:
        start = time.time()
        while time.time() - start < WAIT:
            code, data = call("GET", f"{API}/analyses/{entry['analysis']}")
            status = data.get("data", {}).get("attributes", {}).get("status")
            if status == "completed":
                break
            print(f"  {entry['name']}: {status}", flush=True)
            time.sleep(30)
    code, data = call("GET", f"{API}/files/{entry['sha256']}")
    attrs = data.get("data", {}).get("attributes", {})
    stats = attrs.get("last_analysis_stats", {})
    entry["flagged"] = stats.get("malicious", 0) + stats.get("suspicious", 0)
    entry["engines"] = entry["flagged"] + stats.get("undetected", 0) + stats.get("harmless", 0)
    entry["flagged_by"] = {engine: r.get("result") for engine, r in attrs.get("last_analysis_results", {}).items()
                           if r.get("category") in ("malicious", "suspicious")}
    entry["link"] = f"https://www.virustotal.com/gui/file/{entry['sha256']}"
    counts = f"{entry['flagged']} of {entry['engines']} engines" if entry["engines"] else "still scanning"
    print(f"{entry['name']}: flagged by {counts}  {entry['link']}", flush=True)
    for engine, verdict in entry["flagged_by"].items():
        print(f"    {engine}: {verdict}", flush=True)
    return entry


def markdown(entries: list[dict]) -> str:
    lines = ["## VirusTotal", "", "| File | Flagged by | Report |", "| --- | --- | --- |"]
    for e in entries:
        counts = f"{e['flagged']} of {e['engines']} engines" if e["engines"] else "still scanning"
        lines.append(f"| `{e['name']}` | {counts} | [{e['sha256'][:12]}…]({e['link']}) |")
    return "\n".join(lines) + "\n"


def main() -> None:
    global _key
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--markdown", help="write the results table here")
    parser.add_argument("--json", help="write the full results here")
    parser.add_argument("files", nargs="+")
    args = parser.parse_args()
    _key = os.environ.get("VIRUSTOTAL_API_KEY", "").strip()
    if not _key:
        sys.exit("Set VIRUSTOTAL_API_KEY")
    entries = [result(e) for e in [submit(f) for f in args.files]]
    if args.markdown:
        with open(args.markdown, "w") as f:
            f.write(markdown(entries))
    if args.json:
        with open(args.json, "w") as f:
            json.dump(entries, f, indent=2)


if __name__ == "__main__":
    main()
