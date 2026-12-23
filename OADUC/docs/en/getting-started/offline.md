# Offline installation

For an administration workstation (PAW) or a network without internet. The offline archives of HMAD
have the directory and the Group Policy, as the module does: the page
[Offline installation](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/getting-started/offline/) of the main site says what a
[release](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases) has, how to check it (`SHA256SUMS`, its attestation, its signature) and how to
install it.

This page has what the consoles of the directory (`Show-OADUC*`) read of their own.

## The variables

So that nothing is ever looked for on the internet, give the variables of both parts of the module:

| Variable | Effect |
|---|---|
| `PSGPOTOOLS_AVALONIA_NO_DOWNLOAD=1`, `OADUC_AVALONIA_NO_DOWNLOAD=1` | the Avalonia runtime is never downloaded, by `Start-HMAD` and by a console of the directory opened alone: the one of the archive is used |
| `PSGPOTOOLS_SKIP_UPDATE_CHECK=1`, `OADUC_SKIP_UPDATE_CHECK=1` | the releases on GitHub are not read for a newer version, by the import of the module and by the status bar of the consoles |

## The runtime is checked each time

Each file of the Avalonia runtime has its SHA-256 pinned in the module
(`Resources/AvaloniaPackages.json`). HMAD checks them each time it loads them, and refuses a
library added next to them: an archive changed, or a file of the runtime replaced in a folder
others can write to, is never loaded. The message names what differs; delete the folder of the
runtime, and extract it again (or let HMAD install it, checked).

## An internal NuGet feed { #internal-nuget-feed }

Where the computers reach an internal feed but not nuget.org, `PSGPOTOOLS_NUGET_SOURCE` gives it to
`Start-HMAD` and to `Avalonia/Get-AvaloniaBinaries.ps1`, and `OADUC_NUGET_SOURCE` to a console of the
directory opened alone:

- the address of its service index (`https://nuget.example.com/v3/index.json`: Artifactory,
  Nexus, ProGet, Azure Artifacts...), or the base address of its packages
  (`.../v3-flatcontainer/`);
- or a folder of `.nupkg` files (a share), flat or as a feed lays them out.

Whatever the source, a package is installed only with its pinned SHA-512, and each file with its
SHA-256. A download is tried three times, two minutes each.
