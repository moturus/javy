#!/usr/bin/env bash
set -euo pipefail

# cc-rs appends objects in batches, then indexes the completed archive with s or sD.
archive=${!#}
operation=${@: -2:1}
if [[ $# -lt 2 || ${archive##*/} != libwasm-opt-cc.a || ! $operation =~ ^-?sD?$ ]]; then
    exec "$JAVY_LLVM_AR" "$@"
fi

cd -- "$(dirname -- "$archive")"
archive=${archive##*/}
work=$(mktemp -d .binaryen-ar.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT

# cc-rs names objects <directory hash>-<source name>. Generated sources can
# have a different directory hash in each checkout. Sort by the source name.
"$JAVY_LLVM_AR" t "$archive" | LC_ALL=C sort -s -t- -k2 > "$work/members"
mapfile -t objects < "$work/members"
"$JAVY_LLVM_AR" "${@:1:$#-2}" crsD "$work/$archive" "${objects[@]}"
mv -f -- "$work/$archive" "$archive"
