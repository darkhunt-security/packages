#!/usr/bin/env bash
# Can a server install and update from the repositories? Tries it on real systems, in Docker.
# Usage: scripts/check.sh <folder with the site>   before it is published, without the internet
#        scripts/check.sh https://packages.darkhunt.ai   as users do it
set -euo pipefail
WHAT=${1:?folder or address}; shift
cd "$(dirname "$0")/.."
[ $# -gt 0 ] || set -- ubuntu:24.04 ubuntu:22.04 debian:12-slim opensuse/leap:15.6 rockylinux:9
LIST=${LIST:-versions}
new=$(sed -n 1p "$LIST") old=$(sed -n 2p "$LIST")
W=$(mktemp -d /tmp/pkc.XXXXXX) N=pkc-$$
# shellcheck disable=SC2329 # the trap calls it
end() { docker rm -f "$N" >/dev/null 2>&1 || true; docker network rm "$N" >/dev/null 2>&1 || true; rm -rf "$W"; }
trap end EXIT
case "$WHAT" in
  https://*) base=$WHAT; options=() ;;
  *) base=http://site:8000
     docker network create --internal "$N" >/dev/null
     docker run -d --name "$N" --network "$N" --network-alias site -v "$(cd "$WHAT" && pwd):/site:ro" busybox:1.37 httpd -f -p 8000 -h /site >/dev/null
     options=(--network "$N" -v "$(cd "$WHAT" && pwd):/site:ro") ;;
esac

cat > "$W/inside.sh" <<'EOS'
set -eu
base=$1 new=$2 old=$3
wrong() { echo "WRONG  $1"; exit 1; }
get() { if [ -d /site ]; then cp "/site/$1" "$2"; else curl -fsSL --retry 3 -o "$2" "$base/$1"; fi; }
has() { [ "$(darkhunt-inspect version)" = "darkhunt-inspect $1" ] || wrong "it is $(darkhunt-inspect version), not $1"; }
if command -v apt-get >/dev/null; then
  export DEBIAN_FRONTEND=noninteractive
  if [ -d /site ]; then rm -rf /etc/apt/sources.list /etc/apt/sources.list.d/*; else apt-get update -qq; apt-get install -qq -y curl ca-certificates >/dev/null; fi
  mkdir -p /etc/apt/keyrings
  echo "deb [signed-by=/etc/apt/keyrings/darkhunt.asc] $base/apt stable main" > /etc/apt/sources.list.d/darkhunt.list
  if apt-get update -o APT::Update::Error-Mode=any 2>/dev/null; then wrong "accepted without the key"; fi
  get key.asc /etc/apt/keyrings/darkhunt.asc
  apt-get update -o APT::Update::Error-Mode=any 2>&1 | tee /tmp/log
  if grep -E '^(W|E):' /tmp/log; then wrong "a warning"; fi
  if [ -n "$old" ]; then apt-get install -y "darkhunt-inspect=$old-1"; has "$old"; apt-get upgrade -y; else apt-get install -y darkhunt-inspect; fi
  has "$new"
  apt-get purge -y darkhunt-inspect
elif command -v zypper >/dev/null; then
  if [ -d /site ]; then zypper --quiet modifyrepo --disable --all; fi
  get rpm/darkhunt.repo /tmp/darkhunt.repo; sed -i "s|https://packages.darkhunt.ai|$base|" /tmp/darkhunt.repo
  zypper --non-interactive addrepo /tmp/darkhunt.repo
  if zypper --non-interactive refresh darkhunt; then wrong "accepted without the key"; fi
  get key.asc /tmp/key.asc; rpm --import /tmp/key.asc
  zypper --non-interactive refresh darkhunt
  if [ -n "$old" ]; then zypper --non-interactive install "darkhunt-inspect=$old"; has "$old"; zypper --non-interactive update darkhunt-inspect; else zypper --non-interactive install darkhunt-inspect; fi
  has "$new"
  zypper --non-interactive remove darkhunt-inspect
else
  if [ -d /site ]; then rm -f /etc/yum.repos.d/*; fi
  get rpm/darkhunt.repo /etc/yum.repos.d/darkhunt.repo; sed -i "s|https://packages.darkhunt.ai|$base|" /etc/yum.repos.d/darkhunt.repo
  if dnf --assumeno --repo darkhunt makecache; then wrong "accepted without the key"; fi
  if [ -n "$old" ]; then dnf install -y "darkhunt-inspect-$old"; has "$old"; dnf upgrade -y darkhunt-inspect; else dnf install -y darkhunt-inspect; fi
  has "$new"
  dnf remove -y darkhunt-inspect
fi
if command -v darkhunt-inspect; then wrong "still there"; fi

# The same with one line, on a system that does not know us yet. A second time does no harm.
rm -f /etc/apt/sources.list.d/darkhunt.list /etc/apt/keyrings/darkhunt.asc /etc/zypp/repos.d/darkhunt.repo /etc/yum.repos.d/darkhunt.repo
if command -v rpm >/dev/null; then rpm -e --allmatches gpg-pubkey-37b3bc2d || true; fi
get install.sh /tmp/install.sh
if [ -d /site ]; then # some of these images have no curl, and there is no internet to get it from
  mkdir /tmp/bin
  cat > /tmp/bin/curl <<'EOC'
#!/bin/sh
for a; do case $a in http*) f=${a#http://site:8000/} ;; esac; to=$a; done
cp "/site/$f" "$to"
EOC
  chmod +x /tmp/bin/curl; PATH=/tmp/bin:$PATH
fi
for round in 1 2; do DARKHUNT_PACKAGES_URL=$base sh < /tmp/install.sh || wrong "install.sh, round $round"; done
has "$new"
EOS

log() { echo "$W/$(tr '/:' '__' <<< "$1").log"; }
bad=0 pids=()
for image; do
  docker run --rm ${options[@]+"${options[@]}"} -v "$W/inside.sh:/inside.sh:ro" "$image" sh /inside.sh "$base" "$new" "$old" > "$(log "$image")" 2>&1 &
  pids+=($!)
done
for image; do
  if wait "${pids[0]}"; then echo "ok     $image: ${old:+$old, updated to }$new"; else echo "WRONG  $image"; tail -n 25 "$(log "$image")"; bad=1; fi
  [ -z "${VERBOSE:-}" ] || cat "$(log "$image")"
  pids=("${pids[@]:1}")
done
exit $bad
