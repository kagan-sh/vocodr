#!/bin/sh
# Validate release versions against git v* tags and stamp Resources/Info.plist.
#   scripts/release-version.sh check <version>
#   scripts/release-version.sh stamp <version> [build-number]
#   scripts/release-version.sh sparkle-key [Info.plist]   (reads SPARKLE_PRIVATE_KEY on stdin)
#   scripts/release-version.sh --test
set -eu

check_version() {
  python3 -I - "$@" <<'PY'
import re
import subprocess
import sys

pattern = re.compile(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?\Z")


def parse(value):
    match = pattern.fullmatch(value)
    if not match:
        return None
    pre = match.group(4)
    parts = pre.split(".") if pre else []
    if any(part.isdigit() and len(part) > 1 and part[0] == "0" for part in parts):
        return None
    return (
        int(match.group(1)),
        int(match.group(2)),
        int(match.group(3)),
        (0, tuple((0, int(part)) if part.isdigit() else (1, part) for part in parts)) if pre else (1, ()),
    )


version = (sys.argv[1] if len(sys.argv) > 1 else "").removeprefix("v")
parsed = parse(version)
if parsed is None:
    sys.exit("Enter a valid semantic version, such as 0.1.0 or 0.1.0-rc.1.")
tags = subprocess.check_output(["git", "tag", "--list", "v*"], text=True).splitlines()
tag = "v" + version
if tag in tags:
    sys.exit(f"Tag {tag} already exists.")
previous = [(parsed_tag, name) for name in tags if (parsed_tag := parse(name[1:])) is not None]
last = max(previous, default=None)
if last and parsed <= last[0]:
    sys.exit(f"Version {version} must be higher than {last[1]}.")
print(f"tag={tag}")
print(f"version={version}")
print(f"previous={last[1] if last else ''}")
print(f"prerelease={str('-' in version).lower()}")
PY
}

stamp_version() {
  version=$1
  build=${2:-}
  plist=${3:-Resources/Info.plist}
  python3 -I - "$plist" "$version" "$build" <<'PY'
import re
import sys

path, version, build = sys.argv[1], sys.argv[2], sys.argv[3]
text = open(path, encoding="utf-8").read()
text, n = re.subn(
    r"(<key>CFBundleShortVersionString</key><string>)[^<]*(</string>)",
    lambda m: m.group(1) + version + m.group(2),
    text,
    count=1,
)
if n != 1:
    sys.exit(f"CFBundleShortVersionString not found in {path}")
if build:
    text, n = re.subn(
        r"(<key>CFBundleVersion</key><string>)[^<]*(</string>)",
        lambda m: m.group(1) + build + m.group(2),
        text,
        count=1,
    )
    if n != 1:
        sys.exit(f"CFBundleVersion not found in {path}")
with open(path, "w", encoding="utf-8") as f:
    f.write(text)
PY
}

stamp_sparkle_key() {
  plist=${1:-Resources/Info.plist}
  key=$(cat)
  pub=$(SPARKLE_KEY="$key" swift - <<'SWIFT'
import CryptoKit
import Foundation

let text = (ProcessInfo.processInfo.environment["SPARKLE_KEY"] ?? "")
    .trimmingCharacters(in: .whitespacesAndNewlines)
guard let secret = Data(base64Encoded: text) else {
    fputs("sparkle-key: input is not valid base64\n", stderr)
    exit(1)
}
let publicBytes: Data
if secret.count == 32 {
    guard let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: secret) else {
        fputs("sparkle-key: invalid 32-byte Ed25519 seed\n", stderr)
        exit(1)
    }
    publicBytes = key.publicKey.rawRepresentation
} else if secret.count == 96 {
    publicBytes = Data(secret[64..<96])
} else {
    fputs("sparkle-key: expected 32-byte or 96-byte Sparkle EdDSA key, got \(secret.count) bytes\n", stderr)
    exit(1)
}
print(publicBytes.base64EncodedString())
SWIFT
  )
  [ -n "$pub" ] || { echo "sparkle-key: empty public key" >&2; exit 1; }
  plutil -replace SUPublicEDKey -string "$pub" "$plist"
}

case "${1:-}" in
  --test)
    dir=$(mktemp -d)
    trap 'rm -rf -- "${dir:?}"' EXIT
    (
      unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
      git -C "$dir" init -q
      git -C "$dir" -c user.name=test -c user.email=test commit -q --allow-empty -m test
      cd "$dir"
      git tag v1.2.3
      git tag v1.1.0
      for version in 1.2.2 1.2.3 1.1.0 01.3.0 1.3.0-01 1.3; do
        if check_version "$version" >/dev/null 2>&1; then
          echo "Expected $version to fail." >&2
          exit 1
        fi
      done
      check_version v1.3.0-rc.1 | grep -qx 'prerelease=true'
      git tag v1.3.0-rc.2
      if check_version 1.3.0-rc.1 >/dev/null 2>&1; then
        echo "Expected an older prerelease to fail." >&2
        exit 1
      fi
      check_version 1.3.0 | grep -qx 'previous=v1.3.0-rc.2'
    )
    cp Resources/Info.plist "$dir/Info.plist"
    stamp_version "0.2.0" "42" "$dir/Info.plist"
    grep -q '<key>CFBundleShortVersionString</key><string>0.2.0</string>' "$dir/Info.plist"
    grep -q '<key>CFBundleVersion</key><string>42</string>' "$dir/Info.plist"
    printf '%s' "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" | stamp_sparkle_key "$dir/Info.plist"
    plutil -extract SUPublicEDKey raw "$dir/Info.plist" | grep -qx 'O2onvM62pC1io6jQKm8Nc2UyFXcd4kOmOsBIoYtZ2ik='
    echo "release-version: all checks passed"
    ;;
  check)
    check_version "${2:-}"
    ;;
  stamp)
    [ $# -ge 2 ] || { echo "usage: release-version.sh stamp <version> [build-number]" >&2; exit 2; }
    stamp_version "$2" "${3:-}"
    ;;
  sparkle-key)
    stamp_sparkle_key "${2:-Resources/Info.plist}"
    ;;
  *)
    echo "usage: release-version.sh check <version> | stamp <version> [build-number] | sparkle-key [Info.plist] | --test" >&2
    exit 2
    ;;
esac
