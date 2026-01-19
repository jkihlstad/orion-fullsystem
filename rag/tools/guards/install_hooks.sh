#!/usr/bin/env bash
set -euo pipefail

REPO="$1"
HOOK_DIR="${REPO}/.git/hooks"

mkdir -p "$HOOK_DIR"

cat > "${HOOK_DIR}/pre-commit" <<'HOOK'
#!/usr/bin/env bash
set -euo pipefail

# Run shared guards (if available)
GUARDS="/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/rag/tools/guards"

if [[ -f "$GUARDS/guard_unknown_eventtypes.py" ]]; then
  python3 "$GUARDS/guard_unknown_eventtypes.py"
fi

if [[ -f "$GUARDS/guard_gateway_routes_doc.py" ]]; then
  python3 "$GUARDS/guard_gateway_routes_doc.py"
fi

if [[ -f "$GUARDS/guard_contract_change_requires_downstream.py" ]]; then
  python3 "$GUARDS/guard_contract_change_requires_downstream.py"
fi

exit 0
HOOK

chmod +x "${HOOK_DIR}/pre-commit"

echo "Installed pre-commit hooks in: $REPO"
