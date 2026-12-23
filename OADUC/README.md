# The directory part of HMAD

This folder holds the directory part of **HMAD** (Harden Box for Samba AD - Management Tools): the
users, groups and computers of a domain, its passwords, its delegation, its DNS, DHCP and sites, for
**Samba AD** and **Windows Active Directory**, on Windows and Linux. It was imported, with its
history, from [OADUC](https://github.com/JM2K69/OADUC) (Open Active Directory Users and Computers)
0.1.0, by JM2K69.

It is no longer a module of its own: `CI/03_Build.ps1`, at the root, builds it with the rest of the
repository into one module, HMAD. Its commands keep their names (`*-OADUC*`), and its consoles are
tools of the window of `Start-HMAD`. The [README of the repository](../README.MD) says how to install
HMAD and how to start.

| What | Where |
|---|---|
| Sources (classes, private and public functions) | `Code/` |
| Resources (icons, texts, word lists, defaults) and sample domain | [`HMAD/OADUC/`](../HMAD/OADUC) |
| Tests (`OADUC.*.tests.ps1`), run by `CI/Invoke-Tests.ps1` of the root | `CI/tests/` |
| Documentation, in English and in French | `docs/en/`, `docs/fr/`; the site: <https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/> |
| Pages of the commands, written from their help | `CI/Update-CommandReference.ps1` |
| Versions of OADUC before HMAD | [`CHANGELOG.md`](CHANGELOG.md) |

## License

[Apache License 2.0](LICENSE), with its [NOTICE](NOTICE). OADUC is developed by JM2K69, and derived
from [HGPM](https://github.com/JM2K69/PSGPOTools), by the same author. A redistribution or a work
derived from it keeps the NOTICE and its credit, and says what it changed: the
[NOTICE of HMAD](../NOTICE) does both.
