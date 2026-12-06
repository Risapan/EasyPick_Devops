#!/bin/bash
# End-to-end checks against a running EasyPick stack.
# Usage: ci-smoke-test.sh <backend-url> <frontend-url>
set -euo pipefail
API=$1
WEB=$2
BODY=$(mktemp)
trap 'rm -f "$BODY"' EXIT

# check <name> <expected status> <curl args...>
check() {
    local name=$1 want=$2 got
    shift 2
    got=$(curl -s -m 10 -o "$BODY" -w '%{http_code}' "$@" || true)
    if [ "$got" != "$want" ]; then
        echo "FAIL  $name: expected $want, got $got"
        cat "$BODY"; echo
        exit 1
    fi
    echo "PASS  $name ($got)"
}

JSON='Content-Type: application/json'
EMAIL="ci-$$-$RANDOM@example.com"
PASSWORD='ci-test-password'

# A 401 for an unknown user means the backend is up AND can query MySQL
echo 'Waiting for backend + database...'
for _ in $(seq 1 40); do
    code=$(curl -s -m 5 -o /dev/null -w '%{http_code}' -H "$JSON" \
        -d '{"email":"nobody@example.com","password":"x"}' "$API/api/auth/login" || true)
    [ "$code" = 401 ] && break
    sleep 3
done

check 'backend health'           200 "$API/api/health"
check 'frontend page'            200 "$WEB/"
grep -q 'id="root"' "$BODY" || { echo 'FAIL  frontend page has no React root'; exit 1; }
check 'unknown user rejected'    401 -H "$JSON" -d '{"email":"nobody@example.com","password":"x"}' "$API/api/auth/login"
check 'invalid email rejected'   400 -H "$JSON" -d '{"name":"CI","email":"bad","password":"ci-test-password"}' "$API/api/auth/register"
check 'short password rejected'  400 -H "$JSON" -d "{\"name\":\"CI\",\"email\":\"$EMAIL\",\"password\":\"123\"}" "$API/api/auth/register"
check 'register'                 201 -H "$JSON" -d "{\"name\":\"CI\",\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" "$API/api/auth/register"
check 'duplicate email rejected' 409 -H "$JSON" -d "{\"name\":\"CI\",\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" "$API/api/auth/register"
check 'wrong password rejected'  401 -H "$JSON" -d "{\"email\":\"$EMAIL\",\"password\":\"wrong\"}" "$API/api/auth/login"
check 'login'                    200 -H "$JSON" -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" "$API/api/auth/login"
TOKEN=$(sed -n 's/.*"token":"\([^"]*\)".*/\1/p' "$BODY")
check 'profile with token'       200 -H "Authorization: Bearer $TOKEN" "$API/api/auth/me"
check 'profile without token'    401 "$API/api/auth/me"
echo 'All smoke tests passed'
