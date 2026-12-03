#!/bin/zsh
set -euo pipefail

if ! docker info >/dev/null 2>&1; then
  echo "Error: Docker daemon is not running." >&2
  exit 1
fi

# 1. Initialize the ARM emulator only if not already registered
if [[ ! -f /proc/sys/fs/binfmt_misc/qemu-aarch64 ]]; then
  docker run --rm --privileged docker/binfmt:820fdd95a9972a5308930a2bdfb8573dd4447ad3 >/dev/null
fi

# 2. Start existing container or create a new one (without mounting /etc/shadow)
if docker ps -a --format '{{.Names}}' | grep -Eq "^training-test$"; then
  echo "Starting existing 'training-test' container..."
  docker start training-test >/dev/null
else
  echo "Creating new 'training-test' container..."
  docker run -dit -u 1000:1000 \
    -v /home:/home \
    -v /etc/group:/etc/group:ro \
    -v /etc/passwd:/etc/passwd:ro \
    --name training-test training:latest /bin/bash >/dev/null
fi

# 3. Drop into the shell
exec docker exec -it training-test /bin/bash
