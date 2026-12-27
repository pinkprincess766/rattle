# Rattle on ARM64 macOS

This note is for the `pinkprincess766/rattle` fork. Upstream still targets x86-64 Linux with no glibc. The supported native slice on Apple Silicon is host tooling plus AnTT stage 0. A self-hosted `rattle` binary that emits Mach-O is not in this slice.

CI numbers below are from GitHub Actions logs on commit `3df66f930`.

## What works

| Piece | Status |
|---|---|
| `antt` builds and runs natively on ARM64 macOS | Already true after PR #1 (Mach-O `LC_UUID` cache). This change keeps that path. |
| Host helpers (`rattle/bootstrap/host.sh`) | Detect Darwin, prefer Homebrew GNU tools, report CPU and memory without `/proc`. |
| Native `antt` build from `bootstrap.sh` on Darwin | Builds the host binary. The Linux musl target is unchanged. |
| Stage 0 (`reference/stage0/stage0.sh`) | AnTT, running natively, can compile a core-only program. The output is still x86-64 Linux ELF. |
| `rattle/bootstrap/macos.sh` | Builds host `antt` if needed, then runs that stage 0 program. |

## What does not work

| Piece | Why |
|---|---|
| Self-hosted `rattle` on ARM64 macOS | Stage 1 writes an x86-64 Linux executable. Stages 2–5 have to run it. `bootstrap.sh` stops after stage 1 on Darwin. |
| Native Mach-O / AArch64 codegen | The bootstrap backend (`bootstrap/backend`, `X64.antt`, ELF `Linker/Header.antt`) and the self-hosted backend emit x86-64 and ELF. |
| Language target `aarch64-apple-darwin` | `BuildTarget` has only `X64Linux` (`x86_64-linux`). The driver hard-codes `TARGET = BuildTarget::X64Linux`. |
| Darwin syscalls, 16 KiB pages, `libSystem` | Runtime listings call Linux (`RattleLinux.SystemCalls`, futex, `clone`, ELF loader). Apple Silicon uses 16 KiB pages; the x86-64 target record uses 4096. |
| Verified backend theorem on ARM64 | Proofs are against the x86-64 processor model and Linux userland in `x86-model/`. |
| `std` I/O programs on Darwin | `library/std/src/os/linux.rt` is Linux system calls. |
| Full `./bootstrap.sh` | Needs to execute the stage 1 compiler. |
| Bazel tests of Rattle programs | They need `build/rattle`. |

## How the tree is tied to x86-64 Linux

**Codegen.** Almost every compiler crate starts with `#![targets("x86_64-linux")]`. The bootstrap assembler is x86-64 (`bootstrap/backend/src/X64.antt`). The linker writes ELF (`0x7f ELF`, `e_machine` 62).

**Syscalls and runtime.** `bootstrap/backend/src/Runtime.antt` installs Linux start, map, wait, wake and spawn listings. `library/os` uses futex-style wait/wake. `library/std` names Linux calls (`read`, `write`, `openat`, …).

**ELF and musl.** `bootstrap/steps.sh` builds AnTT for `x86_64-unknown-linux-musl` on Linux and links with `rust-lld`. `bootstrap/for-musl.sh` forces that target. Darwin skips musl and builds host AnTT.

**Inline asm.** The verified backend's theorem is about x86 `syscall`. `rattle/bootstrap/image/memory.rs` uses empty `asm!` for the AnTT image linked into `rattle`. AVX-512 appears in `rattle/examples/zlib/benchmark/build.sh`. AnTT uses SHA-NI only with a runtime fallback.

**Bootstrap scripts.** They need Bash 4.4+, GNU `find -printf`, `sha256sum`, `od -w`, `xargs -a`, `nproc`, and on Linux `/proc/meminfo`. macOS `/bin/bash` is 3.2, so the stage 0 scripts use `#!/usr/bin/env bash` and Homebrew Bash.

**CI.** `.github/workflows/macos-antt-ci.yml` covers AnTT only. `.github/workflows/macos-rattle-ci.yml` covers this Rattle slice.

## How to build the supported slice

On Apple Silicon:

```sh
brew install bash coreutils findutils gnu-sed gawk grep
# Put Homebrew GNU tools and Bash first on PATH, as the CI workflow does.
(cd antt && cargo build --release -p antt)
(cd rattle && ./bootstrap/macos.sh)
```

`macos.sh` writes `rattle/build/macos-stage0/core_exit`. On Darwin that file is x86-64 Linux ELF and must not be executed as a native program. On x86-64 Linux the same script runs it and expects exit status 42.

## CI results

Source: workflow `macOS rattle CI`, pull-request run [52146497187](https://github.com/pinkprincess766/rattle/actions/runs/52146497187), job [macos-15](https://github.com/pinkprincess766/rattle/actions/runs/52146497187/job/161247264411), commit `3df66f930`. A second macos-15 run on the same commit (push event [52146484719](https://github.com/pinkprincess766/rattle/actions/runs/52146484719)) produced the same `core_exit` SHA-256.

| Job | Runner | Result | Measured |
|---|---|---|---|
| Linux host helpers | ubuntu-24.04 | success | Bash 5.2.21; `os=Linux arch=x86_64 nproc=4 mem_kib=15297128 jobs=3`; script `bash -n` passed. Job 17:39:36–17:39:50 UTC. |
| macOS ARM64 rattle slice | macos-15 (`macos-15-arm64`) | success | See the host and stage 0 numbers below. Job 17:49:39–18:42:46 UTC. |
| macOS ARM64 rattle slice | macos-14 | cancelled | Cancelled immediately with `runner_id` 0 and no steps. Same as PR #1. The workflow now requires macos-15 only. |

### macos-15 host

From the job log:

- `Darwin Kernel Version 24.6.0`, `RELEASE_ARM64_VMAPPLE`, `arm64`
- macOS 15.8.3 (`24H241`)
- `hw.ncpu` = 3
- `hw.memsize` = 7516192768
- `Apple M1 (Virtual)`
- After Homebrew: `GNU bash, version 5.3.20(1)-release (aarch64-apple-darwin24.6.0)`
- `os=Darwin arch=arm64 nproc=3 mem_kib=3392576 jobs=1`

### Native `antt`

- `cargo build --release -p antt` finished in 22m 20s (`Finished release profile [optimized] target(s) in 22m 20s`)
- `file`: `Mach-O 64-bit executable arm64`
- `antt --help` exited 0

### Stage 0 of `core` + `core_exit`

`JOBS=1 JOB_MEMORY=4`. Native `antt` ran the reference front end and the x86-64 bootstrap backend.

| Measurement | Value |
|---|---|
| `stage0_seconds` | 1726 (PR run); 1609 (push run) |
| syntax batches | 61 |
| MIR batches | 543 |
| survey | 490 items, then 1 |
| uncompiled functions | 0 |
| code pieces | 13 |
| output | `rattle/build/macos-stage0/core_exit` |
| `file` | `ELF 64-bit LSB shared object, x86-64, version 1 (SYSV), dynamically linked, stripped` |
| `stage0_bytes` | 106496 |
| SHA-256 | `11a5c92597991da41d79c050b7b521874bfd3d8ccb81ef6be6f7b467e9c1374e` |
| ELF magic / `e_machine` | `7f454c46` / `3e00` |
| native run on Darwin | `native_run=refused` |

The skipped-item notes in the log are the reference front end's usual refusals inside `core`. Stage 0 still linked the program.

Commit `b0b379615` queued four macos-15 jobs (push and pull request, both workflows). All four were cancelled after about 15 minutes with `runner_id` 0 and no steps. The rattle slice now runs in the same macos-15 job as `macOS antt CI`, so one runner does both.

## Roadmap

1. Recognize `aarch64-apple-darwin` in `BuildTarget` without claiming a backend.
2. AnTT stage 0 backend that emits AArch64 and Mach-O, with a Darwin runtime (`libSystem` or Darwin syscalls) and 16 KiB pages.
3. Self-hosted compiler backend for the same target, still unproved until an ARM64 model exists.
4. Port `std` off Linux system calls, or add a Darwin `os` layer.
5. Proofs: either a new processor model or an explicit "tested, not proved" boundary.
6. Self-host stages 2–5 on Darwin, including the AnTT image (`libantt` / dylib) without musl.

## Third-party port

[xymoxy/rattle](https://github.com/xymoxy/rattle) describes a self-hosted ARM64 macOS backend. This change does not copy that tree. Their public `macOS port` workflow downloads a prebuilt compiler release rather than bootstrapping from AnTT in CI, and later runs of that workflow have failed or been cancelled. Treat those claims as unverified here.
