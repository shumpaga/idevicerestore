#!/bin/bash
set -e
cd "$(dirname "$0")/.."

# Extra arguments are passed on to "docker build", for example
#   ./build.sh --build-arg LIBPLIST_COMMIT=<full commit id>
DOCKER_BUILDKIT=1 docker build . -f docker/Dockerfile -t idevicerestore-docker --no-cache \
    --build-arg IDEVICERESTORE_VERSION="$(./git-version-gen)" "$@"

echo "You can now use 'run.sh --latest' to run the restore."
