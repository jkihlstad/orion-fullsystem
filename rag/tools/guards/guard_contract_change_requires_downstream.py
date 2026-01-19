#!/usr/bin/env python3
import subprocess, sys

WATCH = [
    "registry/registry.json",
    "src",
]
MARKER = "DOWNSTREAM_TOUCHED.txt"

def git(*args):
    return subprocess.check_output(["git", *args], text=True)

def staged_files():
    out = git("diff", "--cached", "--name-only")
    return [p for p in out.splitlines() if p.strip()]

def main():
    repo = subprocess.check_output(["git","rev-parse","--show-toplevel"], text=True).strip().split("/")[-1]
    if repo != "suite-contracts":
        sys.exit(0)

    files = staged_files()
    if not files:
        sys.exit(0)

    touched_contracts = any(any(f.startswith(w) for w in WATCH) for f in files)
    if not touched_contracts:
        sys.exit(0)

    if MARKER not in files:
        print("\n[guard] Contracts changed but DOWNSTREAM_TOUCHED.txt not staged.")
        print("Add suite-contracts/DOWNSTREAM_TOUCHED.txt listing impacted repos you updated (or will update).")
        print("Example:")
        print("  edge-gateway-worker\n  ios-finance\n  ios-dashboard\n")
        sys.exit(1)

    sys.exit(0)

if __name__ == "__main__":
    main()
