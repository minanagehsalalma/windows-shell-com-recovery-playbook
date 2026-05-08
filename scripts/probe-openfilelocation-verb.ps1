param(
    [string]$TargetPath = 'C:\Windows\notepad.exe'
)

$shortcutPath = Join-Path $env:TEMP 'shell_com_probe_target.lnk'
$wsh = New-Object -ComObject WScript.Shell
$shortcut = $wsh.CreateShortcut($shortcutPath)
$shortcut.TargetPath = $TargetPath
$shortcut.Save()

$shell = New-Object -ComObject Shell.Application
$namespace = $shell.Namespace((Split-Path $shortcutPath))
$item = $namespace.ParseName((Split-Path $shortcutPath -Leaf))

if (-not $item) {
    throw "Failed to resolve shortcut item: $shortcutPath"
}

$verb = $item.Verbs() | Where-Object { $_.Name -like '*file locat*' } | Select-Object -First 1
if (-not $verb) {
    Write-Output 'OPENFILELOCATION_VERB_NOT_FOUND'
    exit 1
}

try {
    $verb.DoIt()
    Write-Output 'OPENFILELOCATION_DOIT_OK'
} catch {
    Write-Output ('OPENFILELOCATION_DOIT_ERR=0x{0:X8} | {1}' -f $_.Exception.HResult, $_.Exception.Message)
    exit 2
}
