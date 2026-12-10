# hamsterprojekt.github.io

The website of [HamsterProjekt](https://github.com/HamsterProjekt), served by
GitHub Pages at <https://hamsterprojekt.github.io/>.

It is plain HTML and CSS, no build step. Open `index.html` in a browser, or:

```bash
python3 -m http.server 8000
```

`assets/hamsterprojekt.css` and the icons are copies from
[HamsterProjekt/.github](https://github.com/HamsterProjekt/.github) (see its
`STYLE.md`); change them there first, then copy them here. Page layout lives
in `assets/site.css`.

## The apt repository

The site also serves HamsterProjekt's apt repository at
<https://hamsterprojekt.github.io/apt>. It is not kept in git:
`.github/workflows/pages.yml` downloads the `.deb` files of the latest
releases of [hamster](https://github.com/HamsterProjekt/hamster) and
[hamster-kde](https://github.com/HamsterProjekt/hamster-kde), builds the
repository with `scripts/build-apt-repo.sh` and publishes it with the site.
The script also builds `hamsterprojekt-keyring`, a package with the public
key and the apt source, served as `apt/hamsterprojekt-keyring.deb` for the
first install and in the repository for updates. Its version is the key's
creation date, so it only changes when the key does.
It runs on every push to `main`, every six hours, and when one of those
repositories publishes a release.

It needs two settings:

- the `APT_SIGNING_KEY` secret: the armoured private key the repository is
  signed with, without a passphrase
- Settings → Pages → Source: GitHub Actions

To try the repository locally, unsigned:

```bash
scripts/build-apt-repo.sh ~/debs /tmp/site/apt
```

Licensed under the GNU GPL v3, like the rest of HamsterProjekt.
