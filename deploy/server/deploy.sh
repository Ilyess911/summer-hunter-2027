#!/usr/bin/env bash
# Ship the committed code to the server as a new release and switch to it. Run from the Mac, at the repo root:
#   deploy/server/deploy.sh                build the release, switch, restart the services
#   deploy/server/deploy.sh --no-restart   build and switch only (first install, before the data move)
#   deploy/server/deploy.sh --rollback <commit>   switch back to an earlier release (already built)
#
# Layout on the server (nothing is ever deleted by this script):
#   /opt/summer-hunter/releases/<commit>/   one folder per deployed commit, owned by root once built
#   /opt/summer-hunter/units/<commit>/      the systemd units of that commit, root only, copied before any build
#   /opt/summer-hunter/app -> releases/<commit>   what the services run (root-owned link)
#   /opt/summer-hunter/shared/.env          secrets (0600), linked into every release
#   /opt/summer-hunter/data/                database and files (0700), linked into every release
# Root never runs code from a folder the service user could write. Only the files of the commit are sent (git archive).
set -euo pipefail
cd "$(dirname "$0")/../.."
HOST="${SH_DEPLOY_HOST:-oracle-vps}"
MODE="${1:-}"
case "$MODE" in ""|--no-restart|--rollback) ;; *) echo "unknown option: $MODE" >&2; exit 2;; esac

if [ "$MODE" = "--rollback" ]; then
  target="${2:-}"
  [[ "$target" =~ ^[0-9a-f]{12}$ ]] || { echo "rollback needs a 12-character commit id" >&2; exit 2; }
  ssh "$HOST" "sudo bash -s" <<REMOTE
set -euo pipefail
rel=/opt/summer-hunter/releases/$target
units=/opt/summer-hunter/units/$target
[ -x "\$rel/.venv/bin/summer-hunter" ] && [ -d "\$units" ] || { echo "no built release $target" >&2; exit 1; }
ln -sfn "\$rel" /opt/summer-hunter/app.next && mv -T /opt/summer-hunter/app.next /opt/summer-hunter/app
install -m 0644 "\$units"/sh-* /etc/systemd/system/
systemctl daemon-reload
systemctl restart sh-os-api sh-os-web sh-web sh-bot
echo "rolled back to $target"
REMOTE
  exit 0
fi

if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "uncommitted changes: commit first, the server only gets committed files" >&2
  exit 1
fi
COMMIT=$(git rev-parse --short=12 HEAD)
REL=/opt/summer-hunter/releases/$COMMIT
ssh "$HOST" "sudo install -d -m 0750 -o root -g summerhunter $REL"
# Exactly the files of the commit (git archive), unpacked by root: nothing else from the Mac goes over.
git archive --format=tar HEAD | ssh "$HOST" "sudo tar -C $REL -xf - --no-same-owner --no-same-permissions && sudo chown -R root:summerhunter $REL && sudo chmod -R g-w,o-rwx $REL"

ssh "$HOST" "sudo bash -s" <<REMOTE
set -euo pipefail
REL=$REL
COMMIT=$COMMIT
MODE='$MODE'
$(cat <<'BODY'
as_app() { sudo -u summerhunter -H env HOME=/opt/summer-hunter XDG_DATA_HOME=/opt/summer-hunter/.local/share \
  PATH=/opt/node/bin:/usr/local/bin:/usr/bin:/bin "$@"; }
# Units first, from the root-owned copy, before the service user can touch this release.
install -d -m 0700 -o root -g root "/opt/summer-hunter/units/$COMMIT"
install -m 0644 "$REL"/deploy/server/systemd/sh-* "/opt/summer-hunter/units/$COMMIT/"
ln -sfn /opt/summer-hunter/shared/.env "$REL/.env"
[ -e "$REL/data" ] || ln -s /opt/summer-hunter/data "$REL/data"
echo "$COMMIT" > "$REL/DEPLOYED_COMMIT"
# Build as the service user, then hand everything back to root (read-only for the service).
chown -R summerhunter:summerhunter "$REL"
cd "$REL"
as_app uv sync --frozen --no-dev --quiet
as_app .venv/bin/playwright install chromium >/dev/null
cd apps/web
as_app pnpm install --frozen-lockfile --silent
as_app env SH_API_URL=http://127.0.0.1:8800 NEXT_TELEMETRY_DISABLED=1 pnpm build >/dev/null
chown -R root:summerhunter "$REL"
chmod -R g-w,o-rwx "$REL"
install -d -m 0700 -o summerhunter -g summerhunter "$REL/apps/web/.next/cache"
# Switch atomically (rename over the old link), then install this release's units.
ln -sfn "$REL" /opt/summer-hunter/app.next && mv -T /opt/summer-hunter/app.next /opt/summer-hunter/app
install -m 0644 "/opt/summer-hunter/units/$COMMIT"/sh-* /etc/systemd/system/
systemctl daemon-reload
if [ "$MODE" != "--no-restart" ]; then
  systemctl enable sh-os-api sh-os-web sh-web sh-bot sh-night.timer sh-relay.timer >/dev/null 2>&1
  systemctl restart sh-os-api sh-os-web sh-web sh-bot
  systemctl start sh-night.timer sh-relay.timer
fi
echo "deployed $COMMIT"
BODY
)
REMOTE
