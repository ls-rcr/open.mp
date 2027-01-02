Run `./deploy/status.sh` as the checkout owner with journal access. `unknown`
means the startup message for the current systemd invocation was unavailable.
Checkout is local Git HEAD; build output may be older.

Build as the owner of an admin-controlled checkout. The Linux script fetches
GTALoader 1.1.0 and NPCPhysics 1.0.0 from GitLab, verifies the pinned commits,
and builds them against this fork in the server's Docker image. The `samp`
account needs read/traverse access to the scripts and build output.

To keep build output and Conan's cache on `/home`, create a dedicated directory
once, then build as the checkout owner:

```sh
git submodule update --init --recursive
sudo install -d -o "$(id -un)" -g samp -m 2750 /home/lsrcr-build-171
./lsrcr-build-server.sh --linux --build-dir /home/lsrcr-build-171 --jobs 3 --memory 8g
sudo -u samp OMP_BUILD_DIR=/home/lsrcr-build-171 ./deploy/install.sh beta --check
```

`--check` works while the servers are running. It checks file availability,
target directory permissions and x86 ELF format. Verify the build separately
on an isolated server. Confirm the gamemode handles both `NPC_Create` failure
codes (65535 and -1) before switching to 1.7.1.

During maintenance, pause automated deployments and stop the target manually.
For `beta` both `samp-test` and `samp-test-beta2` must be inactive. For `main`
stop `samp-main`. Keep starts blocked until the command finishes.

```sh
sudo -u samp OMP_BUILD_DIR=/home/lsrcr-build-171 ./deploy/install.sh beta
# If needed, with both services stopped again:
sudo -u samp -- ./deploy/rollback.sh beta
```

Use `main` instead of `beta` for production after beta validation. Neither
script controls services. They check systemd and visible processes, serialize
deployments, and move the executable aside during the component swap.

Each operation saves one previous runtime in `.omp-backup` under the server
directory. This includes GTALoader and NPCPhysics. Other custom components,
configuration, gamemode and GTA data carry forward. The staged
files belong to `samp`; old directories owned by others are retained as
`.omp-retired-*`. If interrupted by power loss or SIGKILL, inspect `.omp-stage.*`
and `.omp-old-components` before starting the server.
