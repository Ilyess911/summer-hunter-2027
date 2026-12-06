#!/usr/bin/env bash
# One-time move of Summer Hunter from the Mac to the server. Run from the Mac, at the repo root, AFTER
# provision.sh and a first `deploy.sh --no-restart`:
#   deploy/server/migrate.sh <public Mini App URL>     e.g. https://<server>.ts.net:8443
#
# 1. stops the Mac services (launchd bootout: the plists stay)
# 2. sends a consistent snapshot of the database, the working files (not data/backups, not logs), .env with
#    the Mac-only lines changed and every Workday password from the Keychain, into a STAGING folder
# 3. checks everything there, then promotes the staging folder to /opt/summer-hunter/data in one rename
# On any failure before the promotion, the Mac services are started again and the server keeps nothing live.
# No secret is ever printed: they go from the Keychain or .env straight into ssh's stdin.
set -euo pipefail
cd "$(dirname "$0")/../.."
HOST="${SH_DEPLOY_HOST:-oracle-vps}"
PUBLIC_URL="${1:-}"
[[ "$PUBLIC_URL" =~ ^https://[a-z0-9.-]+(:[0-9]+)?/?$ ]] || { echo "usage: $0 https://<server>.ts.net:8443" >&2; exit 2; }
BASE=/opt/summer-hunter
STAGE=$BASE/data.staging
LABELS="os web relay night bot"
uid=$(id -u)

if ssh "$HOST" "sudo test -e $BASE/data/summer_hunter.db"; then
  echo "the server already has a live database: stopping (nothing changed)" >&2
  exit 1
fi

SNAP=$(mktemp -d)
PROMOTED=0
cleanup() {
  [ -f "$SNAP/summer_hunter.db" ] && rm -f -- "$SNAP/summer_hunter.db"
  rmdir "$SNAP" 2>/dev/null || true
  if [ "$PROMOTED" = 0 ]; then
    echo "migration not finished: starting the Mac services again" >&2
    for label in $LABELS; do
      plist="$HOME/Library/LaunchAgents/com.summerhunter.$label.plist"
      [ -f "$plist" ] && launchctl bootstrap "gui/$uid" "$plist" 2>/dev/null || true
    done
  fi
}
trap cleanup EXIT

echo "1/5 stopping the Mac services"
for label in $LABELS; do
  launchctl bootout "gui/$uid/com.summerhunter.$label" 2>/dev/null || true
done
PATTERN="summer-hunter-2027/(\.venv/bin/summer-hunter|scripts/os-dev\.sh|apps/web/node_modules)|uv run summer-hunter"
for _ in $(seq 20); do pgrep -f "$PATTERN" >/dev/null || break; sleep 1; done
if pgrep -f "$PATTERN" >/dev/null; then              # leftovers of the CRM dev server (children of os-dev.sh)
  pkill -TERM -f "$PATTERN" || true
  for _ in $(seq 10); do pgrep -f "$PATTERN" >/dev/null || break; sleep 1; done
fi
if pgrep -f "$PATTERN" >/dev/null; then
  echo "a Summer Hunter process is still running on the Mac: stop it, then run again" >&2
  exit 1
fi

echo "2/5 database snapshot"
sqlite3 data/summer_hunter.db ".backup '$SNAP/summer_hunter.db'"
[ "$(sqlite3 "$SNAP/summer_hunter.db" 'PRAGMA integrity_check;')" = "ok" ] || { echo "snapshot integrity check failed" >&2; exit 1; }
LOCAL_SUM=$(shasum -a 256 "$SNAP/summer_hunter.db" | cut -d' ' -f1)

echo "3/5 sending data to a staging folder"
# A previous failed run may have left a staging folder: it is renamed aside, never deleted.
ssh "$HOST" "sudo bash -c 'if [ -e $STAGE ]; then mv -T $STAGE $STAGE.failed-\$(date +%s); fi; install -d -m 0700 -o summerhunter -g summerhunter $STAGE'"
COPYFILE_DISABLE=1 tar -C data -czf - --exclude='.DS_Store' applications apply crm cv cv_builder telegram_outbox \
  | ssh "$HOST" "sudo -u summerhunter tar -C $STAGE -xzf - --no-same-owner"
ssh "$HOST" "sudo -u summerhunter tee $STAGE/summer_hunter.db >/dev/null" < "$SNAP/summer_hunter.db"
REMOTE_SUM=$(ssh "$HOST" "sudo sha256sum $STAGE/summer_hunter.db" | cut -d' ' -f1)
[ "$LOCAL_SUM" = "$REMOTE_SUM" ] || { echo "database checksum differs after the copy" >&2; exit 1; }
ssh "$HOST" "sudo -u summerhunter install -d -m 0700 $STAGE/logs $STAGE/secrets"

echo "4/5 sending .env and the Workday passwords"
grep -v -E '^(LINKEDIN_ALERTS_DIR|SH_WEB_PUBLIC_URL)=' .env | { cat; echo "SH_WEB_PUBLIC_URL=${PUBLIC_URL%/}"; } \
  | ssh "$HOST" "sudo install -m 0600 -o summerhunter -g summerhunter /dev/stdin $BASE/shared/.env.staging"

# Every Keychain item of the service (account names read from the attribute dump, which holds no secret).
python3 - <<'PY' > "$SNAP/count"
import re, subprocess, sys
dump = subprocess.run(["security", "dump-keychain"], capture_output=True, text=True).stdout
accounts = set()
for block in dump.split("keychain: "):
    if '"svce"<blob>="summer-hunter-workday"' in block:
        m = re.search(r'"acct"<blob>="([^"]*)"', block)
        if m:
            accounts.add(m.group(1))
print(len(accounts))
PY
EXPECTED=$(cat "$SNAP/count"); rm -f -- "$SNAP/count"
python3 - <<'PY' | ssh "$HOST" "sudo -u summerhunter python3 -c '
import json, os, sys
data = json.load(sys.stdin)
fd = os.open(\"$STAGE/secrets/workday.json\", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, \"w\") as f:
    json.dump(data, f)
'"
import json, re, subprocess, sys
dump = subprocess.run(["security", "dump-keychain"], capture_output=True, text=True).stdout
out = {}
for block in dump.split("keychain: "):
    if '"svce"<blob>="summer-hunter-workday"' not in block:
        continue
    m = re.search(r'"acct"<blob>="([^"]*)"', block)
    if not m:
        continue
    r = subprocess.run(["security", "find-generic-password", "-s", "summer-hunter-workday", "-a", m.group(1), "-w"],
                       capture_output=True, text=True)
    if r.returncode == 0 and r.stdout.strip():
        out[m.group(1)] = r.stdout.strip()
json.dump(out, sys.stdout)
PY
GOT=$(ssh "$HOST" "sudo -u summerhunter python3 -c 'import json; print(len(json.load(open(\"$STAGE/secrets/workday.json\"))))'")
[ "$GOT" = "$EXPECTED" ] || { echo "Workday passwords: $GOT copied, $EXPECTED expected" >&2; exit 1; }

echo "5/5 checking and promoting"
ssh "$HOST" "sudo bash -s" <<REMOTE
set -euo pipefail
[ "\$(sudo -u summerhunter sqlite3 $STAGE/summer_hunter.db 'PRAGMA integrity_check;')" = ok ]
grep -q '^TELEGRAM_BOT_TOKEN=.' $BASE/shared/.env.staging
grep -q '^SH_WEB_PUBLIC_URL=https://' $BASE/shared/.env.staging
chown -R summerhunter:summerhunter $STAGE
chmod -R go-rwx $STAGE
[ -e $BASE/data ] && [ -z "\$(ls -A $BASE/data)" ] && rmdir $BASE/data
[ ! -e $BASE/data ] || { echo "data folder not empty" >&2; exit 1; }
mv -T $STAGE $BASE/data
mv -T $BASE/shared/.env.staging $BASE/shared/.env
REMOTE
PROMOTED=1
echo "done: $EXPECTED Workday password(s), database checksum verified. Next: deploy/server/deploy.sh (starts the services)."
