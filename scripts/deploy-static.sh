#!/usr/bin/env bash
set -euo pipefail

if (( $# != 4 )); then
  printf 'Usage: bash %s FULL_COMMIT WEB_ROOT BACKUP_PARENT HTTPS_BASE_URL\n' "$0" >&2
  exit 2
fi

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
commit=$(git -C "$repo" rev-parse --verify --end-of-options "$1^{commit}")
if [[ "$1" != "$commit" || "$4" != https://* || "$4" == *[?#]* ]]; then
  printf 'Supply a full commit SHA and an HTTPS base URL without a query or fragment.\n' >&2
  exit 2
fi
root=$(realpath -e -- "$2")
backup_parent=$(realpath -e -- "$3")
base_url=${4%/}
if [[ ! -d "$root" || ! -d "$backup_parent" || "$backup_parent/" == "$root/"* ]]; then
  printf 'Supply existing directories with the backup directory outside the web root.\n' >&2
  exit 2
fi

files=(styles.css index.html)
for name in "${files[@]}"; do
  if [[ ! -f "$root/$name" || -L "$root/$name" ]]; then
    printf 'Expected an existing regular file at %s/%s\n' "$root" "$name" >&2
    exit 2
  fi
done

backup=$(mktemp -d -- "$backup_parent/portfolio-backup.XXXXXXXX")
for name in "${files[@]}"; do
  cp -p -- "$root/$name" "$backup/$name"
done
printf 'Backup saved to %s\n' "$backup"

stage=$(mktemp -d -- "$root/.portfolio-stage.XXXXXXXX")
changed=0
verified=0
cleanup() {
  local status=$? name
  trap - EXIT
  if (( changed && ! verified )); then
    local restored=1
    for name in "${files[@]}"; do
      if ! cp -p -- "$backup/$name" "$stage/restore-$name" ||
         ! mv -fT -- "$stage/restore-$name" "$root/$name" ||
         ! cmp -s -- "$backup/$name" "$root/$name"; then
        restored=0
      fi
    done
    if (( restored )); then
      printf 'Restored and verified previous files from %s\n' "$backup" >&2
    else
      printf 'Rollback incomplete. Backup saved to %s\n' "$backup" >&2
    fi
  fi
  if ! rm -r -- "$stage" && (( status == 0 )); then
    status=1
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for name in "${files[@]}"; do
  git -C "$repo" show "$commit:site/$name" > "$stage/$name"
  chmod --reference="$root/$name" "$stage/$name"
done
if ! grep -Fq 'rel="stylesheet" href="styles.css"' "$stage/index.html"; then
  printf 'The requested homepage must link to styles.css.\n' >&2
  exit 2
fi

changed=1
for name in "${files[@]}"; do
  mv -fT -- "$stage/$name" "$root/$name"
done
for name in "${files[@]}"; do
  url="$base_url/$name"
  if [[ "$name" == index.html ]]; then url="$base_url/"; fi
  metadata=$(curl --silent --show-error --fail --max-time 15 --proto '=https' \
    -H 'Cache-Control: no-cache' -o "$stage/live-$name" -w '%{http_code} %{content_type}' "$url")
  printf '%s %s\n' "$url" "$metadata"
  case "$name:$metadata" in
    'index.html:200 text/html'*|'styles.css:200 text/css'*) ;;
    *) printf 'Unexpected HTTPS status or content type for %s\n' "$url" >&2; exit 1 ;;
  esac
  git -C "$repo" show "$commit:site/$name" | cmp - "$stage/live-$name"
done

verified=1
printf 'HTTPS responses match commit %s\n' "$commit"
