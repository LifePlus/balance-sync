#!/usr/bin/env bash
set -euo pipefail

archive=${1:?missing archive}
digest=${2:?missing digest}
revision=${3:?missing revision}
[[ "$revision" =~ ^[0-9a-f]{40}$ && "$digest" =~ ^[0-9a-f]{64}$ ]]
[[ "$archive" =~ ^balance-sync-ci-[0-9a-f]{40}-[0-9]+\.tar\.gz$ ]]
[[ "$(hostname)" = lp-apps03-new ]]
trap 'rm -f -- "$HOME/$archive"' EXIT
printf '%s  %s\n' "$digest" "$HOME/$archive" | sha256sum --check --status
test -x /usr/bin/php8.6

# Preserve the original checkout and its persistent CSV output.
base=/home/autocomm/balance-sync-releases
sudo -n -u autocomm mkdir -p "$base"
staged=$(sudo -n -u autocomm mktemp -d "$base/${revision:0:12}-XXXXXXXX")
discard_failed_release() {
    local status=$?
    rm -f -- "$HOME/$archive"
    if ((status != 0)); then
        for pointer in "$base/current" "$base/php-runtime-ready"; do
            [[ "$(readlink -f "$pointer")" != "$staged" ]] || return "$status"
        done
        sudo -n -u autocomm rm -rf --one-file-system -- "$staged"
    fi
    return "$status"
}
trap discard_failed_release EXIT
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
mkdir -p "$original/storage"
ln -s "$original/.env" .env
ln -s "$original/storage" storage
mkdir -p bootstrap/cache
/usr/bin/php8.6 application list --raw | grep '^make:csv ' >/dev/null
/usr/bin/php8.6 application help schedule:run | grep -F "Run the scheduled commands" >/dev/null
printf '%s\n' "$revision" > REVISION
staging=false
if test -f "$base/.stage-php-runtime"; then
    staging=true
else
    # Existing integrations call this path with the host's unversioned PHP.
    test "$(readlink -f /usr/bin/php)" = /usr/bin/php8.6
    if test -L "$original/application"; then
        test "$(readlink "$original/application")" = "$base/current/application"
    elif test -e "$original/application"; then
        git -C "$original" diff --quiet HEAD -- application
        if test -e "$base/original-application"; then
            cmp "$base/original-application" "$original/application"
        else
            cp -p "$original/application" "$base/original-application"
        fi
    fi
fi
chmod --reference="$original" "$release"
if [[ "$staging" = true ]]; then
    ln -s "$release" "$release/.ready"
    mv -Tf "$release/.ready" "$base/php-runtime-ready"
    echo "Staged $revision for the PHP scheduler change"
else
    ln -s "$release" "$release/.current"
    mv -Tf "$release/.current" "$base/current"
    if ! test -L "$original/application"; then
        ln -s "$base/current/application" "$release/.entrypoint"
        mv -Tf "$release/.entrypoint" "$original/application"
    fi
    test "$(readlink -f "$original/application")" = "$release/application"
    echo "Activated CLI release $revision"
fi
DEPLOY
sudo -n -u autocomm bash -se -- "$base" <<'PRUNE'
set -euo pipefail
base=$1
kept=0
while read -r _ candidate; do
    name=${candidate##*/}
    [[ "$name" =~ ^([0-9a-f]{12})-[a-zA-Z0-9]{8}$ ]] || continue
    prefix=${BASH_REMATCH[1]}
    [[ -f "$candidate/REVISION" ]] || continue
    read -r sha < "$candidate/REVISION"
    [[ "$sha" =~ ^[0-9a-f]{40}$ && "${sha:0:12}" = "$prefix" ]] || continue
    (( kept += 1 ))
    (( kept > 5 )) || continue
    protected=false
    for pointer in "$base/current" "$base/php-runtime-ready"; do
        if [[ "$(readlink -f "$pointer")" = "$candidate" ]]; then protected=true; fi
    done
    if [[ "$protected" = false ]]; then rm -rf --one-file-system -- "$candidate"; fi
done < <(find "$base" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %p
' | sort -rn)
PRUNE
