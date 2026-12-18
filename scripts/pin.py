"""Print one catalog source: every file under the given paths of a Hugging Face repo at a commit, with its sha256.

Usage: python3 -I scripts/pin.py <repo> <40-hex commit> [--folder <local folder>] <path>...
A path is a file or a folder in the repo. LFS files carry their sha256 in the tree listing;
plain git files are fetched at the commit and hashed here.
"""

import argparse
import hashlib
import json
import urllib.error
import urllib.request

HUB = "https://huggingface.co"


def get(url: str) -> bytes:
    with urllib.request.urlopen(url) as response:
        return response.read()


def listing(repo: str, revision: str, path: str) -> list[dict]:
    try:
        entries = json.loads(get(f"{HUB}/api/models/{repo}/tree/{revision}/{path}?recursive=true"))
        return [entry for entry in entries if entry["type"] == "file"]
    except urllib.error.HTTPError as error:
        if error.code != 404:
            raise
    parent = path.rpartition("/")[0]
    entries = json.loads(get(f"{HUB}/api/models/{repo}/tree/{revision}/{parent}"))
    return [entry for entry in entries if entry["type"] == "file" and entry["path"] == path]


def pin(repo: str, revision: str, entry: dict) -> dict:
    if "lfs" in entry:
        sha256 = entry["lfs"]["oid"]
    else:
        sha256 = hashlib.sha256(get(f"{HUB}/{repo}/resolve/{revision}/{entry['path']}")).hexdigest()
    return {"path": entry["path"], "size": entry["size"], "sha256": sha256}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("repo")
    parser.add_argument("revision")
    parser.add_argument("--folder")
    parser.add_argument("paths", nargs="+")
    args = parser.parse_args()
    if len(args.revision) != 40:
        parser.error("the revision must be a full commit hash")
    files = [pin(args.repo, args.revision, entry) for path in args.paths for entry in listing(args.repo, args.revision, path)]
    if not files:
        parser.error("no files matched")
    source = {"repo": args.repo, "revision": args.revision}
    if args.folder:
        source["folder"] = args.folder
    source["files"] = sorted(files, key=lambda file: file["path"])
    print(json.dumps(source, indent=2))


if __name__ == "__main__":
    main()
