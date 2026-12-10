#!/bin/sh
# Builds HamsterProjekt's apt repository from a folder of .deb files:
#
#   scripts/build-apt-repo.sh DEB_DIR OUT_DIR
#
# OUT_DIR is replaced by
#   pool/main/h/PACKAGE/*.deb
#   dists/stable/{Release,InRelease,Release.gpg}
#   dists/stable/main/binary-{amd64,arm64}/Packages{,.gz,.xz}
#   hamsterprojekt.asc       the public key the repository is signed with
#   hamsterprojekt.sources   the apt source, for /etc/apt/sources.list.d
#
# GPG_KEY_ID names the key (in gpg's keyring) to sign with; without it the
# repository is unsigned, which apt only accepts with [trusted=yes] (for
# tests). APT_URL is the address it will be served at (default
# https://hamsterprojekt.github.io/apt). Needs apt-utils (apt-ftparchive),
# dpkg-dev, gzip, xz-utils and gpg.
set -e
debs="${1:?folder of .deb files}"
out="${2:?output folder}"
url="${APT_URL:-https://hamsterprojekt.github.io/apt}"
suite=stable
architectures="amd64 arm64"

rm -rf "$out"
mkdir -p "$out"
count=0
for deb in "$debs"/*.deb; do
    [ -e "$deb" ] || continue
    package="$(dpkg-deb --field "$deb" Package)"
    first="$(printf %.1s "$package")"
    mkdir -p "$out/pool/main/$first/$package"
    cp "$deb" "$out/pool/main/$first/$package/"
    count=$((count + 1))
done
if [ "$count" = 0 ]; then
    echo "No .deb files in $debs" >&2
    exit 1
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
    signed_by="Signed-By: /etc/apt/keyrings/hamsterprojekt.asc"
else
    echo "GPG_KEY_ID is not set: the repository is not signed" >&2
    signed_by="Trusted: yes"
fi

cat > hamsterprojekt.sources <<SOURCES
Types: deb
URIs: $url
Suites: $suite
Components: main
$signed_by
SOURCES
echo "Repository with $count package(s) in $(pwd)"
