# Darkhunt Inspect for Linux

**See what is really installed and running on your server:** programs and libraries with their exact versions,
services, certificates and open ports. It is free to use, it only reads, and it uploads nothing.

## Install

```bash
curl -fsSL https://packages.darkhunt.ai/install.sh | sudo sh
```

## Make a report

```bash
sudo darkhunt-inspect -out ~/reports/app-1
```

Then open `inventory.html` in a browser. This is what you get, here from a test server with made-up applications
([open the whole report](https://darkhunt-security.github.io/darkhunt-inspect-installer/examples/linux.html)):

[![Report of an Ubuntu 24.04 server: version, memory and disk, running programs with replaced files, and the versions of an application's packages](https://raw.githubusercontent.com/darkhunt-security/darkhunt-inspect-installer/main/docs/report-linux.png)](https://darkhunt-security.github.io/darkhunt-inspect-installer/examples/linux.html)

## Systems, updates and removal

New versions come with the updates of your system. You can also do it by hand:

| System | Update | Remove |
|---|---|---|
| Ubuntu, Debian | `sudo apt-get update`<br>`sudo apt-get install darkhunt-inspect` | `sudo apt-get remove darkhunt-inspect` |
| SUSE, openSUSE | `sudo zypper refresh`<br>`sudo zypper update darkhunt-inspect` | `sudo zypper remove darkhunt-inspect` |
| Red Hat, Rocky Linux,<br>AlmaLinux, Fedora | `sudo dnf upgrade --refresh darkhunt-inspect` | `sudo dnf remove darkhunt-inspect` |

It runs on Intel, AMD and ARM processors. Every version is installed on Ubuntu, Debian, openSUSE and Rocky Linux before we
publish it here.

**Windows, Mac or Kubernetes?** See the [quick start](https://github.com/darkhunt-security/darkhunt-inspect-installer#quick-start)
of Darkhunt Inspect. The [wiki](https://github.com/darkhunt-security/darkhunt-inspect-installer/wiki) has the full documentation.

## What the script does

[`install.sh`](install.sh) adds `packages.darkhunt.ai` to the package sources of your system, lets the system trust our
key, and installs the package. Nothing else is changed. If you don't want to run a script from the web, the same commands
are on [packages.darkhunt.ai](https://packages.darkhunt.ai), one by one.

All packages and lists are signed with [this key](https://packages.darkhunt.ai/key.asc). Its fingerprint:

```
2F8C 8D3A 239F C0CC AEDA  1F5A 4AF8 43ED 37B3 BC2D
```

---

This repository has the scripts behind `packages.darkhunt.ai`. For maintainers: [how a version is published](PUBLISHING.md).
