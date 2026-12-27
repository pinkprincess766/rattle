#!/usr/bin/env bash
# Copyright 2026 Anthropic PBC
# SPDX-License-Identifier: Apache-2.0

# Native ARM64 macOS slice: build antt for this host, then compile a core-only
# program with stage 0. The compiler itself is still an x86-64 Linux binary.

set -euo pipefail
here=$(dirname "$(realpath "$0")")
cd "$here/.."
source bootstrap/host.sh
require_gnu_tools

echo "host: $(host_os) $(host_arch) nproc=$(host_nproc) mem_kib=$(host_mem_available_kib)"
if is_darwin && [ "$(host_arch)" != arm64 ]; then
  echo "error: this path is for Apple Silicon (arm64), not $(host_arch)" >&2
  exit 1
fi

if [ ! -x ../antt/target/release/antt ]; then
  echo "Building antt for the host"
  (cd ../antt && cargo build --release -p antt)
fi
describe_file ../antt/target/release/antt
if is_darwin; then
  describe_file ../antt/target/release/antt | grep -E 'Mach-O|arm64' ||
    { echo "error: antt is not a native Mach-O binary" >&2; exit 1; }
fi

ANTT=$PWD/../antt/target/release/antt bootstrap/macos-stage0.sh
