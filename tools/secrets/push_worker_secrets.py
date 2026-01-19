#!/usr/bin/env python3
"""
Push Worker Secrets Script

Generates wrangler secret put commands to push secrets to Cloudflare Workers.
Reads from secrets.registry.yaml and outputs shell commands.

Usage:
    python push_worker_secrets.py                    # Print commands for all workers
    python push_worker_secrets.py edge-gateway       # Print commands for specific worker
    python push_worker_secrets.py --execute          # Execute commands (be careful!)
    python push_worker_secrets.py --env production   # Use production environment

The script outputs commands in the format:
    echo "SECRET_VALUE" | wrangler secret put SECRET_NAME --name worker-name
"""

import argparse
import os
import sys
import subprocess
from pathlib import Path

try:
    import yaml
except ImportError:
    print("Error: PyYAML is required. Install with: pip install pyyaml")
    sys.exit(1)


# ANSI colors
class Colors:
    GREEN = "\033[92m"
    RED = "\033[91m"
    YELLOW = "\033[93m"
    BLUE = "\033[94m"
    RESET = "\033[0m"
    BOLD = "\033[1m"


def log_info(msg: str) -> None:
    print(f"{Colors.BLUE}[INFO]{Colors.RESET} {msg}")


def log_success(msg: str) -> None:
    print(f"{Colors.GREEN}[OK]{Colors.RESET} {msg}")


def log_error(msg: str) -> None:
    print(f"{Colors.RED}[ERROR]{Colors.RESET} {msg}")


def log_warn(msg: str) -> None:
    print(f"{Colors.YELLOW}[WARN]{Colors.RESET} {msg}")


def load_registry(registry_path: Path) -> dict:
    """Load the secrets registry YAML file."""
    if not registry_path.exists():
        log_error(f"Registry file not found: {registry_path}")
        log_info("Copy secrets.registry.example.yaml to secrets.registry.yaml and fill in values.")
        sys.exit(1)

    with open(registry_path, "r") as f:
        return yaml.safe_load(f)


def generate_secret_command(
    worker_name: str,
    secret_name: str,
    secret_value: str,
    env: str | None = None
) -> str:
    """Generate a wrangler secret put command."""
    # Escape special characters in the value
    escaped_value = secret_value.replace("'", "'\"'\"'")

    env_flag = f" --env {env}" if env else ""

    # Use printf to handle special characters better
    return f"printf '%s' '{escaped_value}' | wrangler secret put {secret_name} --name {worker_name}{env_flag}"


def generate_commands_for_worker(
    worker_name: str,
    secrets: dict,
    env: str | None = None
) -> list[str]:
    """Generate all secret commands for a worker."""
    commands = []

    for secret_name, secret_value in secrets.items():
        if secret_value:  # Skip empty values
            cmd = generate_secret_command(worker_name, secret_name, str(secret_value), env)
            commands.append(cmd)

    return commands


def main():
    parser = argparse.ArgumentParser(
        description="Generate wrangler secret put commands from secrets registry"
    )
    parser.add_argument(
        "worker",
        nargs="?",
        help="Specific worker to generate commands for (default: all workers)"
    )
    parser.add_argument(
        "--registry",
        "-r",
        default="secrets.registry.yaml",
        help="Path to secrets registry YAML file"
    )
    parser.add_argument(
        "--env",
        "-e",
        help="Wrangler environment (e.g., production, staging)"
    )
    parser.add_argument(
        "--execute",
        "-x",
        action="store_true",
        help="Execute the commands instead of just printing them"
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Show what would be executed without running"
    )

    args = parser.parse_args()

    # Determine registry path
    script_dir = Path(__file__).parent
    registry_path = Path(args.registry)
    if not registry_path.is_absolute():
        registry_path = script_dir / registry_path

    log_info(f"Loading registry from: {registry_path}")
    registry = load_registry(registry_path)

    workers = registry.get("workers", {})
    if not workers:
        log_error("No workers found in registry")
        sys.exit(1)

    # Filter to specific worker if requested
    if args.worker:
        matching_workers = {
            name: secrets
            for name, secrets in workers.items()
            if args.worker.lower() in name.lower()
        }
        if not matching_workers:
            log_error(f"No workers matching '{args.worker}' found")
            log_info(f"Available workers: {', '.join(workers.keys())}")
            sys.exit(1)
        workers = matching_workers

    # Generate commands
    all_commands = []
    for worker_name, secrets in workers.items():
        log_info(f"Generating commands for: {worker_name}")
        commands = generate_commands_for_worker(worker_name, secrets, args.env)
        all_commands.extend(commands)
        print()
        print(f"# === {worker_name} ===")
        for cmd in commands:
            # Mask the actual value in output
            display_cmd = cmd
            for secret_value in secrets.values():
                if secret_value and len(str(secret_value)) > 4:
                    masked = str(secret_value)[:4] + "****"
                    display_cmd = display_cmd.replace(str(secret_value), masked)
            print(display_cmd)
        print()

    # Summary
    log_info(f"Generated {len(all_commands)} secret commands for {len(workers)} worker(s)")

    if args.execute and not args.dry_run:
        log_warn("Executing commands...")
        print()

        success_count = 0
        fail_count = 0

        for cmd in all_commands:
            try:
                result = subprocess.run(
                    cmd,
                    shell=True,
                    capture_output=True,
                    text=True,
                    timeout=30
                )
                if result.returncode == 0:
                    log_success(f"Secret pushed successfully")
                    success_count += 1
                else:
                    log_error(f"Failed: {result.stderr}")
                    fail_count += 1
            except subprocess.TimeoutExpired:
                log_error("Command timed out")
                fail_count += 1
            except Exception as e:
                log_error(f"Exception: {e}")
                fail_count += 1

        print()
        log_info(f"Results: {success_count} succeeded, {fail_count} failed")
    elif args.dry_run:
        log_info("Dry run - no commands executed")
    else:
        print()
        log_info("To execute these commands, run with --execute flag")
        log_info("Or copy and paste the commands above")


if __name__ == "__main__":
    main()
