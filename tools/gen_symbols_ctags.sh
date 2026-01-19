#!/usr/bin/env bash
set -euo pipefail

# Generate symbols.json from ctags output
# Usage: ./gen_symbols_ctags.sh <repo_path>

if [[ $# -lt 1 ]]; then
    echo "Usage: $0 <repo_path>"
    exit 1
fi

REPO="$1"
REPO_NAME="$(basename "$REPO")"
OUTDIR="${REPO}/.rag"
mkdir -p "$OUTDIR"

echo "Generating symbols for: $REPO_NAME"

# Check for ctags
if ! command -v ctags &> /dev/null; then
    echo "  WARN: ctags not found, skipping symbol generation"
    echo '{"ok":false,"error":"ctags not installed","symbols":[]}' > "${OUTDIR}/symbols.json"
    exit 0
fi

# Generate tags file
ctags -R \
    --fields=+n \
    --extras=+q \
    --exclude=.git \
    --exclude=node_modules \
    --exclude=DerivedData \
    --exclude=.build \
    --exclude=dist \
    --exclude=build \
    --exclude=.rag \
    -f "${OUTDIR}/tags" "$REPO" 2>/dev/null || true

# Convert tags to symbols.json
python3 - "$REPO" <<'PYTHON'
import json
import sys
from pathlib import Path

repo = Path(sys.argv[1])
tags_file = repo / ".rag" / "tags"
out_file = repo / ".rag" / "symbols.json"

symbols = []

if tags_file.exists():
    for line in tags_file.read_text(errors="ignore").splitlines():
        if line.startswith("!_TAG_"):
            continue
        parts = line.split("\t")
        if len(parts) < 3:
            continue

        name = parts[0]
        path = parts[1]

        # Parse fields for line number and kind
        line_no = None
        kind = None

        for field in parts[3:] if len(parts) > 3 else []:
            if field.startswith("line:"):
                try:
                    line_no = int(field.split(":")[1])
                except ValueError:
                    pass
            elif len(field) == 1:
                kind = field

        # Make path relative if possible
        try:
            rel_path = str(Path(path).relative_to(repo))
        except ValueError:
            rel_path = path

        symbols.append({
            "symbol": name,
            "kind": kind,
            "path": rel_path,
            "line": line_no
        })

# Sort by path then symbol
symbols.sort(key=lambda x: (x["path"], x["symbol"]))

output = {
    "ok": True,
    "repo": repo.name,
    "count": len(symbols),
    "symbols": symbols
}

out_file.write_text(json.dumps(output, indent=2))
print(f"  Wrote {len(symbols)} symbols to {out_file}")
PYTHON

# Clean up tags file (optional, keep for debugging)
# rm -f "${OUTDIR}/tags"
