#!/bin/bash
set -e

# Detect host platform
OS="$(uname -s)"
case "$OS" in
    Linux*)            HOST="linux" ;;
    MINGW*|CYGWIN*|MSYS*) HOST="windows" ;;
    *)                 HOST="linux" ;;
esac

BUILD_DIR=build
JOBS=""
MEMORY=""
DOCKER_IMAGE="open.mp/build:ubuntu-22.04"
DOCKER_DIR="docker/build_ubuntu-22.04"
REBUILD=0
TARGET=""
CONFIG="RelWithDebInfo"

usage() {
    echo "Usage: $0 --linux [--rebuild] [--build-dir DIR] [--jobs N] [--memory 8g] | --win32"
    exit 1
}

while (( $# )); do
    case "$1" in
        --linux|-l)   TARGET="linux" ;;
        --win32|-w)   TARGET="win32" ;;
        --rebuild|-r) REBUILD=1 ;;
        --build-dir) [[ -n $2 ]] || usage; BUILD_DIR=$2; shift ;;
        --jobs) [[ $2 =~ ^[1-9][0-9]*$ ]] || usage; JOBS=$2; shift ;;
        --memory) [[ $2 =~ ^[1-9][0-9]*[mMgG]$ ]] || usage; MEMORY=$2; shift ;;
        *) echo "Unknown option: $1"; usage ;;
    esac
    shift
done

if [ -z "$TARGET" ]; then
    TARGET="linux"
fi
if [[ $TARGET == win32 && ( $BUILD_DIR != build || -n $JOBS || -n $MEMORY ) ]]; then usage; fi

OMP_BUILD_VERSION=$(git rev-list $(git rev-list --max-parents=0 HEAD) HEAD | wc -l | tr -d ' ')
OMP_BUILD_COMMIT=$(git rev-parse HEAD)

# Never erase a caller-supplied directory when switching targets.
mkdir -p -- "$BUILD_DIR"
BUILD_DIR=$(cd -- "$BUILD_DIR" && pwd -P)
if [[ $BUILD_DIR == / || $BUILD_DIR == "$(pwd -P)" ]]; then
    echo "Use a dedicated build directory." >&2
    exit 1
fi
BUILD_MARKER="$BUILD_DIR/.lsrcr-target"
if [[ -f $BUILD_MARKER && $(<"$BUILD_MARKER") != "$TARGET" ]]; then
    echo "Different build target in $BUILD_DIR; use a clean directory." >&2
    exit 1
fi
echo "$TARGET" > "$BUILD_MARKER"

if [ "$TARGET" = "linux" ]; then
    # Fetch only the component sources. Their own open.mp submodules are for
    # upstream releases; both components must use this checkout's interfaces.
    component() {
        local dir="$BUILD_DIR/$1" tag=$2 commit=$3
        if [[ ! -d $dir/.git ]]; then
            git clone --depth 1 --branch "$tag" "https://gitlab.com/wg1337-omp/$1.git" "$dir"
        fi
        if [[ $(git -C "$dir" rev-parse HEAD) != "$commit" || -n $(git -C "$dir" status --porcelain) ]]; then
            echo "Expected clean $1 $tag ($commit) in $dir" >&2
            exit 1
        fi
    }
    component omp-gta-loader v1.1.0 2454766afbcaf091ad2baa3f1392e43cc0333d18
    component omp-npc-physics v1.0.0 1b52704ed3d526fda726cc1cdd51766655990c97

    SUDO=""
    if [[ $HOST == linux ]]; then
        # Rootless Docker maps container root to the calling user.
        security=$(docker info --format '{{json .SecurityOptions}}' 2>/dev/null) || SUDO=sudo
    fi
    if [ "$REBUILD" = "1" ] || ! $SUDO docker image inspect "$DOCKER_IMAGE" > /dev/null 2>&1; then
        echo "Building Docker image '$DOCKER_IMAGE'..."
        $SUDO docker build -t "$DOCKER_IMAGE" "$DOCKER_DIR"
    fi

    args=()
    mkdir -p build  # mount point inside the read-only checkout
    if [[ $HOST == linux ]]; then
        if [[ $security == *rootless* ]]; then
            args+=(--user 0:0)
        else
            # Cached Ubuntu images keep Conan under the image user's home.
            args+=(--user "$(id -u):$(id -g)" --group-add 1000)
        fi
    else
        export MSYS_NO_PATHCONV=1
    fi
    if [[ -n $JOBS ]]; then args+=(--cpus "$JOBS" -e "BUILD_JOBS=$JOBS"); fi
    if [[ -n $MEMORY ]]; then args+=(--memory "$MEMORY" --memory-swap "$MEMORY"); fi

    $SUDO docker run \
        --rm \
        "${args[@]}" \
        -w /code \
        -v "$PWD:/code:ro" \
        -v "$BUILD_DIR:/code/build" \
        -e HOME=/code/build \
        -e CONFIG=$CONFIG \
        -e TARGET_BUILD_ARCH=x86 \
        -e BUILD_SHARED=0 \
        -e BUILD_SERVER=1 \
        -e BUILD_TOOLS=0 \
        -e OMP_BUILD_VERSION=$OMP_BUILD_VERSION \
        -e OMP_BUILD_COMMIT=$OMP_BUILD_COMMIT \
        "$DOCKER_IMAGE" sh "/code/$DOCKER_DIR/lsrcr-build.sh"

elif [ "$TARGET" = "win32" ]; then
    # Upstream cmake-conan requires Conan 2 — same as CI and the Linux Docker image
    pip install -q "conan>=2"

    # Git Bash exports ORIGINAL_PATH; the MSYS2 login shell Conan uses for autotools
    # recipes (ICU) rebuilds PATH from it, dropping the MSVC paths vcvars just added
    # ("cl: command not found" / configure error 77).
    unset ORIGINAL_PATH

    cd build/

    cmake \
        -DCMAKE_BUILD_TYPE=$CONFIG \
        -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DOMP_BUILD_VERSION=$OMP_BUILD_VERSION \
        -DOMP_BUILD_COMMIT=$OMP_BUILD_COMMIT \
        -DBUILD_SERVER=1 \
        -DBUILD_TOOLS=0 \
        -A Win32 \
        -T "ClangCL" \
        ..

    cmake --build . --config $CONFIG
fi
