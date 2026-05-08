param()

$signature = @'
using System;
using System.Runtime.InteropServices;

public static class ShellProbeNative
{
    [DllImport("ole32.dll")]
    public static extern int CoCreateInstance(
        ref Guid rclsid,
        IntPtr pUnkOuter,
        uint dwClsContext,
        ref Guid riid,
        out IntPtr ppv
    );

    [DllImport("ole32.dll")]
    public static extern int OleInitialize(IntPtr pvReserved);

    [DllImport("ole32.dll")]
    public static extern void CoTaskMemFree(IntPtr pv);
}
'@

Add-Type -TypeDefinition $signature -ErrorAction SilentlyContinue | Out-Null
[void][ShellProbeNative]::OleInitialize([IntPtr]::Zero)

$clsidShellWindows = [Guid]'9BA05972-F6A8-11CF-A442-00A0C90A8F39'
$iidIShellWindows = [Guid]'85CB6900-4D95-11CF-960C-0080C7F4EE85'
$iidIDispatch = [Guid]'00020400-0000-0000-C000-000000000046'
$iidIUnknown = [Guid]'00000000-0000-0000-C000-000000000046'
$clsctxLocalServer = 4

Write-Output "PS_PATH=$($PSHOME)"
Write-Output "IS_64BIT_PROCESS=$([Environment]::Is64BitProcess)"

$ptr = [IntPtr]::Zero
$hr = [ShellProbeNative]::CoCreateInstance([ref]$clsidShellWindows, [IntPtr]::Zero, $clsctxLocalServer, [ref]$iidIShellWindows, [ref]$ptr)
Write-Output ("COCREATE_HR=0x{0:X8} OBJ_NULL={1}" -f $hr, ($ptr -eq [IntPtr]::Zero))

if ($ptr -ne [IntPtr]::Zero) {
    try {
        $unk = [Runtime.InteropServices.Marshal]::GetObjectForIUnknown($ptr)
        try {
            $count = $unk.Count()
            Write-Output "LOWLEVEL_COUNT=$count"
        } catch {
            Write-Output ("LOWLEVEL_ERR={0} | {1}" -f $_.Exception.GetType().FullName, $_.Exception.Message)
        }

        $dispPtr = [IntPtr]::Zero
        try {
            $hrQi = [Runtime.InteropServices.Marshal]::QueryInterface($ptr, [ref]$iidIDispatch, [ref]$dispPtr)
            Write-Output ("QI_IDISPATCH_HR=0x{0:X8} PTR_ZERO={1}" -f $hrQi, ($dispPtr -eq [IntPtr]::Zero))
        } finally {
            if ($dispPtr -ne [IntPtr]::Zero) {
                [void][Runtime.InteropServices.Marshal]::Release($dispPtr)
            }
        }
    } finally {
        [void][Runtime.InteropServices.Marshal]::Release($ptr)
    }
}

$ptrDisp = [IntPtr]::Zero
$hrDisp = [ShellProbeNative]::CoCreateInstance([ref]$clsidShellWindows, [IntPtr]::Zero, $clsctxLocalServer, [ref]$iidIDispatch, [ref]$ptrDisp)
Write-Output ("COCREATE_IDISPATCH_HR=0x{0:X8} PTR_ZERO={1}" -f $hrDisp, ($ptrDisp -eq [IntPtr]::Zero))
if ($ptrDisp -ne [IntPtr]::Zero) {
    [void][Runtime.InteropServices.Marshal]::Release($ptrDisp)
}

$ptrUnk = [IntPtr]::Zero
$hrUnk = [ShellProbeNative]::CoCreateInstance([ref]$clsidShellWindows, [IntPtr]::Zero, $clsctxLocalServer, [ref]$iidIUnknown, [ref]$ptrUnk)
Write-Output ("COCREATE_IUNKNOWN_HR=0x{0:X8} PTR_ZERO={1}" -f $hrUnk, ($ptrUnk -eq [IntPtr]::Zero))
if ($ptrUnk -ne [IntPtr]::Zero) {
    [void][Runtime.InteropServices.Marshal]::Release($ptrUnk)
}

try {
    $shell = New-Object -ComObject Shell.Application
    $wins = $shell.Windows()
    Write-Output ("SHELLAPP_COUNT={0}" -f $wins.Count)
} catch {
    Write-Output ("SHELLAPP_ERR={0} | {1}" -f $_.Exception.GetType().FullName, $_.Exception.Message)
}

try {
    $shell2 = New-Object -ComObject Shell.Application
    $t = $shell2.GetType()
    $wins2 = $t.InvokeMember('Windows', [Reflection.BindingFlags]::InvokeMethod, $null, $shell2, @())
    Write-Output ("REFLECT_COUNT={0}" -f $wins2.Count)
} catch {
    Write-Output ("REFLECT_ERR={0} | {1}" -f $_.Exception.GetType().FullName, $_.Exception.Message)
}
