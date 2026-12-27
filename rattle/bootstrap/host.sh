# Copyright 2026 Anthropic PBC
# SPDX-License-Identifier: Apache-2.0

# Host helpers for bootstrap and stage 0. Linux keeps the GNU tools already on PATH.
# Darwin puts Homebrew's GNU tools first, then reports processors and free memory
# without /proc.

# brew_prefix: Homebrew's root on Apple Silicon, then Intel, if either is there.
brew_prefix() {
  if [ -x /opt/homebrew/bin/brew ]; then
    echo /opt/homebrew
  elif [ -x /usr/local/bin/brew ]; then
    echo /usr/local
  fi
}

# prepend_dir DIR: puts DIR first on PATH when it exists.
prepend_dir() {
  [ -d "$1" ] || return 0
  case ":$PATH:" in
    *":$1:"*) ;;
    *) PATH="$1:$PATH" ;;
  esac
}

# use_gnu_tools: on Darwin, prefer Homebrew GNU coreutils, findutils, sed, awk and grep.
use_gnu_tools() {
  local prefix
  prefix=$(brew_prefix) || true
  [ -n "${prefix:-}" ] || return 0
  prepend_dir "$prefix/opt/grep/libexec/gnubin"
  prepend_dir "$prefix/opt/gawk/libexec/gnubin"
  prepend_dir "$prefix/opt/gnu-sed/libexec/gnubin"
  prepend_dir "$prefix/opt/findutils/libexec/gnubin"
  prepend_dir "$prefix/opt/coreutils/libexec/gnubin"
  prepend_dir "$prefix/opt/bash/bin"
  prepend_dir "$prefix/bin"
  export PATH
}

# host_os: Linux or Darwin, from uname.
host_os() {
  uname -s
}

# host_arch: the machine architecture, from uname.
host_arch() {
  uname -m
}

# is_darwin: true on macOS.
is_darwin() {
  [ "$(host_os)" = Darwin ]
}

# bash_is_recent: Bash 4.4 or later, which the bootstrap scripts need.
bash_is_recent() {
  [ "${BASH_VERSINFO[0]}" -gt 4 ] ||
    { [ "${BASH_VERSINFO[0]}" -eq 4 ] && [ "${BASH_VERSINFO[1]}" -ge 4 ]; }
}

# require_gnu_tools: fails with the missing names. Darwin needs Homebrew's GNU tools.
require_gnu_tools() {
  local missing=() tool
  bash_is_recent || missing+=("bash>=4.4")
  for tool in sha256sum nproc realpath od find xargs sed awk grep install diff split paste comm basenc; do
    command -v "$tool" > /dev/null || missing+=("$tool")
  done
  find --version > /dev/null 2>&1 || missing+=("gnu-find")
  od --version > /dev/null 2>&1 || missing+=("gnu-od")
  sed --version > /dev/null 2>&1 || missing+=("gnu-sed")
  if [ "${#missing[@]}" -gt 0 ]; then
    echo "error: this host lacks ${missing[*]}" >&2
    if is_darwin; then
      echo "On macOS install Homebrew packages: bash coreutils findutils gnu-sed gawk grep" >&2
    fi
    exit 1
  fi
}

# host_nproc: processors the bootstrap may use.
host_nproc() {
  if command -v nproc > /dev/null; then
    nproc
  elif is_darwin; then
    sysctl -n hw.ncpu
  else
    echo 1
  fi
}

# host_mem_available_kib: free memory in KiB. Linux reads /proc/meminfo. Darwin uses vm_stat.
host_mem_available_kib() {
  if [ -r /proc/meminfo ]; then
    awk '/^MemAvailable/ { print $2; found = 1 } END { if (!found) print 0 }' /proc/meminfo
  elif is_darwin; then
    local pagesize free inactive speculative
    pagesize=$(pagesize)
    free=$(vm_stat | awk '/Pages free/ { gsub(/\./, "", $3); print $3 }')
    inactive=$(vm_stat | awk '/Pages inactive/ { gsub(/\./, "", $3); print $3 }')
    speculative=$(vm_stat | awk '/Pages speculative/ { gsub(/\./, "", $3); print $3 }')
    echo $(( (free + inactive + speculative) * pagesize / 1024 ))
  else
    echo 0
  fi
}

# host_jobs: how many 4 GiB AnTT jobs fit, and at most one per processor.
host_jobs() {
  local fit n
  fit=$(awk -v kib="$(host_mem_available_kib)" 'BEGIN { print (kib < 4.3e6 ? 1 : int(kib / 4.3e6)) }')
  n=$(host_nproc)
  echo $((fit < n ? fit : n))
}

# host_sha256 FILE: the SHA-256 of a file, as hex.
host_sha256() {
  sha256sum "$1" | awk '{ print $1 }'
}

# describe_file FILE: `file` output, or a fallback.
describe_file() {
  if command -v file > /dev/null; then
    file "$1"
  else
    ls -l "$1"
  fi
}

use_gnu_tools
