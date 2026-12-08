# Security policy

WinSetup is a set of PowerShell scripts and an answer file for Windows setup. The optimizer changes system settings
and runs with administrator rights, so read it before you run it. This page describes what the files in this
repository actually do (checked against the code at the time of writing).

## What each file does

| File | What it does |
|---|---|
| `1-Открыть-официальную-скачку.ps1` | Opens two web pages in the browser: `https://www.microsoft.com/software-download/windows11` and `https://rufus.ie`. Downloads and installs nothing. |
| `optimize.ps1` | Re-launches itself elevated (UAC) if it is not already running as administrator. Starts a transcript in `%SystemDrive%\optimize-log.txt`. Tries to create a restore point (`Checkpoint-Computer`). Then changes settings, see the list below. Sets `$ErrorActionPreference = 'SilentlyContinue'`, so a step that fails does not stop the script and prints no error. |
| `2-Оптимизация-ПОСЛЕ-установки.ps1` | The same optimizer as `optimize.ps1`, meant to be started by hand: no transcript, comments, and `pause` at the end. The app list differs slightly (it also names a Sticky Notes package). |
| `autounattend.xml` | A Windows setup answer file with only an `oobeSystem` pass and one `FirstLogonCommands` entry (see below). It contains no disk, partition, product key, account or locale settings. |
| `3-Бэкап-данных.ps1` | Asks for a destination path and copies `Documents`, `Pictures`, `Music`, the desktop and, if you answer yes, `Videos` and `Downloads` from your user profile with `robocopy`. It does not delete or modify the source files. |

### What `optimize.ps1` changes

- **Registry:** advertising ID and "suggested content" values under `ContentDeliveryManager`, `AdvertisingInfo`, Start
  recommendations; policies for Windows consumer features, telemetry (`AllowTelemetry = 0`), Copilot, widgets,
  Bing in search; Game DVR, Game Mode, GPU hardware scheduling (`HwSchMode`), game scheduling priorities, visual
  effects and transparency. Values are written in both `HKLM` (machine-wide) and `HKCU`.
- **Services:** disables and stops `DiagTrack`, `dmwappushservice`, `Fax`, `RetailDemo`, `MapsBroker`, `WalletService`,
  `PhoneSvc`, `MessagingService`, `PushToInstall`, `RemoteRegistry`, `WMPNetworkSvc`, `SharedAccess`.
- **Scheduled tasks:** disables the Application Experience (Compatibility Appraiser, ProgramDataUpdater) and Customer
  Experience Improvement Program (Consolidator, UsbCeip) tasks.
- **Apps:** removes a fixed list of built-in Store apps (for example Clipchamp, News, Weather, Maps, Teams, Office Hub,
  Solitaire, Feedback Hub, Outlook for Windows, Xbox app `Microsoft.GamingApp`) for all users and from the
  provisioned list, so they are not installed for new users either.
- **Power:** adds and activates the "Ultimate Performance" power plan.
- **Defender:** it does not disable Microsoft Defender. It runs `Set-MpPreference -DisableRealtimeMonitoring $false` and
  prints the status. It does not change Tamper Protection; the script reminds you to turn that on yourself.

### What `autounattend.xml` does

It adds one command that runs at the first logon after setup: a PowerShell command with
`-ExecutionPolicy Bypass` that looks for `optimize.ps1` at `D:\Projects\WinSetup\`, `E:\Projects\WinSetup\`,
`F:\Projects\WinSetup\` and `G:\Projects\WinSetup\` (in that order) and starts the first one it finds. If none exists,
nothing happens. Whatever file sits at that path on those drives is executed, not necessarily the one from this
repository.

## What to review before running

1. Read `optimize.ps1` (or the numbered copy) in full. Remove anything you do not want, for example the app list, the
   service list or the telemetry tasks.
2. Download the scripts only from this repository, and check that the file you run is the one you read. Do not run a
   copy from a third party.
3. If you use `autounattend.xml`: check what is on the drives `D:` to `G:` at the first logon (a removable drive
   containing `\Projects\WinSetup\optimize.ps1` would be run), and change the paths in the `CommandLine` if your layout
   differs. Put the answer file on your own installation media only.
4. Run the optimizer on a machine you can restore. Make your own backup or a restore point first; the script's own
   restore point attempt is silent if it fails (for example when System Protection is off, or when Windows declines a
   second restore point within its time limit). The optimizer can be started after a clean install only if you are
   fine with the changes above.
5. Back up with `3-Бэкап-данных.ps1` before reinstalling, and check that the destination drive is the one you meant.

## How to undo

There is no uninstall script. Options: roll back with the System Restore point (if one was created), set the services
back to their start type with `Set-Service`, re-enable the scheduled tasks with `Enable-ScheduledTask`, delete or
change the registry values listed above, and reinstall removed apps from the Microsoft Store. The log
`%SystemDrive%\optimize-log.txt` (written by `optimize.ps1`) shows what ran.

## Reporting a vulnerability

Please report security problems privately through GitHub: open the repository's **Security** tab and choose
**Report a vulnerability**, or go to https://github.com/Vobank/WinSetup/security/advisories/new. Please do not open a
public issue for an exploitable problem. Include what you did, what you expected and what happened. Only the current
version in the default branch is supported.
