#!/bin/sh
set -eu
output="/code/build/Output/$CONFIG/Server/components"
# A failed rebuild must not leave an installable mix of old and new components.
rm -f "$output/GTALoader.so" "$output/NPCPhysics.so"
sh /code/docker/build_ubuntu-22.04/docker-entrypoint.sh

cd /code/build
# NPCPhysics reads OMP_COMMIT from OMP_DIR. The checkout is read-only and
# the cached Ubuntu image doesn't require git.
mkdir -p omp-headers
ln -sfn /code/SDK /code/Shared /code/lib omp-headers/
printf '%s\n' "$OMP_BUILD_COMMIT" > omp-headers/OMP_COMMIT

build_component() {
    name=$1
    src=$2
    shift 2
    cmake -S "$src" -B "$name" -G Ninja -DCMAKE_BUILD_TYPE="$CONFIG" \
        -DTARGET_BUILD_ARCH=x86 -DSTATIC_STDCXX=ON "$@"
    cmake --build "$name" --parallel "${BUILD_JOBS:-$(nproc)}"
}
build_component GTALoader omp-gta-loader -DGTALOADER_VERSION=1.1.0 \
    -DOMP_SDK_DIR=/code/SDK -DPAWN_DIR=/code/lib/pawn
build_component NPCPhysics omp-npc-physics -DNPCPHYSICS_VERSION=1.0.0 \
    -DOMP_DIR=/code/build/omp-headers -DGTALOADER_DIR=/code/build/omp-gta-loader
install -m 755 GTALoader/GTALoader.so NPCPhysics/NPCPhysics.so "$output/"
