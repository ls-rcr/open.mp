#!/usr/bin/env bash
set -eu

root=$(cd -P -- "$(dirname -- "$0")/.." && pwd)
printf '%-8s %-13s %-16s %s\n' Server State Version Commit
for pair in Main:samp-main Beta1:samp-test Beta2:samp-test-beta2; do
    unit=${pair#*:}.service
    state=$(systemctl show "$unit" -p ActiveState --value) || state=unknown
    version=- commit=-
    if [[ $state == active ]]; then
        version=unknown commit=unknown
        id=$(systemctl show "$unit" -p InvocationID --value) || id=
        if [[ $id =~ ^[0-9a-f]{32}$ ]]; then
            line=$(journalctl -q --no-pager -o cat -n 1 -u "$unit" \
                "_SYSTEMD_INVOCATION_ID=$id" -g 'Starting open.mp server' || :)
            if [[ $line =~ Starting\ open\.mp\ server\ \(([0-9.]+)\)\ from\ commit\ ([[:xdigit:]]{8,40}) ]]; then
                version=${BASH_REMATCH[1]}
                commit=${BASH_REMATCH[2]:0:8}
            fi
        fi
    fi
    printf '%-8s %-13s %-16s %s\n' "${pair%:*}" "${state:-unknown}" "$version" "$commit"
done
printf '\nCheckout: %s\n' "$(git -C "$root" rev-parse --short=8 HEAD || echo unknown)"
