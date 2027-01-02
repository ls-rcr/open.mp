#!/usr/bin/env bash
set -eu
[[ $# == 1 ]] || { echo "Usage: $0 main|beta" >&2; exit 1; }
exec "$(dirname -- "$0")/install.sh" "$1" --rollback
