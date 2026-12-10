#!/bin/sh
# Builds HamsterProjekt's apt repository from a folder of .deb files:
#
#   scripts/build-apt-repo.sh DEB_DIR OUT_DIR
#
# OUT_DIR is replaced by
#   pool/main/h/PACKAGE/*.deb
#   dists/stable/{Release,InRelease,Release.gpg}
#   dists/stable/main/binary-{amd64,arm64}/Packages{,.gz,.xz}
#   hamsterprojekt.asc          the public key the repository is signed with
#   hamsterprojekt.sources      the apt source, for /etc/apt/sources.list.d
#   hamsterprojekt-keyring.deb  a package that installs both (also in pool/,
#                               so that apt upgrade brings a new key)
#
# GPG_KEY_ID names the key (in gpg's keyring) to sign with; without it the
# repository is unsigned, which apt only accepts with [trusted=yes] (for
# tests), and there is no keyring package. APT_URL is the address it will
# be served at (default https://hamsterprojekt.github.io/apt). Needs
# apt-utils (apt-ftparchive), dpkg-dev, gzip, xz-utils and gpg.
set -e
debs="${1:?folder of .deb files}"
out="${2:?output folder}"
url="${APT_URL:-https://hamsterprojekt.github.io/apt}"
suite=stable
architectures="amd64 arm64"
keyring=/usr/share/keyrings/hamsterprojekt-archive-keyring.gpg

rm -rf "$out"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

add_to_pool() {
    package="$(dpkg-deb --field "$1" Package)"
    first="$(printf %.1s "$package")"
    mkdir -p "$out/pool/main/$first/$package"
    cp "$1" "$out/pool/main/$first/$package/"
}

# The apt source, pointing at KEY_FILE
sources() {
    printf 'Types: deb\nURIs: %s\nSuites: %s\nComponents: main\n%s\n' "$url" "$suite" "$1"
}

# hamsterprojekt-keyring: the key in /usr/share/keyrings and the apt source
# that uses it. Its version is the key's creation date, so that it only
# changes with the key, and a new key is an upgrade. The source is not a
# conffile, on purpose: removing the package removes it with the key, so
# apt is never left with a source whose key is gone. (lintian calls that,
# and installing an apt source at all, an error; both are what this
# package is for.)
build_keyring_package() {
    created="$(gpg --with-colons --list-keys "$GPG_KEY_ID" | awk -F: '/^pub/{print $6; exit}')"
    version="$(date -u -d "@$created" +%Y.%m.%d)"
    root="$work/keyring"
    mkdir -p "$root/DEBIAN" "$root/usr/share/keyrings" "$root/etc/apt/sources.list.d" \
        "$root/usr/share/doc/hamsterprojekt-keyring"
    gpg --export "$GPG_KEY_ID" > "$root$keyring"
    sources "Signed-By: $keyring" > "$root/etc/apt/sources.list.d/hamsterprojekt.sources"
    cat > "$root/usr/share/doc/hamsterprojekt-keyring/copyright" <<'COPYRIGHT'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: hamsterprojekt-keyring
Source: https://github.com/HamsterProjekt/hamsterprojekt.github.io

Files: *
Copyright: 2026 HamsterProjekt contributors
License: GPL-3+
 On Debian systems, the full text of the GNU General Public License
 version 3 can be found in /usr/share/common-licenses/GPL-3.
COPYRIGHT
    cat > "$work/changelog" <<CHANGELOG
hamsterprojekt-keyring ($version) stable; urgency=medium

  * Signing key $GPG_KEY_ID.

 -- HamsterProjekt <hamsterprojekt@users.noreply.github.com>  $(date -u -R -d "@$created")
CHANGELOG
    gzip -9nc "$work/changelog" > "$root/usr/share/doc/hamsterprojekt-keyring/changelog.gz"
    cat > "$root/DEBIAN/control" <<CONTROL
Package: hamsterprojekt-keyring
Version: $version
Architecture: all
Maintainer: HamsterProjekt <hamsterprojekt@users.noreply.github.com>
Depends: apt (>= 2.0)
Section: misc
Priority: optional
Homepage: https://hamsterprojekt.github.io/install.html
Description: HamsterProjekt apt repository and its signing key
 Adds HamsterProjekt's apt repository to apt's sources, with the key
 its packages are signed with: $url
 .
 Install it, run apt update, and the HamsterProjekt packages can be
 installed and are kept up to date.
 .
 Removing this package removes the repository again.
CONTROL
    # A source set up by hand from the install guide points to the same
    # repository with another key file; apt refuses two sources that differ
    # only in Signed-By, so this package takes its place.
    cat > "$root/DEBIAN/preinst" <<'PREINST'
#!/bin/sh
set -e
if [ "$1" = install ] || [ "$1" = upgrade ]; then
    manual=/etc/apt/sources.list.d/hamsterprojekt.sources
    if [ -f "$manual" ] && ! dpkg-query -S "$manual" >/dev/null 2>&1 \
            && grep -q 'Signed-By: /etc/apt/keyrings/hamsterprojekt.asc' "$manual"; then
        rm -f "$manual" /etc/apt/keyrings/hamsterprojekt.asc
    fi
fi
PREINST
    chmod 755 "$root/DEBIAN/preinst"
    # the same bytes for the same key: fixed times, owner root
    find "$root" -exec touch -h -d "@$created" {} +
    SOURCE_DATE_EPOCH="$created" dpkg-deb --root-owner-group -Zxz --build "$root" \
        "$work/hamsterprojekt-keyring_${version}_all.deb" > /dev/null
    add_to_pool "$work/hamsterprojekt-keyring_${version}_all.deb"
    cp "$work/hamsterprojekt-keyring_${version}_all.deb" "$out/hamsterprojekt-keyring.deb"
}

count=0
for deb in "$debs"/*.deb; do
    [ -e "$deb" ] || continue
    add_to_pool "$deb"
    count=$((count + 1))
done
if [ "$count" = 0 ]; then
    echo "No .deb files in $debs" >&2
    exit 1
fi
if [ -n "$GPG_KEY_ID" ]; then
    build_keyring_package
fi

cd "$out"
for arch in $architectures; do
    dir="dists/$suite/main/binary-$arch"
    mkdir -p "$dir"
    # the packages of this architecture and those for all (Architecture: all)
    apt-ftparchive --arch "$arch" packages pool > "$dir/Packages"
    gzip -9nkf "$dir/Packages"
    xz -kf "$dir/Packages"
done
apt-ftparchive \
    -o APT::FTPArchive::Release::Origin=HamsterProjekt \
    -o APT::FTPArchive::Release::Label=HamsterProjekt \
    -o APT::FTPArchive::Release::Suite="$suite" \
    -o APT::FTPArchive::Release::Codename="$suite" \
    -o APT::FTPArchive::Release::Architectures="$architectures" \
    -o APT::FTPArchive::Release::Components=main \
    -o APT::FTPArchive::Release::Description="HamsterProjekt time tracker packages" \
    release "dists/$suite" > Release.tmp
mv Release.tmp "dists/$suite/Release"

if [ -n "$GPG_KEY_ID" ]; then
    gpg --batch --yes --local-user "$GPG_KEY_ID" --clearsign \
        --output "dists/$suite/InRelease" "dists/$suite/Release"
    gpg --batch --yes --local-user "$GPG_KEY_ID" --armor --detach-sign \
        --output "dists/$suite/Release.gpg" "dists/$suite/Release"
    gpg --armor --export "$GPG_KEY_ID" > hamsterprojekt.asc
    sources "Signed-By: /etc/apt/keyrings/hamsterprojekt.asc" > hamsterprojekt.sources
else
    echo "GPG_KEY_ID is not set: the repository is not signed" >&2
    sources "Trusted: yes" > hamsterprojekt.sources
fi
echo "Repository with $count package(s) in $out"
