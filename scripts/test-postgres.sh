#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

cases=()
case "${1:-all}" in
  all) ;;
  normal) cases+=('-Dit.test=PostgresIntegrationTest#normalDetectionAndResponseMatchContract') ;;
  concurrency) cases+=('-Dit.test=PostgresIntegrationTest#concurrentClaimAndStaleVersionHaveOneWinner') ;;
  invalid) cases+=('-Dit.test=PostgresIntegrationTest#missingCustomerRollsBackEarlierSuccessfulInsert') ;;
  rollback) cases+=('-Dit.test=PostgresIntegrationTest#connectionTerminationRollsBackProtection') ;;
  *) printf 'Use: bash scripts/test-postgres.sh {all|normal|concurrency|invalid|rollback}\n' >&2; exit 2 ;;
esac

container="bankwatch-test-$(openssl rand -hex 6)"
export POSTGRES_PASSWORD BANKWATCH_TEST_OWNER_PASSWORD BANKWATCH_TEST_APP_PASSWORD BANKWATCH_TEST_VERIFIER_PASSWORD
POSTGRES_PASSWORD=$(openssl rand -hex 24)
BANKWATCH_TEST_OWNER_PASSWORD=$(openssl rand -hex 24)
BANKWATCH_TEST_APP_PASSWORD=$(openssl rand -hex 24)
BANKWATCH_TEST_VERIFIER_PASSWORD=$(openssl rand -hex 24)

docker run -d --name "$container" -e POSTGRES_PASSWORD \
  --publish 127.0.0.1::5432 --tmpfs /var/lib/postgresql/data:rw postgres:16.16 >/dev/null
trap 'docker rm -f "$container" >/dev/null' EXIT

ready=0
for attempt in {1..50}; do
  if docker exec "$container" pg_isready -h 127.0.0.1 -U postgres >/dev/null; then ready=1; break; fi
  sleep 1
done
if [[ "$ready" != 1 ]]; then
  printf 'The temporary PostgreSQL instance did not become ready.\n' >&2
  exit 1
fi

docker exec -i -e BANKWATCH_TEST_OWNER_PASSWORD -e BANKWATCH_TEST_APP_PASSWORD \
  -e BANKWATCH_TEST_VERIFIER_PASSWORD "$container" psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres <<'SQL'
\getenv owner_password BANKWATCH_TEST_OWNER_PASSWORD
\getenv app_password BANKWATCH_TEST_APP_PASSWORD
\getenv verifier_password BANKWATCH_TEST_VERIFIER_PASSWORD
CREATE ROLE bankwatch_owner LOGIN PASSWORD :'owner_password';
CREATE ROLE bankwatch_app LOGIN PASSWORD :'app_password';
CREATE ROLE bankwatch_test_verifier LOGIN PASSWORD :'verifier_password';
GRANT pg_signal_backend TO bankwatch_test_verifier;
CREATE DATABASE bankwatch_test_submission OWNER bankwatch_owner;
SQL

address=$(docker port "$container" 5432/tcp)
export BANKWATCH_TEST_DB_URL="jdbc:postgresql://127.0.0.1:${address##*:}/bankwatch_test_submission"
export BANKWATCH_TEST_OWNER_USER=bankwatch_owner BANKWATCH_TEST_VERIFIER_USER=bankwatch_test_verifier
sh ./mvnw -B -ntp -Ppostgres-it "${cases[@]}" verify
