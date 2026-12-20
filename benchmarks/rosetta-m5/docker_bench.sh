#!/usr/bin/env bash
set -u
L=/work/results/docker_rosetta.log; mkdir -p /work/results; : > $L
log(){ echo "[$(date '+%F %T %z')] $*" | tee -a $L; }
log "uname -m: $(uname -m)"; log "nproc: $(nproc)"
log "model: $(grep -m1 'model name' /proc/cpuinfo)"
log "flags: $(grep -m1 '^flags' /proc/cpuinfo)"
log "cpuinfo avx2: $(grep -m1 -ow avx2 /proc/cpuinfo || echo none) avx512f: $(grep -m1 -ow avx512f /proc/cpuinfo || echo none) sha_ni: $(grep -m1 -ow sha_ni /proc/cpuinfo || echo none)"
export DEBIAN_FRONTEND=noninteractive
log "apt start"; apt-get update -y >>$L 2>&1 && apt-get install -y git curl ca-certificates build-essential pkg-config time >>$L 2>&1; log "apt rc=$?"
cat > /tmp/c.c <<'EOF'
#include <stdio.h>
int main(){__builtin_cpu_init();printf("builtin avx2=%d avx512f=%d sse4_2=%d\n",__builtin_cpu_supports("avx2"),__builtin_cpu_supports("avx512f"),__builtin_cpu_supports("sse4.2"));return 0;}
EOF
gcc /tmp/c.c -o /tmp/c && log "$(/tmp/c)"
log "rustup start"; curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal >>$L 2>&1; log "rustup rc=$?"
. $HOME/.cargo/env; log "$(rustc -vV | tr '\n' ' ')"
log "clone start"; git clone --depth 1 https://github.com/anthropics/rattle.git /src >>$L 2>&1; log "clone rc=$? head=$(git -C /src rev-parse HEAD)"
log "grep avx512/target-feature/sha_ni:"; grep -rnIiE 'avx512|target-feature|target_feature|sha_ni|target-cpu' /src --include='*.rs' --include='*.toml' --include='*.sh' --include='*.bzl' --include='*.json' 2>/dev/null | grep -v '^/src/.git' | head -40 >>$L; log "grep match count: $(grep -rlIiE 'avx512|target-feature|target_feature|sha_ni|target-cpu' /src 2>/dev/null | grep -v '/.git/' | wc -l)"
ls /src/.cargo/config* /src/antt/.cargo/config* 2>/dev/null | tee -a $L
log "mem.peak before build: $(cat /sys/fs/cgroup/memory.peak 2>/dev/null || echo na)"
cd /src/antt; export CARGO_TARGET_DIR=/tmp/target
log "BUILD start"; /usr/bin/time -v -o /tmp/build.time cargo build -p antt -p antt-core >>$L 2>&1; rc=$?
log "BUILD rc=$rc"; grep -E 'Elapsed|User time|System time|Maximum resident|Percent of CPU' /tmp/build.time | tee -a $L
log "mem.peak after build: $(cat /sys/fs/cgroup/memory.peak 2>/dev/null || echo na)"
B=/tmp/target/debug/antt; ls -la $B | tee -a $L
log "antt --help: $($B --help 2>&1 | head -3 | tr '\n' ' ')"
cd /work/examples/demo; log "CHECK start"; /usr/bin/time -v -o /tmp/check.time $B check Lib.antt >>$L 2>&1; log "CHECK rc=$?"; grep -E 'Elapsed|User time|System time|Maximum resident' /tmp/check.time | tee -a $L
if [ $rc -eq 0 ]; then cd /src/antt; log "TEST start"; timeout 1800 /usr/bin/time -v -o /tmp/test.time cargo test -p antt --test fixture_gate >>/work/results/fixture_gate.log 2>&1; log "TEST rc=$?"; tail -5 /work/results/fixture_gate.log | tee -a $L; grep -E 'Elapsed|User time|System time|Maximum resident' /tmp/test.time | tee -a $L; fi
log "mem.peak final: $(cat /sys/fs/cgroup/memory.peak 2>/dev/null || echo na)"
log "objdump zmm count in antt: $(objdump -d $B 2>/dev/null | grep -c zmm)"
log DONE
