# Sanitized Case Study

## Symptom Set

- `Open file location` failed from shortcuts and app launch surfaces
- browser `Show in folder` failed
- `explorer.exe /select,<path>` still opened a folder window

That split matters. It means the shell can still open a containing folder, but the higher-level shell selection and automation path is broken.

## Useful Negative Findings

- removing third-party Explorer hooks did not fix it
- `sfc` and `DISM` did not fix it
- in-place OS repair did not fix it
- machine-wide OLE/DCOM cleanup helped narrow the problem but did not fully resolve it

## High-Signal Probes

### Probe 1: `IShellWindows` vs `IDispatch`

`IShellWindows` could be created, but `QueryInterface(IDispatch)` failed with `0x80004002`.

That showed the shell object existed, but the automation layer above it was broken.

### Probe 2: Actual shell verb

Invoking the real `Open file location` shell verb on a temporary shortcut returned `0x80070005`.

That proved the bug was on the same path as the user-visible command, not just a synthetic COM test.

### Probe 3: Raw API

`SHOpenFolderAndSelectItems` on a known-good path returned `0x80070005`, while `explorer.exe /select,...` still worked.

That separated:

- command-line Explorer wrapper: healthy
- shell selection API path: broken

## Trace Pivot

ProcMon trace analysis showed:

- the failing path touched `appresolver.dll`
- Explorer encountered `ACCESS DENIED` on a per-user COM registration under `HKCU\Software\Classes\CLSID`
- the bad branch was:

`HKCU\Software\Classes\CLSID\{00020420-0000-0000-C000-000000000046}\InprocServer32`

That key was not merely missing. It existed and was unreadable.

## Why That Breaks Shell Verbs

`{00020420-0000-0000-C000-000000000046}` is the automation marshaler proxy/stub registration used for `IDispatch`.

If a per-user override exists and is unreadable, COM can fail before it falls back cleanly to the machine-wide registration. That can break:

- `Shell.Application.Windows()`
- `ShellWindows` automation
- `Open file location`
- `SHOpenFolderAndSelectItems`
- browser `Show in folder`

## Fix

1. back up the user-level CLSID branch
2. remove the poisoned per-user override
3. retest the exact broken APIs immediately

## Post-Fix Signals

- `QI_IDISPATCH_HR=0x00000000`
- `SHELLAPP_COUNT=1`
- `OPENFILELOCATION_DOIT_OK`
- `OPENSELECT=0x00000000`

That is a stronger proof than “the UI seems better now” because it confirms the shell automation layer itself recovered.
