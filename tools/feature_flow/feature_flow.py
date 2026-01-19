#!/usr/bin/env python3
"""
Feature Flow Test Runner for Orion Suite

CLI-driven feature testing for all iOS apps.
Uses deep links + backend verification via simctl and /v1/ops/* endpoints.

Usage:
    ./feature_flow.py --app dashboard --env dev
    ./feature_flow.py --all --env staging
    ./feature_flow.py --app calendar --env prod --device "iPhone 15 Pro"
"""

import argparse
import json
import os
import subprocess
import sys
import time
import uuid
from dataclasses import dataclass
from enum import Enum
from pathlib import Path
from typing import Optional
from urllib.parse import quote, urlencode

try:
    import yaml
except ImportError:
    print("Error: PyYAML is required. Install with: pip3 install pyyaml")
    print("  or: pip install pyyaml")
    sys.exit(1)

# ============================================================================
# Configuration
# ============================================================================

SCRIPT_DIR = Path(__file__).parent.resolve()
FEATURES_FILE = SCRIPT_DIR / "features.yaml"

ENV_CONFIG = {
    "dev": {
        "gateway_url": os.environ.get("DEV_GATEWAY_URL", "http://localhost:8787"),
        "admin_key": os.environ.get("DEV_ADMIN_KEY", ""),
    },
    "staging": {
        "gateway_url": os.environ.get("STAGING_GATEWAY_URL", "https://staging-gateway.orion.dev"),
        "admin_key": os.environ.get("STAGING_ADMIN_KEY", ""),
    },
    "prod": {
        "gateway_url": os.environ.get("PROD_GATEWAY_URL", "https://gateway.orion.dev"),
        "admin_key": os.environ.get("PROD_ADMIN_KEY", ""),
    },
}

DEFAULT_DEVICE = "iPhone 15"
EVENT_POLL_TIMEOUT = 30  # seconds
EVENT_POLL_INTERVAL = 2  # seconds


# ============================================================================
# Data Classes
# ============================================================================

class TestStatus(Enum):
    PASSED = "PASSED"
    FAILED = "FAILED"
    SKIPPED = "SKIPPED"
    ERROR = "ERROR"


@dataclass
class TestResult:
    app: str
    feature: str
    status: TestStatus
    test_run_id: str
    events_found: list
    proofs_passed: list
    proofs_failed: list
    duration_ms: int
    error: Optional[str] = None


@dataclass
class FeatureConfig:
    name: str
    type: str  # "launch" or "deeplink"
    url: Optional[str]
    params: dict
    events: list


@dataclass
class AppConfig:
    name: str
    bundle_id: str
    permissions: list
    features: dict


# ============================================================================
# Utilities
# ============================================================================

def log(msg: str, level: str = "INFO"):
    """Log a message with timestamp and level."""
    timestamp = time.strftime("%H:%M:%S")
    colors = {
        "INFO": "\033[0m",
        "SUCCESS": "\033[92m",
        "WARNING": "\033[93m",
        "ERROR": "\033[91m",
        "DEBUG": "\033[94m",
    }
    color = colors.get(level, "\033[0m")
    reset = "\033[0m"
    print(f"[{timestamp}] {color}[{level}]{reset} {msg}")


def run_cmd(cmd: list, capture: bool = True, timeout: int = 30) -> tuple:
    """Run a shell command and return (success, output)."""
    try:
        result = subprocess.run(
            cmd,
            capture_output=capture,
            text=True,
            timeout=timeout,
        )
        return result.returncode == 0, result.stdout + result.stderr
    except subprocess.TimeoutExpired:
        return False, "Command timed out"
    except Exception as e:
        return False, str(e)


def generate_test_run_id() -> str:
    """Generate a unique test run ID."""
    return f"CLI-{uuid.uuid4().hex[:12].upper()}"


# ============================================================================
# Feature Loading
# ============================================================================

def load_features() -> dict:
    """Load feature definitions from YAML file."""
    if not FEATURES_FILE.exists():
        log(f"Features file not found: {FEATURES_FILE}", "ERROR")
        sys.exit(1)

    with open(FEATURES_FILE, "r") as f:
        data = yaml.safe_load(f)

    apps = {}
    for app_name, app_data in data.get("apps", {}).items():
        features = {}
        for feat_name, feat_data in app_data.get("features", {}).items():
            features[feat_name] = FeatureConfig(
                name=feat_name,
                type=feat_data.get("type", "deeplink"),
                url=feat_data.get("url"),
                params=feat_data.get("params", {}),
                events=feat_data.get("events", []),
            )

        apps[app_name] = AppConfig(
            name=app_name,
            bundle_id=app_data.get("bundle_id", f"com.orion.{app_name}"),
            permissions=app_data.get("permissions", []),
            features=features,
        )

    return apps


# ============================================================================
# Simulator Operations
# ============================================================================

def check_simulator_booted(device: str) -> bool:
    """Check if the specified simulator is booted."""
    success, output = run_cmd(["xcrun", "simctl", "list", "devices", "booted"])
    if not success:
        return False
    return device in output


def boot_simulator(device: str) -> bool:
    """Boot the specified simulator."""
    log(f"Booting simulator: {device}", "INFO")
    success, output = run_cmd(["xcrun", "simctl", "boot", device], timeout=60)
    if not success and "current state: Booted" not in output:
        log(f"Failed to boot simulator: {output}", "ERROR")
        return False
    return True


def grant_permissions(device: str, app: AppConfig) -> bool:
    """Grant required permissions for an app."""
    for perm in app.permissions:
        perm_type = perm.get("type")
        action = perm.get("action", "grant")

        log(f"Granting {perm_type} permission to {app.bundle_id}", "DEBUG")
        success, output = run_cmd([
            "xcrun", "simctl", "privacy", device,
            action, perm_type, app.bundle_id
        ])
        if not success:
            log(f"Failed to grant {perm_type} permission: {output}", "WARNING")

    return True


def launch_app(device: str, bundle_id: str) -> bool:
    """Launch an app on the simulator."""
    success, output = run_cmd([
        "xcrun", "simctl", "launch", device, bundle_id
    ])
    if not success:
        log(f"Failed to launch app: {output}", "ERROR")
    return success


def open_deeplink(device: str, url: str) -> bool:
    """Open a deep link on the simulator."""
    success, output = run_cmd([
        "xcrun", "simctl", "openurl", device, url
    ])
    if not success:
        log(f"Failed to open deeplink: {output}", "ERROR")
    return success


# ============================================================================
# Backend Verification
# ============================================================================

def fetch_events(env_config: dict, test_run_id: str, limit: int = 50) -> list:
    """Fetch events from the gateway matching the test run ID."""
    gateway_url = env_config["gateway_url"]
    admin_key = env_config["admin_key"]

    url = f"{gateway_url}/v1/events/list?limit={limit}"

    try:
        import urllib.request

        req = urllib.request.Request(url)
        req.add_header("X-Admin-Key", admin_key)

        with urllib.request.urlopen(req, timeout=10) as resp:
            data = json.loads(resp.read().decode())

        # Filter events by testRunId
        events = [
            e for e in data.get("items", [])
            if e.get("testRunId") == test_run_id
        ]
        return events

    except Exception as e:
        log(f"Failed to fetch events: {e}", "ERROR")
        return []


def check_convex_proof(env_config: dict, event_id: str) -> bool:
    """Verify event exists in Convex."""
    gateway_url = env_config["gateway_url"]
    admin_key = env_config["admin_key"]
    url = f"{gateway_url}/v1/ops/convex/hasEvent?eventId={event_id}"

    try:
        import urllib.request

        req = urllib.request.Request(url)
        req.add_header("X-Admin-Key", admin_key)

        with urllib.request.urlopen(req, timeout=10) as resp:
            data = json.loads(resp.read().decode())
            return data.get("exists", False)
    except Exception:
        return False


def check_brain_proof(env_config: dict, event_id: str) -> bool:
    """Verify event was processed by Brain."""
    gateway_url = env_config["gateway_url"]
    admin_key = env_config["admin_key"]
    url = f"{gateway_url}/v1/ops/brain/status?eventId={event_id}"

    try:
        import urllib.request

        req = urllib.request.Request(url)
        req.add_header("X-Admin-Key", admin_key)

        with urllib.request.urlopen(req, timeout=10) as resp:
            data = json.loads(resp.read().decode())
            return data.get("processed", False)
    except Exception:
        return False


def check_neo4j_proof(env_config: dict, event_id: str) -> bool:
    """Verify event node exists in Neo4j."""
    gateway_url = env_config["gateway_url"]
    admin_key = env_config["admin_key"]
    url = f"{gateway_url}/v1/ops/neo4j/hasNode?eventId={event_id}"

    try:
        import urllib.request

        req = urllib.request.Request(url)
        req.add_header("X-Admin-Key", admin_key)

        with urllib.request.urlopen(req, timeout=10) as resp:
            data = json.loads(resp.read().decode())
            return data.get("exists", False)
    except Exception:
        return False


def run_proof_checks(env_config: dict, event_id: str) -> tuple:
    """Run all proof checks and return (passed, failed) lists."""
    proofs = [
        ("Convex", check_convex_proof),
        ("Brain", check_brain_proof),
        ("Neo4j", check_neo4j_proof),
    ]

    passed = []
    failed = []

    for name, check_fn in proofs:
        if check_fn(env_config, event_id):
            passed.append(name)
        else:
            failed.append(name)

    return passed, failed


# ============================================================================
# Test Execution
# ============================================================================

def run_feature_test(
    device: str,
    app: AppConfig,
    feature: FeatureConfig,
    env_config: dict,
) -> TestResult:
    """Run a single feature test and return the result."""
    test_run_id = generate_test_run_id()
    start_time = time.time()

    log(f"Testing {app.name}.{feature.name} [testRunId={test_run_id}]", "INFO")

    # Execute the feature action
    if feature.type == "launch":
        success = launch_app(device, app.bundle_id)
    else:
        # Build deep link URL with params
        params = dict(feature.params)
        params["testRunId"] = test_run_id
        query_string = urlencode(params, quote_via=quote)
        url = f"{feature.url}?{query_string}"
        success = open_deeplink(device, url)

    if not success:
        return TestResult(
            app=app.name,
            feature=feature.name,
            status=TestStatus.ERROR,
            test_run_id=test_run_id,
            events_found=[],
            proofs_passed=[],
            proofs_failed=[],
            duration_ms=int((time.time() - start_time) * 1000),
            error="Failed to trigger feature",
        )

    # Wait for events to appear
    log(f"Waiting for events (timeout={EVENT_POLL_TIMEOUT}s)...", "DEBUG")
    events_found = []
    poll_start = time.time()

    while time.time() - poll_start < EVENT_POLL_TIMEOUT:
        events = fetch_events(env_config, test_run_id)
        if events:
            events_found = [e.get("eventType") for e in events]
            break
        time.sleep(EVENT_POLL_INTERVAL)

    # Check if expected events were found
    expected_events = set(feature.events)
    found_events = set(events_found)

    if not expected_events.issubset(found_events):
        missing = expected_events - found_events
        return TestResult(
            app=app.name,
            feature=feature.name,
            status=TestStatus.FAILED,
            test_run_id=test_run_id,
            events_found=events_found,
            proofs_passed=[],
            proofs_failed=[],
            duration_ms=int((time.time() - start_time) * 1000),
            error=f"Missing events: {missing}",
        )

    # Run proof checks for each event
    all_proofs_passed = []
    all_proofs_failed = []

    for event in fetch_events(env_config, test_run_id):
        event_id = event.get("id")
        if event_id:
            passed, failed = run_proof_checks(env_config, event_id)
            all_proofs_passed.extend(passed)
            all_proofs_failed.extend(failed)

    # Determine final status
    status = TestStatus.PASSED if not all_proofs_failed else TestStatus.FAILED

    return TestResult(
        app=app.name,
        feature=feature.name,
        status=status,
        test_run_id=test_run_id,
        events_found=events_found,
        proofs_passed=list(set(all_proofs_passed)),
        proofs_failed=list(set(all_proofs_failed)),
        duration_ms=int((time.time() - start_time) * 1000),
    )


def run_app_tests(
    device: str,
    app: AppConfig,
    env_config: dict,
) -> list:
    """Run all feature tests for an app."""
    log(f"\n{'='*60}", "INFO")
    log(f"Testing App: {app.name} ({app.bundle_id})", "INFO")
    log(f"{'='*60}", "INFO")

    # Grant permissions first
    grant_permissions(device, app)

    results = []
    for feature_name, feature in app.features.items():
        result = run_feature_test(device, app, feature, env_config)
        results.append(result)

        # Log result
        if result.status == TestStatus.PASSED:
            log(f"  {feature_name}: PASSED ({result.duration_ms}ms)", "SUCCESS")
        elif result.status == TestStatus.FAILED:
            log(f"  {feature_name}: FAILED - {result.error}", "ERROR")
        else:
            log(f"  {feature_name}: {result.status.value} - {result.error}", "WARNING")

        # Small delay between features
        time.sleep(1)

    return results


# ============================================================================
# Summary Output
# ============================================================================

def print_summary(results: list):
    """Print a summary of all test results."""
    total = len(results)
    passed = sum(1 for r in results if r.status == TestStatus.PASSED)
    failed = sum(1 for r in results if r.status == TestStatus.FAILED)
    errors = sum(1 for r in results if r.status == TestStatus.ERROR)
    skipped = sum(1 for r in results if r.status == TestStatus.SKIPPED)

    print("\n" + "=" * 60)
    print("TEST SUMMARY")
    print("=" * 60)
    print(f"Total:   {total}")
    print(f"\033[92mPassed:  {passed}\033[0m")
    print(f"\033[91mFailed:  {failed}\033[0m")
    print(f"\033[93mErrors:  {errors}\033[0m")
    print(f"Skipped: {skipped}")
    print("=" * 60)

    if failed > 0 or errors > 0:
        print("\nFailed/Error Tests:")
        for r in results:
            if r.status in (TestStatus.FAILED, TestStatus.ERROR):
                print(f"  - {r.app}.{r.feature}: {r.error}")

    return passed == total


def export_results_json(results: list, output_path: Path):
    """Export results to a JSON file."""
    data = {
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "results": [
            {
                "app": r.app,
                "feature": r.feature,
                "status": r.status.value,
                "testRunId": r.test_run_id,
                "eventsFound": r.events_found,
                "proofsPassed": r.proofs_passed,
                "proofsFailed": r.proofs_failed,
                "durationMs": r.duration_ms,
                "error": r.error,
            }
            for r in results
        ],
    }

    with open(output_path, "w") as f:
        json.dump(data, f, indent=2)

    log(f"Results exported to: {output_path}", "INFO")


# ============================================================================
# Main Entry Point
# ============================================================================

def main():
    parser = argparse.ArgumentParser(
        description="Feature Flow Test Runner for Orion Suite",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  %(prog)s --app dashboard --env dev
  %(prog)s --all --env staging
  %(prog)s --app calendar --env prod --device "iPhone 15 Pro"
  %(prog)s --all --env dev --output results.json
        """,
    )

    parser.add_argument(
        "--app",
        choices=["dashboard", "calendar", "tasks", "email", "finance", "browser"],
        help="Test a specific app",
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="Test all apps",
    )
    parser.add_argument(
        "--env",
        choices=["dev", "staging", "prod"],
        default="dev",
        help="Environment to test against (default: dev)",
    )
    parser.add_argument(
        "--device",
        default=DEFAULT_DEVICE,
        help=f"Simulator device name (default: {DEFAULT_DEVICE})",
    )
    parser.add_argument(
        "--output",
        type=Path,
        help="Export results to JSON file",
    )
    parser.add_argument(
        "--verbose",
        action="store_true",
        help="Enable verbose output",
    )

    args = parser.parse_args()

    if not args.app and not args.all:
        parser.error("Either --app or --all is required")

    # Load configuration
    env_config = ENV_CONFIG.get(args.env, ENV_CONFIG["dev"])

    if not env_config["admin_key"]:
        log(f"Warning: No admin key configured for {args.env} environment", "WARNING")

    # Load features
    apps = load_features()

    # Check simulator
    if not check_simulator_booted(args.device):
        log(f"Simulator not booted: {args.device}", "INFO")
        if not boot_simulator(args.device):
            log("Failed to boot simulator", "ERROR")
            sys.exit(1)
        time.sleep(5)  # Wait for simulator to fully boot

    # Determine which apps to test
    if args.all:
        apps_to_test = list(apps.values())
    else:
        if args.app not in apps:
            log(f"Unknown app: {args.app}", "ERROR")
            sys.exit(1)
        apps_to_test = [apps[args.app]]

    # Run tests
    all_results = []
    for app in apps_to_test:
        results = run_app_tests(args.device, app, env_config)
        all_results.extend(results)

    # Print summary
    success = print_summary(all_results)

    # Export results if requested
    if args.output:
        export_results_json(all_results, args.output)

    # Exit with appropriate code
    sys.exit(0 if success else 1)


if __name__ == "__main__":
    main()
