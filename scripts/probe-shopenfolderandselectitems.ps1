param(
    [string]$TargetPath = 'C:\Windows\notepad.exe'
)

$code = @'
using System;
using System.Runtime.InteropServices;

public static class ShellSelectTest
{
    [DllImport("shell32.dll", CharSet=CharSet.Unicode)]
    public static extern int SHParseDisplayName(string name, IntPtr pbc, out IntPtr ppidl, uint sfgaoIn, out uint psfgaoOut);

    [DllImport("shell32.dll")]
    public static extern int SHOpenFolderAndSelectItems(IntPtr pidlFolder, uint cidl, IntPtr[] apidl, uint dwFlags);

    [DllImport("shell32.dll")]
    public static extern IntPtr ILFindLastID(IntPtr pidl);

    [DllImport("shell32.dll")]
    public static extern IntPtr ILClone(IntPtr pidl);

    [DllImport("ole32.dll")]
    public static extern void CoTaskMemFree(IntPtr pv);
}
'@

Add-Type -TypeDefinition $code -ErrorAction SilentlyContinue | Out-Null

$folder = Split-Path $TargetPath -Parent
$folderPidl = [IntPtr]::Zero
$filePidl = [IntPtr]::Zero
[uint32]$attrs1 = 0
[uint32]$attrs2 = 0

$hrFolder = [ShellSelectTest]::SHParseDisplayName($folder, [IntPtr]::Zero, [ref]$folderPidl, 0, [ref]$attrs1)
$hrFile = [ShellSelectTest]::SHParseDisplayName($TargetPath, [IntPtr]::Zero, [ref]$filePidl, 0, [ref]$attrs2)
$child = [ShellSelectTest]::ILClone([ShellSelectTest]::ILFindLastID($filePidl))
$hrOpen = [ShellSelectTest]::SHOpenFolderAndSelectItems($folderPidl, 1, @($child), 0)

Write-Output ('PARSE_FOLDER=0x{0:X8}' -f $hrFolder)
Write-Output ('PARSE_FILE=0x{0:X8}' -f $hrFile)
Write-Output ('OPENSELECT=0x{0:X8}' -f $hrOpen)
Write-Output "APARTMENT=$([Threading.Thread]::CurrentThread.ApartmentState)"

if ($child -ne [IntPtr]::Zero) { [ShellSelectTest]::CoTaskMemFree($child) }
if ($filePidl -ne [IntPtr]::Zero) { [ShellSelectTest]::CoTaskMemFree($filePidl) }
if ($folderPidl -ne [IntPtr]::Zero) { [ShellSelectTest]::CoTaskMemFree($folderPidl) }
