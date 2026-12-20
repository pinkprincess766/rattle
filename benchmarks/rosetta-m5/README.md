# Rosetta 2 `antt` benchmark (Apple Silicon M5)

This directory is a self-contained harness and empirical report for building and running `antt` under Rosetta 2: `linux/amd64` Docker on Apple Silicon. It does not join the Cargo workspace in `antt/` and is outside the sparse checkout used by `.github/workflows/macos-antt-ci.yml`.

The live run recorded here was on **2026-12-20, 20:58–21:38 UTC+7**.

## Reproduce

On Apple Silicon with Docker or OrbStack, from this directory:

```sh
docker run --rm --platform=linux/amd64 --memory=8g -v "$(pwd):/work" ubuntu:24.04 bash /work/docker_bench.sh
```

`docker_bench.sh` installs packages and rustup inside the container, clones `https://github.com/anthropics/rattle.git` at depth 1, then:

1. Records `uname -m`, `nproc`, `/proc/cpuinfo`, and `__builtin_cpu_supports` for `avx2`, `avx512f`, and `sse4.2`.
2. Cold-builds `cargo build -p antt -p antt-core` from `/src/antt` with `CARGO_TARGET_DIR=/tmp/target`.
3. Runs `/tmp/target/debug/antt check Lib.antt` in `examples/demo/`.
4. If the build succeeded, runs `cargo test -p antt --test fixture_gate` with a 1800 s timeout.
5. Counts `zmm` instructions in the built `antt` binary with `objdump -d`.

Logs are written under `results/` in this directory (`docker_rosetta.log`, `fixture_gate.log`). The clone is always of `anthropics/rattle` `HEAD` at run time. The numbers below are for the commit named in the next section.

The demo project is `examples/demo/Lib.antt` with `examples/demo/antt-project.json`.

## Host and toolchain

| Item | Value |
|---|---|
| Host | Apple Silicon M5, 16 GB RAM, 10 cores |
| Container runtime | OrbStack Docker |
| Container | `--platform=linux/amd64 --memory=8g`, image `ubuntu:24.04` |
| Measured commit | `anthropics/rattle` `HEAD` `3237c1496bb7566637d2bacf51c67d8c984d4e56` |
| Toolchain | `nightly-2026-08-15` (`rustc 1.100.1`, `LLVM 23.1.5`) |

CPU as seen under Rosetta 2:

| Probe | Result |
|---|---|
| `uname -m` | `x86_64` |
| `nproc` | `10` |
| `/proc/cpuinfo` model | `VirtualApple @ 2.50GHz` |
| `/proc/cpuinfo` flags present | `sse4_1`, `sse4_2`, `aes`, `fma`, `bmi1` |
| `/proc/cpuinfo` flags absent | `avx2`, `avx512f`, `sha_ni` |
| `__builtin_cpu_supports` | `avx2=0`, `avx512f=0`, `sse4.2=256` (supported) |

## Measured results

All figures below are from that live run. Wall times are `/usr/bin/time -v` elapsed (`real`). RSS is maximum resident set size of the timed process. Cgroup `memory.peak` is the container-wide peak.

### Cold debug build: `cargo build -p antt -p antt-core`

Elapsed time includes downloading `nightly-2026-08-15`.

| Metric | Value |
|---|---|
| Exit | `0` |
| `real` | `23:09.80` |
| `user` | `7924.48 s` |
| `sys` | `147.60 s` |
| CPU | `580%` |
| Max process RSS | `6,249,676 KB` (~6.0 GiB) |
| Cgroup `memory.peak` before build | `1,178,673,152 B` (~1.10 GiB) |
| Cgroup `memory.peak` after build | `7,196,221,440 B` (~6.70 GiB) |

The build stayed within the 8 GiB container limit. There was no OOM kill.

### `antt check Lib.antt`

| Metric | Value |
|---|---|
| Exit | `0` |
| Verdict | `7 declaration(s) admitted, 0 rejected, 0 with holes` |
| `real` | `2.03 s` |
| `user` | `1.96 s` |
| `sys` | `0.10 s` |
| Max RSS | `114,064 KB` |

### `cargo test -p antt --test fixture_gate`

| Metric | Value |
|---|---|
| Exit | `0` |
| Result | `11 passed; 0 failed` |
| `real` | `4:45.30` |
| `user` | `534.45 s` |
| `sys` | `14.00 s` |
| Max RSS | `725,312 KB` |

## ISA, AVX-512, and SHA-NI

`objdump -d` on the built `antt` binary found **0** `zmm` instructions, so that binary did not contain AVX-512 encodings.

In this repository, `avx512` appears in the zlib codec benchmark, which this run did not execute:

- `rattle/examples/zlib/benchmark/build.sh` compiles zlib-rs with `-Ctarget-cpu=native` and the crate feature `avx512`, and compiles Lean-generated C with `-mno-avx512fp16`.
- `rattle/examples/zlib/benchmark/README.md` states that the zlib benchmark needs x86-64 Linux with AVX2.

There is no `.cargo/config.toml` at the repository root or under `antt/`. `antt/bench/measure.sh` comments that “the repo's `.cargo/config.toml` sets `-Ctarget-cpu` for x86-64”; that file is not in the tree, so this harness did not apply any such flag.

SHA-NI is implemented in `antt/crates/antt-appendvec/src/sha_ni.rs`:

- On `x86_64`, `compress` calls `std::arch::is_x86_feature_detected!` for `sha`, `sse2`, `ssse3`, and `sse4.1`. Only if all four are present does it call `by_sha_ni`, which is compiled with `#[target_feature(enable = "sha,sse2,ssse3,sse4.1")]`. Otherwise it returns `false` and leaves `state` unchanged.
- On other architectures, `compress` always returns `false`.
- `antt/crates/antt-bytes/src/lib.rs` imports that function as `sha256_by_the_cpu`. `Sha256::compress_all` in `antt/crates/antt-bytes/src/hash.rs` uses the CPU path when `compress` returns `true`, and otherwise runs the portable compression loop in the same file.
- `antt/crates/antt-elab/build.rs` provides a stub `sha256_by_the_cpu` that always returns `false`, because the build script compiles `hash.rs` without this crate’s dependencies.

The live `/proc/cpuinfo` listing had no `sha_ni`, so on this Rosetta 2 guest the runtime check would take the portable SHA-256 path. SHA-NI instructions can still be present in the binary behind that check; this run did not `objdump` for them.

## Scope and limitations

This report covers only:

- a cold debug build of `antt` and `antt-core`
- `antt check` of `examples/demo/Lib.antt`
- `cargo test -p antt --test fixture_gate`

It does **not** cover a full Rattle bootstrap (`rattle/bootstrap.sh` / building the Rattle compiler from source) or the `rattle/examples/zlib` benchmark.

A later rerun of `docker_bench.sh` clones current `anthropics/rattle` `HEAD`. Compare `git -C /src rev-parse HEAD` in `results/docker_rosetta.log` with `3237c1496bb7566637d2bacf51c67d8c984d4e56` before treating new timings as a repeat of this run. This fork’s `main` may also contain commits that are not in that measured tree.
