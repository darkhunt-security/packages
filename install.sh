#!/bin/sh
# Installs Darkhunt Inspect on Linux with the package manager of the system:
#   curl -fsSL https://packages.darkhunt.ai/install.sh | sudo sh
# It does the same as the commands on https://packages.darkhunt.ai: adds this address to the package sources, lets
# the system trust our key, and installs the package. New versions then come with the updates of the system.
set -eu
BASE=${DARKHUNT_PACKAGES_URL:-https://packages.darkhunt.ai}
MORE=https://docs.darkhunt.ai/inspect/install-and-update/#install

stop() { echo "$*" >&2; exit 1; }
get() { curl -fsSL --retry 3 "$BASE/$1" -o "$2" || stop "$BASE/$1 can't be downloaded. Nothing was installed."; }

rpm_source() { # <folder of the package sources>
  get key.asc "$tmp/key"
  get rpm/darkhunt.repo "$tmp/repo"
  echo "Adding $BASE to the package sources: $1/darkhunt.repo"
  rpm --import "$tmp/key"
  sed "s|https://packages.darkhunt.ai|$BASE|" "$tmp/repo" > "$1/darkhunt.repo"
}

# Everything is in functions, so that half a download does nothing.
main() {
  [ "$(uname -s)" = Linux ] || stop "This is for Linux. For Windows and Mac: $MORE"
  case "$(uname -m)" in x86_64|aarch64|arm64) ;; *) stop "There is no package for the processor $(uname -m)." ;; esac
  [ "$(id -u)" = 0 ] || stop "It needs administrator rights: curl -fsSL $BASE/install.sh | sudo sh"
  umask 022
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

  if command -v apt-get >/dev/null; then
    get key.asc "$tmp/key"
    echo "Adding $BASE to the package sources: /etc/apt/sources.list.d/darkhunt.list"
    mkdir -p /etc/apt/keyrings
    cat "$tmp/key" > /etc/apt/keyrings/darkhunt.asc
    echo "deb [signed-by=/etc/apt/keyrings/darkhunt.asc] $BASE/apt stable main" > /etc/apt/sources.list.d/darkhunt.list
    # Reads only our list. Another source of the server that does not answer must not stop this.
    apt-get update -qq -o Dir::Etc::sourcelist=sources.list.d/darkhunt.list -o Dir::Etc::sourceparts=- \
      -o APT::Get::List-Cleanup=0 -o APT::Update::Error-Mode=any || stop "apt-get could not read our package list."
    DEBIAN_FRONTEND=noninteractive apt-get install -y darkhunt-inspect || stop "apt-get reported an error."
  elif command -v zypper >/dev/null; then
    rpm_source /etc/zypp/repos.d
    zypper --non-interactive refresh darkhunt || stop "zypper could not read our package list."
    zypper --non-interactive install darkhunt-inspect || stop "zypper reported an error."
  elif command -v dnf >/dev/null; then
    rpm_source /etc/yum.repos.d
    dnf install -y darkhunt-inspect || stop "dnf reported an error."
  else
    stop "There is no package for this system: it has no apt-get, zypper or dnf. The program itself runs on any Linux, also on Alpine. How to install it there: $MORE"
  fi

  echo
  echo "Ready: $(darkhunt-inspect version)"
  echo "Run it with:  sudo darkhunt-inspect -out ~/reports/app-1"
}

main "$@" </dev/null
