# Rattle on ARM64 macOS

This note is for the `pinkprincess766/rattle` fork. Upstream still targets x86-64 Linux with no glibc. The supported native slice on Apple Silicon is host tooling plus AnTT stage 0. A self-hosted `rattle` binary that emits Mach-O is not in this slice.

CI numbers below are from GitHub Actions logs. The combined macos-15 job is commit `7183509ea`.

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

**CI.** `.github/workflows/macos-antt-ci.yml` runs the existing antt checks and then this Rattle slice on one macos-15 job. `.github/workflows/macos-rattle-ci.yml` runs the Linux host-helper check.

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

Primary source: combined macos-15 job on commit `7183509ea`, push run [52156369266](https://github.com/pinkprincess766/rattle/actions/runs/52156369266), job [161278884166](https://github.com/pinkprincess766/rattle/actions/runs/52156369266/job/161278884166). The matching pull-request job [161278906319](https://github.com/pinkprincess766/rattle/actions/runs/52156377123/job/161278906319) was cancelled after about 15 minutes with `runner_id` 0 while the push job held the runner. Feature-branch pushes no longer start a second macos-15 job. A later pull-request job on `f27712f8d` ([52168059933](https://github.com/pinkprincess766/rattle/actions/runs/52168059933)) was also cancelled after 15m 1s: GitHub reported that the hosted macOS arm64 runner was not acquired, and that macOS arm64 jobs may queue longer under capacity constraints. The same cancel happened on `a652db17c` ([52169982825](https://github.com/pinkprincess766/rattle/actions/runs/52169982825)). The workflow now asks for `macos-26`, the current ARM64 macOS image.

| Job | Runner | Result | Measured |
|---|---|---|---|
| Linux host helpers | ubuntu-24.04 | success | On `3df66f930`: Bash 5.2.21; `os=Linux arch=x86_64 nproc=4 mem_kib=15297128 jobs=3`; `bash -n` passed. |
| Combined macos-15 job | macos-15 | success | Job 19:10:43–20:36:06 UTC on `7183509ea`. Details below. |
| macos-14 | macos-14 | cancelled | Immediate cancel, `runner_id` 0. Same as PR #1. |

### Combined macos-15 job (`7183509ea`)

Host:

- `Darwin Kernel Version 24.6.0`, `RELEASE_ARM64_VMAPPLE`, `arm64`
- macOS 15.8.3 (`24H241`)
- `hw.ncpu` = 3
- `hw.memsize` = 7516192768
- `Apple M1 (Virtual)`
- `os=Darwin arch=arm64 nproc=3 mem_kib=4369632 jobs=1`

Existing antt checks:

- debug `cargo build -p antt -p antt-core`: `Finished dev profile ... in 9m 13s`
- build-id tests: `2 passed`, then `1 passed` (`a_macho_uuid_is_read_as_the_build_id`)
- `fixture_gate`: `11 passed; 0 failed; ... finished in 76.96s`
- second `antt check`: `second run used the cache`

Release `antt` for stage 0:

- `Finished release profile [optimized] target(s) in 23m 52s`
- `Mach-O 64-bit executable arm64`

Stage 0 of `core` + `core_exit` (`JOBS=1 JOB_MEMORY=4`):

| Measurement | Value |
|---|---|
| `stage0_seconds` | 1781 |
| survey | 490 items, then 1 |
| uncompiled functions | 0 |
| code pieces | 13 |
| `file` | `ELF 64-bit LSB shared object, x86-64, version 1 (SYSV), dynamically linked, stripped` |
| `stage0_bytes` | 106496 |
| SHA-256 | `11a5c92597991da41d79c050b7b521874bfd3d8ccb81ef6be6f7b467e9c1374e` |
| ELF magic / `e_machine` | `7f454c46` / `3e00` |
| native run on Darwin | `native_run=refused` |

Earlier macos-15 runs on `3df66f930` produced the same SHA-256 in 1726 s and 1609 s. The skipped-item notes in the log are the reference front end's usual refusals inside `core`. Stage 0 still linked the program.

## Roadmap

1. Recognize `aarch64-apple-darwin` in `BuildTarget` without claiming a backend.
2. AnTT stage 0 backend that emits AArch64 and Mach-O, with a Darwin runtime (`libSystem` or Darwin syscalls) and 16 KiB pages.
3. Self-hosted compiler backend for the same target, still unproved until an ARM64 model exists.
4. Port `std` off Linux system calls, or add a Darwin `os` layer.
5. Proofs: either a new processor model or an explicit "tested, not proved" boundary.
6. Self-host stages 2–5 on Darwin, including the AnTT image (`libantt` / dylib) without musl.

## Third-party port

[xymoxy/rattle](https://github.com/xymoxy/rattle) describes a self-hosted ARM64 macOS backend. This change does not copy that tree. Their public `macOS port` workflow downloads a prebuilt compiler release rather than bootstrapping from AnTT in CI, and later runs of that workflow have failed or been cancelled. Treat those claims as unverified here.
