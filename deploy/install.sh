#!/usr/bin/env bash
set -euo pipefail

die() { echo "$*" >&2; exit 1; }
[[ $# == 1 || ( $# == 2 && ( $2 == --rollback || $2 == --check ) ) ]] || die "Usage: $0 main|beta [--check]"
case $1 in
    main) target=/home/samp/server_main; units=(samp-main.service) ;;
    beta) target=/home/samp/server_test; units=(samp-test.service samp-test-beta2.service) ;;
    *) die "Usage: $0 main|beta" ;;
esac

# Never perform privileged writes in a game-writable directory.
[[ $(id -un) == samp && $EUID != 0 ]] || die "Run as samp (sudo -u samp -- $0 $*)"
root=$(cd -P -- "$(dirname -- "$0")/.." && pwd)
cd -P -- "$target"
[[ $PWD == "$target" ]] || die "Unexpected server path: $PWD"
exec 9<.
flock -n 9 || die "Another deployment is active"
exe=omp-server-custom
backup=.omp-backup
source="${OMP_BUILD_DIR:-$root/build}/Output/RelWithDebInfo/Server"
if [[ ${2:-} == --rollback ]]; then
    [[ -d $backup ]] || die "No backup for $1"
    source=$backup
fi

check_stopped() {
    local unit proc
    for unit in "${units[@]}"; do
        [[ $(systemctl show "$unit" -p LoadState --value) == loaded &&
           $(systemctl show "$unit" -p ActiveState --value) == inactive &&
           $(systemctl show "$unit" -p MainPID --value) == 0 ]] ||
            die "$unit must be loaded and stopped"
    done
    for proc in /proc/[0-9]*; do
        if [[ $proc/exe -ef $1 ]] ||
           { [[ $proc/cwd -ef . ]] && grep -qs '^omp-server' "$proc/comm"; }; then
            die "Server process ${proc##*/} still running"
        fi
    done
}

if [[ ${2:-} != --check ]]; then check_stopped "$exe"; fi
[[ -w . ]] || die "Cannot write to $target"
[[ -f $exe && ! -L $exe && -d components && ! -L components ]] || die "Unexpected runtime layout"
[[ ! -e .omp-old-components && ! -L .omp-old-components ]] || die "Inspect previous interrupted deployment"
[[ ! -L $backup && ( ! -e $backup || -d $backup ) ]] || die "Invalid backup"

# Include both LS-RCR physics components in the same backup and swap.
# Fixes.so is optional and disabled in this build.
files=(omp-server)
for name in '$CAPI' Actors Checkpoints Classes Console CustomModels Databases Dialogs \
    GangZones GTALoader LegacyConfig LegacyNetwork Menus NPCPhysics NPCs Objects Pawn Pickups \
    Recordings TextDraws TextLabels Timers Unicode Variables Vehicles; do
    files+=("components/$name.so")
done
for file in "${files[@]}"; do
    current=$file
    if [[ $file == omp-server ]]; then current=$exe; fi
    [[ -f $current && -r $current && ! -L $current && -f $source/$file && ! -L $source/$file ]] ||
        die "Missing, unreadable or linked runtime file: $file"
    LC_ALL=C file -b "$source/$file" | grep -Eq '^ELF 32-bit LSB .*Intel (i386|80386)' ||
        die "Expected Linux x86 binary: $file"
done
if [[ ${2:-} == --check ]]; then
    echo "Checked ${#files[@]} runtime files for $target from $source. No files changed."
    exit 0
fi

work=$(mktemp -d .omp-stage.XXXXXXXX)
cleanup() {
    set +e
    if [[ -e $work/original && -e $work/new/omp-server ]]; then
        if [[ -d .omp-old-components ]]; then
            if [[ -d components ]]; then mv -T components "$work/rejected" || return 1; fi
            mv -T .omp-old-components components || return 1
        fi
        mv -T "$work/original" "$exe" || return 1
        if [[ ! -d $work/save && -d $backup ]]; then mv -T "$backup" "$work/save" || return 1; fi
    fi
    if [[ -d $work/previous && ! -e $backup ]]; then mv -T "$work/previous" "$backup" || return 1; fi
    rm -rf -- "$work"
}
trap cleanup EXIT
trap 'echo "Deployment failed at line $LINENO" >&2' ERR
trap 'exit 1' INT TERM HUP
mkdir -p "$work/new" "$work/save/components"
cp -a --no-preserve=ownership components "$work/new/"
for file in "${files[@]}"; do
    current=$file
    if [[ $file == omp-server ]]; then current=$exe; fi
    cp -p --no-preserve=ownership "$current" "$work/save/$file"
    install -m 755 "$source/$file" "$work/new/$file"
    cmp "$source/$file" "$work/new/$file"
done

# Withdraw the entry point before changing components. Never truncate a mapped file.
check_stopped "$exe"
mv -T "$exe" "$work/original"
check_stopped "$work/original"
mv -T components .omp-old-components
mv -T "$work/new/components" components
if [[ -d $backup ]]; then mv -T "$backup" "$work/previous"; fi
mv -T "$work/save" "$backup"
check_stopped "$work/original"
mv -T "$work/new/omp-server" "$exe"
trap - EXIT INT TERM HUP
rm -rf -- "$work"
if [[ -O .omp-old-components && -w .omp-old-components ]]; then
    rm -rf .omp-old-components
else
    # The original main directory belongs to a different account and is read-only.
    mv -T .omp-old-components ".omp-retired-${work##*.}"
fi
echo "Installed $source in $target. Previous runtime: $target/$backup. Services left stopped."
