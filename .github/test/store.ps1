
$ErrorActionPreference='Stop'
function Install-Release($dir) {
    $cer=(Get-ChildItem $dir -Recurse -Filter *.cer)[0].FullName
    $bundle=(Get-ChildItem $dir -Recurse -Filter *.msixbundle)[0].FullName
    Import-Certificate $cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
    Add-AppxPackage $bundle
}
$rk='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
if (!(Test-Path $rk)) { New-Item $rk | Out-Null }
Install-Release AppxPackages
$pk=Get-AppxPackage unchihugo.FluentFlyout
$exe=Join-Path $pk.InstallLocation 'FluentFlyout\FluentFlyout.exe'
$file="$env:LOCALAPPDATA\Packages\$($pk.PackageFamilyName)\LocalState\switch.txt"
$errorsFound=@()
function Test-Switch($mode,$expected) {
    Remove-Item $file -ErrorAction SilentlyContinue
    $proc=Start-Process $exe "--probe-$mode" -PassThru
    if (!$proc.WaitForExit(35000)) { throw "Probe timeout $mode" }
    $line=Get-Content $file -Raw
    $external=(Get-ItemProperty $rk).FluentFlyout
    "$env:VARIANT => $line externalRun=[$external]"
    $script:observation=$line
    if ($line -match 'ERROR') { throw $line }
    if ($env:VARIANT -eq 'native' -and $line -notmatch $expected) { $script:errorsFound+=$line }
}


$taskPath="HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData\$($pk.PackageFamilyName)\FluentFlyoutStartup"
function Check-State($n) {
    $state=(Get-ItemProperty $taskPath).State
    "Windows state=$state expected=$n"
    if ($state -ne $n) { throw "Windows task state mismatch" }
    if ((Get-ItemProperty $rk).FluentFlyout) { throw 'Unexpected Run command' }
}
Test-Switch read 'UI=True interactive=True MSIX=Enabled packageView=\[\]'
Check-State 2
Test-Switch off 'UI=False interactive=True MSIX=Disabled\b'
Check-State 0
Test-Switch read 'UI=False interactive=True MSIX=Disabled\b'
Test-Switch on 'UI=True interactive=True MSIX=Enabled\b'
Check-State 2
Test-Switch return 'UI=False interactive=True MSIX=Disabled\b'
Check-State 0
# Simulate a user decision in Windows on the isolated runner only.
Set-ItemProperty $taskPath State 1
Test-Switch read 'UI=False interactive=False MSIX=DisabledByUser'
Test-Switch on 'UI=False interactive=False MSIX=DisabledByUser'
Check-State 1
Set-ItemProperty $taskPath State 2
Test-Switch read 'UI=True interactive=True MSIX=Enabled\b'
Check-State 2
Set-ItemProperty $rk FluentFlyout $exe
Test-Switch off 'UI=False interactive=True MSIX=Disabled\b'
Test-Switch on 'UI=True interactive=True MSIX=Enabled\b'
if ((Get-ItemProperty $rk).FluentFlyout -ne $exe) { throw 'Existing Run changed' }
if ($errorsFound.Count) { throw "Unexpected states: $errorsFound" }
