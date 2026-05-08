# Windows Shell COM Recovery Playbook

Sanitized field notes and reusable probes for a Windows failure mode where:

- `Open file location` stops working
- browser `Show in folder` stops working
- `Shell.Application.Windows()` fails
- `SHOpenFolderAndSelectItems` returns `0x80070005`

## What This Covers

- fast triage for shell verb failures
- how to separate `explorer.exe /select,...` from the shell API path
- how to prove whether the break is in `IShellWindows`, `IDispatch`, or `SHOpenFolderAndSelectItems`
- how to trace the failing path to a poisoned per-user COM override
- how to remove the bad user-level CLSID safely after backup

## Root Cause Covered Here

The concrete failure documented in this repo was caused by an unreadable per-user COM override under:

`HKCU\Software\Classes\CLSID\{00020420-0000-0000-C000-000000000046}\InprocServer32`

That CLSID is the standard automation marshaler proxy/stub registration. When the per-user override exists but is unreadable, COM automation can fail to marshal `IDispatch`, which breaks higher-level shell verbs even though `explorer.exe /select,...` may still work.

## Fast Workflow

1. Run [scripts/probe-shellwindows.ps1](scripts/probe-shellwindows.ps1)
2. Run [scripts/probe-openfilelocation-verb.ps1](scripts/probe-openfilelocation-verb.ps1)
3. Run [scripts/probe-shopenfolderandselectitems.ps1](scripts/probe-shopenfolderandselectitems.ps1)
4. If shell automation is broken, read [docs/methodology.md](docs/methodology.md)
5. If trace evidence points to a poisoned user override, use [scripts/remove-user-clsid-override.ps1](scripts/remove-user-clsid-override.ps1)

## Expected Healthy Signals

- `QI_IDISPATCH_HR=0x00000000`
- `SHELLAPP_COUNT=<n>`
- `OPENFILELOCATION_DOIT_OK`
- `OPENSELECT=0x00000000`

## Repo Layout

- [docs/case-study.md](docs/case-study.md): sanitized incident summary
- [docs/methodology.md](docs/methodology.md): generalized debugging workflow
- [scripts](scripts): probes and the targeted fix

## Safety

The remediation script is intentionally narrow:

- it backs up the user-level CLSID branch first
- it only targets `HKCU\Software\Classes\CLSID\{...}`
- it does not modify machine-wide COM registration
- it is meant for cases where you have already proved the user override is unreadable or poisoned

## License

[MIT](LICENSE)
