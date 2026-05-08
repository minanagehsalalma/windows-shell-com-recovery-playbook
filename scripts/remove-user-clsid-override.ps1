param(
    [string]$Clsid = '{00020420-0000-0000-C000-000000000046}',
    [string]$BackupRoot = ''
)

if (-not $BackupRoot) {
    $BackupRoot = Join-Path $env:TEMP ("user_clsid_override_backup_" + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}

New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null

$keyPath = "HKCU\Software\Classes\CLSID\$Clsid"
$regProviderPath = "Registry::HKEY_CURRENT_USER\Software\Classes\CLSID\$Clsid"
$backupFile = Join-Path $BackupRoot (($Clsid.Trim('{}')) + '.reg')

if (-not (Test-Path $regProviderPath)) {
    Write-Output "KEY_NOT_PRESENT=$keyPath"
    exit 0
}

reg export $keyPath $backupFile /y | Out-Null

$code = @'
using System;
using System.Runtime.InteropServices;

public static class UserClsidOverrideFix
{
    [StructLayout(LayoutKind.Sequential, Pack=1)]
    public struct LUID { public uint LowPart; public int HighPart; }

    [StructLayout(LayoutKind.Sequential, Pack=1)]
    public struct TOKEN_PRIVILEGES { public int PrivilegeCount; public LUID Luid; public int Attributes; }

    [DllImport("advapi32.dll", ExactSpelling=true, SetLastError=true)]
    public static extern bool OpenProcessToken(IntPtr ProcessHandle, int DesiredAccess, out IntPtr TokenHandle);

    [DllImport("advapi32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
    public static extern bool LookupPrivilegeValue(string lpSystemName, string lpName, out LUID lpLuid);

    [DllImport("advapi32.dll", ExactSpelling=true, SetLastError=true)]
    public static extern bool AdjustTokenPrivileges(IntPtr TokenHandle, bool DisableAllPrivileges, ref TOKEN_PRIVILEGES NewState, int BufferLength, IntPtr PreviousState, IntPtr ReturnLength);

    [DllImport("kernel32.dll", ExactSpelling=true)]
    public static extern IntPtr GetCurrentProcess();

    [DllImport("advapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    public static extern int RegCreateKeyEx(UIntPtr hKey, string lpSubKey, int Reserved, string lpClass, int dwOptions, int samDesired, IntPtr lpSecurityAttributes, out IntPtr phkResult, out int lpdwDisposition);

    [DllImport("advapi32.dll", SetLastError=true)]
    public static extern uint SetSecurityInfo(IntPtr handle, int ObjectType, uint SecurityInfo, IntPtr psidOwner, IntPtr psidGroup, IntPtr pDacl, IntPtr pSacl);

    [DllImport("advapi32.dll", SetLastError=true)]
    public static extern int RegCloseKey(IntPtr hKey);

    public static readonly UIntPtr HKEY_CURRENT_USER = (UIntPtr)0x80000001u;
    public const int TOKEN_ADJUST_PRIVILEGES = 0x20;
    public const int TOKEN_QUERY = 0x8;
    public const int SE_PRIVILEGE_ENABLED = 0x2;
    public const int REG_OPTION_BACKUP_RESTORE = 0x00000004;
    public const int KEY_ALL_ACCESS = 0xF003F;
    public const int SE_REGISTRY_KEY = 4;
    public const uint DACL_SECURITY_INFORMATION = 0x00000004;

    public static void EnablePrivilege(string name)
    {
        IntPtr hTok;
        if (!OpenProcessToken(GetCurrentProcess(), TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY, out hTok))
            throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());

        LUID luid;
        if (!LookupPrivilegeValue(null, name, out luid))
            throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());

        TOKEN_PRIVILEGES tp = new TOKEN_PRIVILEGES();
        tp.PrivilegeCount = 1;
        tp.Luid = luid;
        tp.Attributes = SE_PRIVILEGE_ENABLED;

        if (!AdjustTokenPrivileges(hTok, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero))
            throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
    }
}
'@

Add-Type -TypeDefinition $code -ErrorAction SilentlyContinue | Out-Null
[UserClsidOverrideFix]::EnablePrivilege('SeBackupPrivilege')
[UserClsidOverrideFix]::EnablePrivilege('SeRestorePrivilege')
[UserClsidOverrideFix]::EnablePrivilege('SeTakeOwnershipPrivilege')

$subkey = "Software\Classes\CLSID\$Clsid\InprocServer32"
$handle = [IntPtr]::Zero
$disp = 0
$rc = [UserClsidOverrideFix]::RegCreateKeyEx(
    [UserClsidOverrideFix]::HKEY_CURRENT_USER,
    $subkey,
    0,
    $null,
    [UserClsidOverrideFix]::REG_OPTION_BACKUP_RESTORE,
    [UserClsidOverrideFix]::KEY_ALL_ACCESS,
    [IntPtr]::Zero,
    [ref]$handle,
    [ref]$disp
)

if ($rc -ne 0 -or $handle -eq [IntPtr]::Zero) {
    throw ("Failed to open target key with backup/restore semantics. rc={0}" -f $rc)
}

$secRc = [UserClsidOverrideFix]::SetSecurityInfo(
    $handle,
    [UserClsidOverrideFix]::SE_REGISTRY_KEY,
    [UserClsidOverrideFix]::DACL_SECURITY_INFORMATION,
    [IntPtr]::Zero,
    [IntPtr]::Zero,
    [IntPtr]::Zero,
    [IntPtr]::Zero
)

[void][UserClsidOverrideFix]::RegCloseKey($handle)

if ($secRc -ne 0) {
    throw ("Failed to null DACL on child key. rc={0}" -f $secRc)
}

reg delete $keyPath /f | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "reg delete failed for $keyPath"
}

Write-Output "BACKUP_FILE=$backupFile"
Write-Output "REMOVED_KEY=$keyPath"
