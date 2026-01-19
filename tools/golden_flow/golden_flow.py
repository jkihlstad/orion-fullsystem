#!/usr/bin/env python3
"""
Golden Flow Test Harness for Orion Edge Gateway

This script runs a comprehensive suite of smoke tests against the gateway:
- Health check
- Consent/get
- Profile/get
- Blob upload (signUpload + upload)
- Smoke events for all configured apps
- Events list via admin endpoint
- Ops endpoints (convex/brain/neo4j)

Environment variables (from .env):
- GATEWAY_URL: Base URL of the gateway (default: http://127.0.0.1:8787)
- ADMIN_API_KEY: Admin key for /v1/events/list
- CLERK_JWT: JWT token for authenticated endpoints
- HMAC_SECRET: Optional HMAC secret for request signing
- APPS: Space-separated list of apps to test
"""

import os
import sys
import json
import time
import hmac
import hashlib
import base64
from typing import Optional
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError
from urllib.parse import urljoin


# ANSI color codes for output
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
    print(f"{Colors.GREEN}[PASS]{Colors.RESET} {msg}")


def log_error(msg: str) -> None:
    print(f"{Colors.RED}[FAIL]{Colors.RESET} {msg}")


def log_warn(msg: str) -> None:
    print(f"{Colors.YELLOW}[WARN]{Colors.RESET} {msg}")


def log_section(msg: str) -> None:
    print(f"\n{Colors.BOLD}{'=' * 60}{Colors.RESET}")
    print(f"{Colors.BOLD}{msg}{Colors.RESET}")
    print(f"{Colors.BOLD}{'=' * 60}{Colors.RESET}")


class GoldenFlowTester:
    """Main test harness for golden flow testing."""

    def __init__(self):
        self.gateway_url = os.getenv("GATEWAY_URL", "http://127.0.0.1:8787").rstrip("/")
        self.admin_api_key = os.getenv("ADMIN_API_KEY", "")
        self.clerk_jwt = os.getenv("CLERK_JWT", "")
        self.hmac_secret = os.getenv("HMAC_SECRET", "")
        self.apps = os.getenv("APPS", "dashboard calendar tasks email finance browser").split()

        self.passed = 0
        self.failed = 0
        self.warnings = 0

    def _make_signature(self, payload: str, timestamp: str) -> str:
        """Generate HMAC signature for request signing."""
        if not self.hmac_secret:
            return ""
        message = f"{timestamp}.{payload}"
        signature = hmac.new(
            self.hmac_secret.encode(),
            message.encode(),
            hashlib.sha256
        ).digest()
        return base64.b64encode(signature).decode()

    def _request(
        self,
        method: str,
        path: str,
        data: Optional[dict] = None,
        headers: Optional[dict] = None,
        auth: bool = False,
        admin: bool = False,
        sign: bool = False,
        raw_data: Optional[bytes] = None,
        content_type: Optional[str] = None,
    ) -> tuple[int, dict | str | bytes]:
        """Make HTTP request to the gateway."""
        url = urljoin(self.gateway_url + "/", path.lstrip("/"))

        req_headers = {
            "Content-Type": content_type or "application/json",
            "Accept": "application/json",
        }

        if headers:
            req_headers.update(headers)

        if auth and self.clerk_jwt:
            req_headers["Authorization"] = f"Bearer {self.clerk_jwt}"

        if admin and self.admin_api_key:
            req_headers["X-Admin-Key"] = self.admin_api_key

        body = None
        if raw_data is not None:
            body = raw_data
        elif data is not None:
            body = json.dumps(data).encode()

        if sign and self.hmac_secret and body:
            timestamp = str(int(time.time()))
            signature = self._make_signature(body.decode() if isinstance(body, bytes) else "", timestamp)
            req_headers["X-Signature-Timestamp"] = timestamp
            req_headers["X-Signature"] = signature

        req = Request(url, data=body, headers=req_headers, method=method)

        try:
            with urlopen(req, timeout=30) as response:
                response_data = response.read()
                try:
                    return response.status, json.loads(response_data)
                except json.JSONDecodeError:
                    return response.status, response_data
        except HTTPError as e:
            response_data = e.read()
            try:
                return e.code, json.loads(response_data)
            except json.JSONDecodeError:
                return e.code, response_data.decode() if response_data else str(e)
        except URLError as e:
            return 0, str(e)
        except Exception as e:
            return 0, str(e)

    def test_health(self) -> bool:
        """Test health check endpoint."""
        log_info("Testing health check endpoint...")
        status, data = self._request("GET", "/health")

        if status == 200:
            log_success(f"Health check passed: {data}")
            self.passed += 1
            return True
        else:
            log_error(f"Health check failed: status={status}, response={data}")
            self.failed += 1
            return False

    def test_consent_get(self) -> bool:
        """Test consent/get endpoint."""
        log_info("Testing consent/get endpoint...")

        if not self.clerk_jwt:
            log_warn("Skipping consent/get - no CLERK_JWT configured")
            self.warnings += 1
            return False

        status, data = self._request("GET", "/v1/consent/get", auth=True)

        if status == 200:
            log_success(f"Consent/get passed: {data}")
            self.passed += 1
            return True
        elif status == 401:
            log_warn(f"Consent/get returned 401 - JWT may be expired or invalid")
            self.warnings += 1
            return False
        else:
            log_error(f"Consent/get failed: status={status}, response={data}")
            self.failed += 1
            return False

    def test_profile_get(self) -> bool:
        """Test profile/get endpoint."""
        log_info("Testing profile/get endpoint...")

        if not self.clerk_jwt:
            log_warn("Skipping profile/get - no CLERK_JWT configured")
            self.warnings += 1
            return False

        status, data = self._request("GET", "/v1/profile/get", auth=True)

        if status == 200:
            log_success(f"Profile/get passed: {data}")
            self.passed += 1
            return True
        elif status == 401:
            log_warn(f"Profile/get returned 401 - JWT may be expired or invalid")
            self.warnings += 1
            return False
        else:
            log_error(f"Profile/get failed: status={status}, response={data}")
            self.failed += 1
            return False

    def test_blob_upload(self) -> bool:
        """Test blob upload flow (signUpload + upload)."""
        log_info("Testing blob upload flow...")

        if not self.clerk_jwt:
            log_warn("Skipping blob upload - no CLERK_JWT configured")
            self.warnings += 1
            return False

        # Step 1: Get signed upload URL
        log_info("  Step 1: Getting signed upload URL...")
        status, data = self._request(
            "POST",
            "/v1/blob/signUpload",
            data={
                "filename": "golden_flow_test.txt",
                "contentType": "text/plain",
                "size": 24,
            },
            auth=True,
        )

        if status != 200:
            log_error(f"  signUpload failed: status={status}, response={data}")
            self.failed += 1
            return False

        if not isinstance(data, dict) or "uploadUrl" not in data:
            log_error(f"  signUpload missing uploadUrl: {data}")
            self.failed += 1
            return False

        upload_url = data.get("uploadUrl", "")
        log_info(f"  Got upload URL: {upload_url[:50]}...")

        # Step 2: Upload the blob
        log_info("  Step 2: Uploading blob...")
        test_content = b"Golden flow test data!\n"

        try:
            req = Request(
                upload_url,
                data=test_content,
                headers={"Content-Type": "text/plain"},
                method="PUT"
            )
            with urlopen(req, timeout=30) as response:
                upload_status = response.status
        except HTTPError as e:
            upload_status = e.code
        except Exception as e:
            log_error(f"  Upload failed with exception: {e}")
            self.failed += 1
            return False

        if upload_status in (200, 201, 204):
            log_success(f"Blob upload passed: signUpload + upload successful")
            self.passed += 1
            return True
        else:
            log_error(f"  Upload failed: status={upload_status}")
            self.failed += 1
            return False

    def test_smoke_event(self, app: str) -> bool:
        """Test smoke event emission for an app."""
        log_info(f"Testing smoke event for app: {app}...")

        if not self.clerk_jwt:
            log_warn(f"Skipping smoke event for {app} - no CLERK_JWT configured")
            self.warnings += 1
            return False

        event_data = {
            "type": "smoke",
            "app": app,
            "timestamp": int(time.time() * 1000),
            "payload": {
                "test": True,
                "source": "golden_flow",
            },
        }

        status, data = self._request(
            "POST",
            "/v1/events/emit",
            data=event_data,
            auth=True,
            sign=bool(self.hmac_secret),
        )

        if status in (200, 201, 202):
            log_success(f"Smoke event for {app} passed: {data}")
            self.passed += 1
            return True
        elif status == 401:
            log_warn(f"Smoke event for {app} returned 401 - JWT may be expired")
            self.warnings += 1
            return False
        else:
            log_error(f"Smoke event for {app} failed: status={status}, response={data}")
            self.failed += 1
            return False

    def test_events_list(self) -> bool:
        """Test events/list admin endpoint."""
        log_info("Testing events/list admin endpoint...")

        if not self.admin_api_key:
            log_warn("Skipping events/list - no ADMIN_API_KEY configured")
            self.warnings += 1
            return False

        status, data = self._request(
            "GET",
            "/v1/events/list?limit=10",
            admin=True,
        )

        if status == 200:
            event_count = len(data) if isinstance(data, list) else "unknown"
            log_success(f"Events/list passed: retrieved {event_count} events")
            self.passed += 1
            return True
        elif status == 401 or status == 403:
            log_warn(f"Events/list returned {status} - admin key may be invalid")
            self.warnings += 1
            return False
        else:
            log_error(f"Events/list failed: status={status}, response={data}")
            self.failed += 1
            return False

    def test_ops_convex(self) -> bool:
        """Test Convex ops endpoint."""
        log_info("Testing Convex ops endpoint...")

        status, data = self._request("GET", "/ops/convex/health")

        if status == 200:
            log_success(f"Convex ops passed: {data}")
            self.passed += 1
            return True
        elif status == 404:
            log_warn("Convex ops endpoint not found (may not be configured)")
            self.warnings += 1
            return False
        else:
            log_error(f"Convex ops failed: status={status}, response={data}")
            self.failed += 1
            return False

    def test_ops_brain(self) -> bool:
        """Test Brain ops endpoint."""
        log_info("Testing Brain ops endpoint...")

        status, data = self._request("GET", "/ops/brain/health")

        if status == 200:
            log_success(f"Brain ops passed: {data}")
            self.passed += 1
            return True
        elif status == 404:
            log_warn("Brain ops endpoint not found (may not be configured)")
            self.warnings += 1
            return False
        else:
            log_error(f"Brain ops failed: status={status}, response={data}")
            self.failed += 1
            return False

    def test_ops_neo4j(self) -> bool:
        """Test Neo4j ops endpoint."""
        log_info("Testing Neo4j ops endpoint...")

        status, data = self._request("GET", "/ops/neo4j/health")

        if status == 200:
            log_success(f"Neo4j ops passed: {data}")
            self.passed += 1
            return True
        elif status == 404:
            log_warn("Neo4j ops endpoint not found (may not be configured)")
            self.warnings += 1
            return False
        else:
            log_error(f"Neo4j ops failed: status={status}, response={data}")
            self.failed += 1
            return False

    def run_all_tests(self) -> bool:
        """Run all golden flow tests."""
        log_section("Golden Flow Test Harness - Orion Edge Gateway")

        log_info(f"Gateway URL: {self.gateway_url}")
        log_info(f"Apps to test: {', '.join(self.apps)}")
        log_info(f"Admin key configured: {'Yes' if self.admin_api_key else 'No'}")
        log_info(f"JWT configured: {'Yes' if self.clerk_jwt else 'No'}")
        log_info(f"HMAC signing: {'Yes' if self.hmac_secret else 'No'}")

        # Health check
        log_section("Health Check")
        self.test_health()

        # Authenticated endpoints
        log_section("Authenticated Endpoints")
        self.test_consent_get()
        self.test_profile_get()

        # Blob upload
        log_section("Blob Upload")
        self.test_blob_upload()

        # Smoke events for all apps
        log_section("Smoke Events")
        for app in self.apps:
            self.test_smoke_event(app)

        # Events list (admin)
        log_section("Admin Endpoints")
        self.test_events_list()

        # Ops endpoints
        log_section("Ops Endpoints")
        self.test_ops_convex()
        self.test_ops_brain()
        self.test_ops_neo4j()

        # Summary
        log_section("Test Summary")
        total = self.passed + self.failed
        print(f"{Colors.GREEN}Passed: {self.passed}{Colors.RESET}")
        print(f"{Colors.RED}Failed: {self.failed}{Colors.RESET}")
        print(f"{Colors.YELLOW}Warnings: {self.warnings}{Colors.RESET}")

        if self.failed == 0:
            print(f"\n{Colors.GREEN}{Colors.BOLD}All tests passed!{Colors.RESET}")
            return True
        else:
            print(f"\n{Colors.RED}{Colors.BOLD}Some tests failed.{Colors.RESET}")
            return False


def main():
    """Main entry point."""
    tester = GoldenFlowTester()
    success = tester.run_all_tests()
    sys.exit(0 if success else 1)


if __name__ == "__main__":
    main()
