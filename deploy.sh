#!/usr/bin/env bash
set -euo pipefail

archive=${1:?missing archive}
digest=${2:?missing digest}
revision=${3:?missing revision}
[[ "$revision" =~ ^[0-9a-f]{40}$ && "$digest" =~ ^[0-9a-f]{64}$ ]]
[[ "$archive" =~ ^balance-sync-ci-[0-9a-f]{40}-[0-9]+\.tar\.gz$ ]]
[[ "$(hostname)" = lp-apps03-new ]]
printf '%s  %s\n' "$digest" "$HOME/$archive" | sha256sum --check --status
test -x /usr/bin/php8.6

# Preserve the original checkout and its persistent CSV output.
base=/home/autocomm/balance-sync-releases
sudo -n -u autocomm mkdir -p "$base"
staged=$(sudo -n -u autocomm mktemp -d "$base/${revision:0:12}-XXXXXXXX")
sudo -n -u autocomm tar -xzf - -C "$staged" < "$HOME/$archive"
rm "$HOME/$archive"
sudo -n -u autocomm bash -se -- "$base" "$staged" "$revision" <<'DEPLOY'
set -euo pipefail
base=$1
release=$2
revision=$3
original=/home/autocomm/balance-sync
cd "$release"
test -f "$original/.env"
test -d "$original/storage"
ln -s "$original/.env" .env
ln -s "$original/storage" storage
mkdir -p bootstrap/cache
/usr/bin/php8.6 application list --raw | grep '^make:csv ' >/dev/null
/usr/bin/php8.6 application help schedule:run | grep -F "Run the scheduled commands" >/dev/null
printf '%s\n' "$revision" > REVISION
ln -s "$release" "$release/.current"
mv -Tf "$release/.current" "$base/current"
echo "Prepared CLI release $revision"
DEPLOY
