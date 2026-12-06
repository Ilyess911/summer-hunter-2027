#!/usr/bin/env bash
# Nightly backup of Summer Hunter on the server (root, systemd timer), then copied to Google Drive (rclone).
#   db/     consistent SQLite snapshot (online backup API, safe with WAL), integrity-checked, gzipped, newest $KEEP kept
#   files/  CVs, letters, application folders: copied, never deleted here (append-only mirror)
# Secrets (data/secrets, the .env) are NOT copied. Old snapshots are removed by exact name only, here only:
# on Drive `rclone copy` only adds (Drive keeps every snapshot). Remote `gdrive` in /root/.config/rclone (0600).
set -euo pipefail
DATA=/opt/summer-hunter/data
DEST=/var/backups/summer-hunter
OWNER=root
DRIVE="gdrive:Backup Summer Hunter"
KEEP=14

[ -f "$DATA/summer_hunter.db" ] || { echo "no database in $DATA" >&2; exit 1; }
install -d -m 700 -o "$OWNER" -g "$OWNER" "$DEST" "$DEST/db" "$DEST/files"
ts=$(TZ=Europe/Paris date +%F_%H%M)
tmp="$DEST/db/.sh-$ts.db"
trap 'rm -f -- "$tmp"' EXIT

python3 - "$DATA/summer_hunter.db" "$tmp" <<'PY'
import sqlite3, sys
src = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
dst = sqlite3.connect(sys.argv[2])
src.backup(dst)
ok = dst.execute("pragma integrity_check").fetchone()[0]
n = dst.execute("select count(*) from crm_applications").fetchone()[0]
dst.close(); src.close()
if ok != "ok":
    sys.exit(f"integrity_check failed: {ok}")
print(f"snapshot ok, {n} applications")
PY
gzip -9 -- "$tmp"
out="$DEST/db/sh-$ts.db.gz"
mv -- "$tmp.gz" "$out"
chown "$OWNER:$OWNER" "$out"; chmod 600 "$out"
echo "wrote $out ($(stat -c %s "$out") bytes)"

for dir in cv cv_builder applications apply crm; do
  [ -d "$DATA/$dir" ] || continue
  rsync -a --exclude='*.lock' --chown="$OWNER:$OWNER" --chmod=Du=rwx,Dgo=,Fu=rw,Fgo= "$DATA/$dir" "$DEST/files/"
done
echo "files mirrored"

ls -1t "$DEST"/db/sh-*.db.gz | tail -n +$((KEEP + 1)) | while read -r old; do
  rm -f -- "$old" && echo "pruned $old"
done

if rclone listremotes 2>/dev/null | grep -qx 'gdrive:'; then
  rclone copy "$DEST/db" "$DRIVE/db" --transfers 2 --retries 5 --low-level-retries 10
  rclone copy "$DEST/files" "$DRIVE/files" --transfers 4 --retries 5 --low-level-retries 10
  echo "copied to Google Drive"
else
  echo "no gdrive remote: Google Drive copy skipped" >&2
  exit 1
fi
