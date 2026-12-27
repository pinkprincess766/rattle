#!/usr/bin/env bash
# Copyright 2026 Anthropic PBC
# SPDX-License-Identifier: Apache-2.0

# Compiles a core-only program with AnTT on this host. The bytes are an x86-64 Linux
# ELF, because the bootstrap backend still emits that target. On Darwin those bytes
# cannot run; the script still checks that they are ELF for x86-64.

set -euo pipefail
here=$(dirname "$(realpath "$0")")
cd "$here/.."
source bootstrap/host.sh
require_gnu_tools

antt=${ANTT:-}
if [ -z "$antt" ]; then
  if [ -x ../antt/target/release/antt ]; then
    antt=$PWD/../antt/target/release/antt
  elif [ -x ../antt/target/debug/antt ]; then
    antt=$PWD/../antt/target/debug/antt
  elif command -v antt > /dev/null; then
    antt=$(command -v antt)
  else
    echo "error: build antt first (cargo build --release -p antt in ../antt)" >&2
    exit 1
  fi
fi
export ANTT=$antt

echo "host: $(host_os) $(host_arch)"
echo "antt: $ANTT"
describe_file "$ANTT"
"$ANTT" --help > /dev/null

reference/mounts/generate.sh --check
bootstrap/mounts/generate.sh

work=${WORK:-$PWD/build/macos-stage0}
rm -rf "$work"
mkdir -p "$work"
cat > "$work/crates" << END
core $PWD/library/core/src/lib.rt
app $PWD/tests/programs/core_exit/src/main.rt core
END

JOBS=${JOBS:-$(host_jobs)}
echo "JOBS=$JOBS JOB_MEMORY=${JOB_MEMORY:-4}"
SECONDS=0
WORK=$work/work JOBS=$JOBS reference/stage0/stage0.sh --unproved "$work/crates" "$work/core_exit"
elapsed=$SECONDS

describe_file "$work/core_exit"
host_sha256 "$work/core_exit"
echo "stage0_seconds=$elapsed"
echo "stage0_bytes=$(wc -c < "$work/core_exit")"

magic=$(od -An -tx1 -N4 "$work/core_exit" | tr -d ' \n')
machine=$(od -An -tx1 -j18 -N2 "$work/core_exit" | tr -d ' \n')
echo "elf_magic=$magic elf_machine=$machine"
[ "$magic" = 7f454c46 ] || { echo "error: stage 0 output is not ELF" >&2; exit 1; }
[ "$machine" = 3e00 ] || { echo "error: stage 0 output is not x86-64 ELF (e_machine=$machine)" >&2; exit 1; }

if is_darwin; then
  echo "This ELF is an x86-64 Linux executable. It cannot run on Darwin ARM64."
  if "$work/core_exit" > /dev/null 2>&1; then
    echo "error: the x86-64 Linux ELF ran on this Darwin host" >&2
    exit 1
  else
    echo "native_run=refused"
  fi
else
  got=$("$work/core_exit"; echo $?)
  echo "linux_exit=$got"
  [ "$got" = 42 ] || { echo "error: core_exit returned $got, expected 42" >&2; exit 1; }
fi
