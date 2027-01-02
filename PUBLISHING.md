# How a version is published

For maintainers. To install the tool, see the [README](README.md).

**Every release of Darkhunt Inspect comes here by itself.** Its release job starts the job **Publish** with the new version, but only
if all needed tests of the change were green. If not, run the job `linux` of that release again once they are.

By hand, for example to publish an older version or to try again: Actions > **Publish** > Run workflow, with the version, such as `0.41.0`.

The job:

1. downloads the packages of that release and of the versions in the file `versions`, and checks the signature of
   each release, its checksums and the signature of each rpm;
2. keeps the newest 5 versions, and builds and signs the lists for `apt`, `zypper` and `dnf`;
3. installs, updates and removes the program on Ubuntu, Debian, openSUSE and Rocky Linux;
4. publishes the site, and then writes the versions into the file `versions`.

That file is on the branch `published`, which has nothing else. The branch `main` takes pull requests only.

If a step fails, the site stays as it was. To take a version back, remove it from `versions` and run the job without a version.

## Files

| File | What it is |
|---|---|
| `key.asc` | the public key of the packages and lists, fingerprint `2F8C 8D3A 239F C0CC AEDA 1F5A 4AF8 43ED 37B3 BC2D` |
| `release-key.pem` | the public key of the releases of Darkhunt Inspect |
| `install.sh` | installs the package with one line, on the site at `packages.darkhunt.ai/install.sh` |
| `scripts/build.sh` | builds the site |
| `scripts/check.sh` | tries the site on real systems, before or after it is published |
