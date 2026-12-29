# Native x86-64 Linux baseline

This directory records a native `linux/amd64` run of Rattle's full bootstrap and the start of the zlib benchmark, for comparison with the same commit under Rosetta 2 on an Apple M5.

The measured tree is `3237c1496bb7566637d2bacf51c67d8c984d4e56` (`Initial release`), the commit named by the earlier Rosetta `antt` report. That commit is in this fork's history. The bootstrap and the default zlib build both used that tree.

Numbers below are from live command output on this VM. Nothing here is estimated.

## Host

| Item | Value |
|---|---|
| Date of machine snapshot | Sun Dec 27 05:38:48 PM UTC 2026 |
| Commit | `3237c1496bb7566637d2bacf51c67d8c984d4e56` |
| OS | Ubuntu 24.04.5 LTS |
| Kernel | `Linux cursor 6.12.120+ #1 SMP PREEMPT_DYNAMIC Wed Dec 23 00:59:52 UTC 2026 x86_64` |
| glibc | `glibc 2.39` |
| CPU model | `Intel(R) Xeon(R) Processor` |
| CPU family / model / stepping | 6 / 207 / 2 |
| CPUs | 4 cores, 1 thread per core, 1 socket |
| Hypervisor | KVM |
| `avx2` | yes |
| `avx512f` | yes |
| `sha_ni` | yes |
| Also present | `sse4_1`, `sse4_2`, `aes`, `fma`, `bmi1`, `bmi2` |
| RAM (`MemTotal`) | `16387336 kB` |
| Swap added for this run | 32 GiB file `/swapfile-rattle` |
| Disk | 254G filesystem, 213G available at snapshot |
| Transparent huge pages | `[madvise]` |

`lscpu` flags, verbatim:

```
fpu vme de pse tsc msr pae mce cx8 apic sep mtrr pge mca cmov pat pse36 clflush dts mmx fxsr sse sse2 ss ht syscall nx pdpe1gb rdtscp lm constant_tsc pebs bts rep_good nopl xtopology nonstop_tsc cpuid tsc_known_freq pni pclmulqdq dtes64 ssse3 fma cx16 pcid sse4_1 sse4_2 x2apic movbe popcnt tsc_deadline_timer aes xsave avx f16c rdrand hypervisor lahf_lm abm 3dnowprefetch cpuid_fault ssbd ibrs ibpb stibp ibrs_enhanced fsgsbase tsc_adjust bmi1 avx2 smep bmi2 erms invpcid avx512f avx512dq rdseed adx smap avx512ifma clflushopt clwb avx512cd sha_ni avx512bw avx512vl xsaveopt xsavec xgetbv1 xsaves avx_vnni avx512_bf16 wbnoinvd arat avx512vbmi umip pku ospke avx512_vbmi2 gfni vaes vpclmulqdq avx512_vnni avx512_bitalg avx512_vpopcntdq rdpid bus_lock_detect cldemote movdiri movdir64b fsrm md_clear serialize tsxldtrk amx_bf16 avx512_fp16 amx_tile amx_int8 flush_l1d arch_capabilities
```

The documented bootstrap requirement is 32 GiB of memory. This guest reports about 16 GiB. A 32 GiB swap file was enabled before the timed bootstrap. `/usr/bin/time -v` later reported `Swaps: 0`.

## Toolchain

| Tool | Version from this VM |
|---|---|
| gcc | `gcc (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0` |
| clang | `Ubuntu clang version 18.1.3 (1ubuntu1)` |
| rustup | `rustup 1.29.4 (373310ae7 2026-12-15)` |
| rustc (AnTT pin) | `rustc 1.99.0-nightly (d453bdd8f 2026-08-14)` |
| cargo | `cargo 1.99.0-nightly (eb98b54bc 2026-08-11)` |
| rustup targets | `x86_64-unknown-linux-gnu`, `x86_64-unknown-linux-musl` |
| bash | `GNU bash, version 5.2.21(1)-release (x86_64-pc-linux-gnu)` |
| GNU time | `time (GNU Time) UNKNOWN` |
| coreutils | `9.4-3ubuntu6.3` |
| cmake | `cmake version 3.28.3` |
| make | `GNU Make 4.3` |
| bazel in `rattle/` | `bazel 9.3.1` (from `.bazelversion`) |
| Java | `openjdk version "21.0.13.0.3" 2026-10-24` |

The zlib benchmark then downloaded its own GCC 16.2, Clang 23.1, rustc 1.98.0, Lean, and the other tools listed in `rattle/examples/zlib/benchmark/sources.txt`.

## Full bootstrap

Command, from `rattle/` after the musl target was already installed:

```sh
/usr/bin/time -v ./bootstrap.sh
```

| Metric | Value |
|---|---|
| Start | Sun Dec 27 05:38:55 PM UTC 2026 |
| End | Mon Dec 28 12:12:04 PM UTC 2026 |
| Exit | `0` |
| Wall | `18:33:09` |
| User | `65840.59 s` |
| Sys | `6295.89 s` |
| CPU | `108%` |
| Max RSS | `7645472 kbytes` |
| Swaps | `0` |
| Stage 0 Cargo | `Finished release profile [optimized] target(s) in 21m 29s` |
| Result | `Stages 4 and 5 are equal. The compiler is build/rattle, and no theorem covers it.` |
| `build/rattle` SHA-256 | `f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0` |

Stage 1 printed the documented harmless notes, including `11 functions aren't compiled` and the `not compiled:` list in `bootstrap.log`.

Verbatim `/usr/bin/time -v` output is in `bootstrap.time`. The bootstrap stdout/stderr is in `bootstrap.log`.

## Zlib benchmark, default AVX-512 build

This CPU has `avx512f`, so the default `build.sh` path ran. That script uses `-march=native`, `-Ctarget-cpu=native`, and the zlib-rs feature `avx512`. `rattle-assembly` was built, because `/proc/cpuinfo` has the AVX-512 features that `codecs.js` checks.

Command:

```sh
cd rattle/examples/zlib/benchmark
REPEATS=3 CORES=1 /usr/bin/time -v ./run.sh /tmp/zlib-native
```

`REPEATS=3` is the requested minimum. The README default is 5. The README also says the timings take about 35 hours of one core.

### Builds that finished

| Step | Verbatim result |
|---|---|
| `rattle-lean-zip` driver | `INFO: Elapsed time: 968.151s` / `INFO: Build completed successfully, 131 total actions` |
| `rattle-faster` driver | `INFO: Elapsed time: 116.730s` / `INFO: Build completed successfully, 38 total actions` |
| `rattle-assembly` driver | `INFO: Elapsed time: 99.398s` / `INFO: Build completed successfully, 28 total actions` |
| unpack | `12:51:25 unpack.sh` |
| corpus | `12:54:42 corpus.js` |
| codec build | `12:54:52 build.sh`, later `build.sh.done` |
| official timings start | `13:52:54 measure.js` then `time-batch.js 117 left` |

All 17 programs listed in `/tmp/zlib-native/results/machine.txt` were present, including `rattle-assembly`, `zlib-rs`, and both GCC and Clang builds of the C codecs.

### Timings status

At Tue Dec 29 08:40:40 AM UTC 2026 the official `measure.js` run was still going:

- last log line: `time-batch.js 103 left`
- 14 of 117 `time-batch.js` jobs had finished (`117 left` through `103 left`)
- `results/timings.csv` had 114101 lines, all from repeat 1
- `results/report.md` did not exist yet, because `report.js` runs after `measure.js`
- no median is reported, because fewer than 3 repeats finished

The run was left in place under `tmux` session `zlib-native`. The verbatim log captured so far is `zlib-default.log`.

On this 4-core VM, finished jobs took on the order of 40 to 70 minutes each. At that rate the remaining 103 jobs are many more hours, so a 3-repeat median is not available from this snapshot.

## Zlib benchmark, no AVX-512 and no AVX2

This variant was not run. The default timings were still using the machine, and a second timing run on the same cores would not be comparable. The intended flags, matching the Rosetta 2 M5 ISA of SSE4.2 / AES / FMA / BMI1, are:

- C: `-march=x86-64-v2 -maes -mfma -mbmi` in place of `-march=native`
- Rust: `-Ctarget-cpu=x86-64-v2` in place of `-Ctarget-cpu=native`
- zlib-rs: drop the `avx512` and `vpclmulqdq` features
- `rattle-assembly`: leave out, as `codecs.js` already does when those AVX-512 flags are absent

No build or timing numbers exist for that variant from this run.

## Failures

- Full bootstrap: none. Exit 0.
- Default zlib driver builds, downloads, unpack, corpus, and `build.sh`: none observed. Exit of `run.sh` is not available yet because the process is still running.
- Default zlib 3-repeat timings and median: incomplete, as above.
- No-AVX2/AVX-512 variant: not started.

## Reproduce

```sh
git clone https://github.com/pinkprincess766/rattle.git
cd rattle
git checkout 3237c1496bb7566637d2bacf51c67d8c984d4e56

# record the machine
lscpu
grep -E 'MemTotal|SwapTotal' /proc/meminfo
uname -a
gcc --version | head -1
(cd antt && rustc --version && cargo --version)

# bootstrap prerequisites used here
sudo apt-get update
sudo apt-get install -y time musl-tools
(cd antt && rustup target add x86_64-unknown-linux-musl)

cd rattle
/usr/bin/time -v ./bootstrap.sh

# zlib, default native flags; this CPU has avx512f
# bazelisk as bazel, matching rattle/.bazelversion 9.3.1
cd examples/zlib/benchmark
REPEATS=3 CORES=1 /usr/bin/time -v ./run.sh /tmp/zlib-native
```

`/usr/bin/time` was missing on the stock image and was installed from Ubuntu package `time`.
