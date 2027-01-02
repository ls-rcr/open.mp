Run `./deploy/status.sh` as the checkout owner with journal access. `unknown`
means the startup message for the current systemd invocation was unavailable.
Checkout is local Git HEAD; build output may be older.

Build with `bash lsrcr-build-server.sh --linux` from an admin-controlled checkout.
Use a clean build and verify it before maintenance. The `samp` account needs
read/traverse access to the scripts and `build/Output/RelWithDebInfo/Server/`.

To keep build output and Conan's cache on `/home`, create a dedicated directory
once, then build as the checkout owner:

```sh
sudo install -d -o "$(id -un)" -g samp -m 2750 /home/lsrcr-build
./lsrcr-build-server.sh --linux --build-dir /home/lsrcr-build --jobs 3 --memory 8g
```

For this layout use `sudo -u samp OMP_BUILD_DIR=/home/lsrcr-build ./deploy/install.sh beta`
in place of the default install command below. Rollback always uses the local backup.

During maintenance, pause automated deployments and stop the target manually.
For `beta` both `samp-test` and `samp-test-beta2` must be inactive. For `main`
stop `samp-main`. Keep starts blocked until the command finishes.

```sh
sudo -u samp -- ./deploy/install.sh beta
# If needed, with both services stopped again:
sudo -u samp -- ./deploy/rollback.sh beta
```

Use `main` instead of `beta` for production after beta validation. Neither
script controls services. They check systemd and visible processes, serialize
deployments, and move the executable aside during the component swap.

Each operation saves one previous runtime in `.omp-backup` under the server
directory. Custom components and configuration carry forward. The staged
files belong to `samp`; old directories owned by others are retained as
`.omp-retired-*`. If interrupted by power loss or SIGKILL, inspect `.omp-stage.*`
and `.omp-old-components` before starting the server.
