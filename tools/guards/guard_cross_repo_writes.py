#!/usr/bin/env python3
"""
Guard: Cross-Repository Write Detection

Window 83 - Repo-local guard script
Ensures all modified/untracked files are within the specified repo root.
Prevents accidental commits that span multiple repositories.

Usage:
    python3 guard_cross_repo_writes.py --repo /path/to/repo

Exit codes:
    0 - All changes are within the repo root
    1 - Some changes are outside the repo root (lists bad paths)
"""
import argparse
import subprocess
import sys
from pathlib import Path


def get_changed_files(repo_path: Path) -> list[str]:
    """
    Run git status --porcelain and extract all modified/untracked file paths.
    Returns list of file paths relative to repo root.
    """
    try:
        result = subprocess.run(
            ["git", "status", "--porcelain"],
            cwd=repo_path,
            capture_output=True,
            text=True,
            check=True
        )

        files = []
        for line in result.stdout.strip().split("\n"):
            if not line:
                continue
            # Format: XY filename or XY "filename with spaces"
            # Skip the first 3 characters (status + space)
            file_part = line[3:].strip()

            # Handle renamed files (old -> new)
            if " -> " in file_part:
                _, new_file = file_part.split(" -> ", 1)
                file_part = new_file

            # Remove quotes if present
            if file_part.startswith('"') and file_part.endswith('"'):
                file_part = file_part[1:-1]

            files.append(file_part)

        return files
    except subprocess.CalledProcessError as e:
        print(f"[ERROR] git status failed: {e.stderr}", file=sys.stderr)
        sys.exit(1)
    except FileNotFoundError:
        print("[ERROR] git command not found", file=sys.stderr)
        sys.exit(1)


def check_files_in_repo(repo_path: Path, files: list[str]) -> tuple[list[str], list[str]]:
    """
    Check if all files are within the repo root.
    Returns (valid_files, bad_files)
    """
    repo_resolved = repo_path.resolve()
    valid_files = []
    bad_files = []

    for file_rel in files:
        file_abs = (repo_path / file_rel).resolve()

        # Check if the resolved path is within the repo root
        try:
            file_abs.relative_to(repo_resolved)
            valid_files.append(file_rel)
        except ValueError:
            # File is outside repo root
            bad_files.append(str(file_abs))

    return valid_files, bad_files


def main():
    parser = argparse.ArgumentParser(
        description="Guard against cross-repository writes"
    )
    parser.add_argument(
        "--repo",
        required=True,
        help="Path to the repository root"
    )
    parser.add_argument(
        "--verbose", "-v",
        action="store_true",
        help="Show all checked files"
    )
    args = parser.parse_args()

    repo_path = Path(args.repo).resolve()

    if not repo_path.exists():
        print(f"[ERROR] Repository path does not exist: {repo_path}", file=sys.stderr)
        sys.exit(1)

    if not (repo_path / ".git").exists():
        print(f"[ERROR] Not a git repository: {repo_path}", file=sys.stderr)
        sys.exit(1)

    print(f"[guard] Checking repo: {repo_path}")

    files = get_changed_files(repo_path)

    if not files:
        print("[guard] No modified or untracked files found")
        sys.exit(0)

    if args.verbose:
        print(f"[guard] Found {len(files)} changed files:")
        for f in files:
            print(f"  - {f}")

    valid_files, bad_files = check_files_in_repo(repo_path, files)

    if bad_files:
        print(f"\n[FAIL] {len(bad_files)} file(s) are outside the repository root:", file=sys.stderr)
        for bad in bad_files:
            print(f"  [BAD] {bad}", file=sys.stderr)
        print(f"\n[guard] Repository root: {repo_path}", file=sys.stderr)
        print("[guard] These files should not be modified when working in this repo.", file=sys.stderr)
        print("[guard] Use separate commits for each repository.", file=sys.stderr)
        sys.exit(1)
    else:
        print(f"[guard] All {len(valid_files)} changed files are within repo root")
        sys.exit(0)


if __name__ == "__main__":
    main()
