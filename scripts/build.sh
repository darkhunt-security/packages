#!/usr/bin/env bash
# Builds the website with the apt and rpm repositories out of the public releases of Darkhunt Inspect.
# Usage: scripts/build.sh <folder for the site> [version to add]
# The file "versions" says which versions are offered, newest first. A new one takes the place of the oldest.
# PACKAGES_SIGNING_KEY is the private key that belongs to key.asc.
# Needs apt-ftparchive (apt-utils), createrepo_c, rpm, dpkg-deb, gpg, openssl and curl.
set -euo pipefail
cd "$(dirname "$0")/.."
SITE=${1:?folder for the site} ADD=${2:-}
KEEP=5 LIST=${LIST:-versions} KEY=${KEY:-key.asc} RELEASE_KEY=${RELEASE_KEY:-release-key.pem}
RELEASES=${RELEASES:-https://github.com/darkhunt-security/darkhunt-inspect-installer/releases/download}
LIVE=${LIVE-https://packages.darkhunt.ai}
stop() { echo "$*" >&2; exit 1; }
[ ! -e "$SITE" ] || stop "$SITE is there already"

ADD=${ADD#v}
[ -z "$ADD" ] || [[ $ADD =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || stop "Not a version: $ADD"
versions=$({ cat "$LIST" 2>/dev/null || true; echo "$ADD"; } | grep . | sort -Vru | head -n $KEEP) || stop "No version to publish"
[ -z "$ADD" ] || grep -Fxq "$ADD" <<< "$versions" || stop "$ADD is older than the $KEEP versions that are offered"

umask 022
T=$(mktemp -d /tmp/pkg.XXXXXX); chmod 700 "$T"
export GNUPGHOME=$T/gpg; mkdir -m 700 "$GNUPGHOME"
trap 'gpgconf --kill all 2>/dev/null || true; rm -rf "$T"' EXIT
gpg --batch --quiet --import <<< "${PACKAGES_SIGNING_KEY:?}"
unset PACKAGES_SIGNING_KEY
print() { gpg --batch --with-colons "$@" | awk -F: '$1 == "fpr" {print $10; exit}'; }
mine=$(print --list-secret-keys)
[ "$mine" = "$(print --show-keys "$KEY")" ] || stop "The secret PACKAGES_SIGNING_KEY does not belong to $KEY"
sign() { gpg --batch --yes --quiet --local-user "$mine" --digest-algo SHA512 "$@"; }
mkdir "$T/rpmdb"; rpm --dbpath "$T/rpmdb" --import "$KEY"

apt=$SITE/apt rpm=$SITE/rpm
mkdir -p "$apt/pool" "$rpm"
# Everything about a release is checked before it is signed again here: its own signature, its version and each checksum.
fetch() {
  local v=$1 d=$T/$1 arch kind f
  mkdir "$d"
  for f in SHA256SUMS SHA256SUMS.sig; do curl -fsSL --retry 3 -o "$d/$f" "$RELEASES/v$v/$f" || stop "v$v has no $f"; done
  openssl dgst -sha256 -verify "$RELEASE_KEY" -signature "$d/SHA256SUMS.sig" "$d/SHA256SUMS" >/dev/null 2>&1 || stop "The signature of v$v is wrong"
  [ "$(head -n 1 "$d/SHA256SUMS")" = "# version: v$v" ] || stop "The list of checksums is not the one of v$v"
  for arch in amd64 arm64; do for kind in deb rpm; do
    f=darkhunt-inspect-linux-$arch.$kind
    grep -E "^[0-9a-f]{64}  $f\$" "$d/SHA256SUMS" >> "$d/wanted" || stop "v$v has no $f"
    curl -fsSL --retry 3 -o "$d/$f" "$RELEASES/v$v/$f" || stop "v$v: $f can't be downloaded"
  done; done
  (cd "$d" && sha256sum -c --quiet wanted) || stop "A checksum of v$v is wrong"
  for arch in amd64 arm64; do
    f=$d/darkhunt-inspect-linux-$arch
    [ "$(dpkg-deb -f "$f.deb" Package Version Architecture | tr '\n' ' ')" = "Package: darkhunt-inspect Version: $v-1 Architecture: $arch " ] || stop "$f.deb is not what its name says"
    [ "$(rpm -qp --nosignature --qf '%{NAME} %{VERSION}-%{RELEASE}' "$f.rpm")" = "darkhunt-inspect $v-1" ] || stop "$f.rpm is not what its name says"
    [[ $(rpm --dbpath "$T/rpmdb" -K "$f.rpm") == *'signatures OK' ]] || stop "$f.rpm is not signed with $KEY"
    mv "$f.deb" "$apt/pool/darkhunt-inspect_$v-1_$arch.deb"
    mv "$f.rpm" "$rpm/$(rpm -qp --nosignature --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}.rpm' "$f.rpm")"
  done
  echo "ok     $v"
}
pids=()
for v in $versions; do fetch "$v" & pids+=($!); done
# All of them end before the script stops, so that the message about the bad release is not lost among others.
bad=0
for p in "${pids[@]}"; do wait "$p" || bad=1; done
[ $bad = 0 ] || stop "Nothing is published"

# GitHub's servers keep a file for some minutes. In that time somebody can get an old list together with new
# files. So the files that the published lists name stay for one more round, under names made of their checksums.
former() { # <path of a list> <file>
  [ -n "$LIVE" ] && curl -fsSL --retry 2 -o "$2" "$LIVE/$1" 2>/dev/null
}

for arch in amd64 arm64; do
  d=$apt/dists/stable/main/binary-$arch; mkdir -p "$d/by-hash/SHA256"
  (cd "$apt" && apt-ftparchive --arch "$arch" packages pool) > "$d/Packages"
  [ "$(grep -c '^Package: ' "$d/Packages")" = "$(wc -w <<< "$versions")" ] || stop "The list for $arch is not complete"
  gzip -9nk "$d/Packages"
  for f in Packages Packages.gz; do
    cp "$d/$f" "$d/by-hash/SHA256/$(sha256sum < "$d/$f" | cut -d ' ' -f 1)"
    if former "apt/dists/stable/main/binary-$arch/$f" "$T/former"; then cp "$T/former" "$d/by-hash/SHA256/$(sha256sum < "$T/former" | cut -d ' ' -f 1)"; fi
  done
done
# Without a date until which it is valid: otherwise every update would stop if nothing is published for a while.
(cd "$apt/dists/stable" && apt-ftparchive -o APT::FTPArchive::Release::Origin=Darkhunt -o APT::FTPArchive::Release::Label=Darkhunt \
  -o APT::FTPArchive::Release::Suite=stable -o APT::FTPArchive::Release::Codename=stable -o APT::FTPArchive::Release::Components=main \
  -o APT::FTPArchive::Release::Architectures='amd64 arm64' -o APT::FTPArchive::Release::Acquire-By-Hash=yes release .) > "$T/Release"
mv "$T/Release" "$apt/dists/stable/Release"
sign --clearsign -o "$apt/dists/stable/InRelease" "$apt/dists/stable/Release"
sign --armor --detach-sign -o "$apt/dists/stable/Release.gpg" "$apt/dists/stable/Release"

createrepo_c --quiet --checksum sha256 "$rpm"
if former rpm/repodata/repomd.xml "$T/repomd"; then
  while read -r f; do
    [ -e "$rpm/$f" ] || former "rpm/$f" "$rpm/$f" || true
  done < <(grep -oE 'repodata/[0-9a-f]{64}-[a-z_]+\.[a-z.0-9]+' "$T/repomd" | sort -u)
fi
sign --armor --detach-sign -o "$rpm/repodata/repomd.xml.asc" "$rpm/repodata/repomd.xml"
cat > "$rpm/darkhunt.repo" <<'END'
[darkhunt]
name=Darkhunt
baseurl=https://packages.darkhunt.ai/rpm
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=https://packages.darkhunt.ai/key.asc
END

cp "$KEY" "$SITE/key.asc"
cp index.html install.sh "$SITE/"
size=$(du -sm "$SITE" | cut -f 1)
[ "$size" -lt 900 ] || stop "The site has $size MB. GitHub Pages allows 1 GB"
echo "$versions" > "$LIST"
echo "The site has $size MB and offers: $(tr '\n' ' ' < "$LIST")"
