# Methodology

## Principle

Do not treat all “show in folder” failures as the same bug.

Split the problem into layers:

1. can Explorer open a folder directly
2. can shell APIs select an item in a folder
3. can shell automation expose `IDispatch`
4. can the real verb execute

That decomposition prevents random repair attempts.

## Decision Tree

### 1. Test direct Explorer wrapper

Run:

```powershell
explorer.exe /select,"C:\Windows\notepad.exe"
```

If this fails, the problem is lower-level Explorer or path handling.

If this works, but `Open file location` still fails, the break is higher in shell API or verb handling.

### 2. Test raw shell selection API

Run [../scripts/probe-shopenfolderandselectitems.ps1](../scripts/probe-shopenfolderandselectitems.ps1).

If it returns `0x80070005`, the common selection path is broken even if `explorer.exe /select,...` still works.

### 3. Test shell automation

Run [../scripts/probe-shellwindows.ps1](../scripts/probe-shellwindows.ps1).

Important outcomes:

- `COCREATE_HR=0x00000000` plus `QI_IDISPATCH_HR=0x80004002`
  means the object exists but automation marshaling is broken
- `SHELLAPP_ERR=... No such interface supported`
  usually means the shell automation path is damaged

### 4. Test the real verb

Run [../scripts/probe-openfilelocation-verb.ps1](../scripts/probe-openfilelocation-verb.ps1).

If the verb itself returns `0x80070005`, you have a direct repro on the exact user-facing action.

## What To Trace

If the probes point to shell automation:

- capture a short ProcMon trace around one repro
- focus on:
  - `explorer.exe`
  - `cscript.exe` or your repro host
  - `appresolver.dll`
  - `shell32.dll`
  - `HKCU\Software\Classes\CLSID`

Look for:

- `ACCESS DENIED`
- unreadable per-user COM overrides
- hits under `HKCU\Software\Classes\CLSID\{00020420-...}`
- per-user keys shadowing healthy machine-wide registrations

## Why Per-User CLSID Overrides Matter

`HKCU\Software\Classes` overlays `HKCR`.

A corrupted or unreadable user-level CLSID branch can override a healthy machine registration and break COM for that user only. This is easy to miss because:

- the machine-wide CLSID looks correct
- `sfc` and `DISM` can still report clean
- reinstalling shell DLLs may not help

## Remediation Order

1. prove the break with probes
2. trace to a specific user-level override
3. back up the affected branch
4. remove only the poisoned user-level override
5. rerun the exact probes

Do not start with:

- broad shell extension removal
- blind DLL re-registration
- OS repair installs

Those can burn time without touching the real fault.
