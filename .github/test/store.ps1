
$ErrorActionPreference='Stop'
function Install-Release($dir) {
    $cer=(Get-ChildItem $dir -Recurse -Filter *.cer)[0].FullName
    $bundle=(Get-ChildItem $dir -Recurse -Filter *.msixbundle)[0].FullName
    Import-Certificate $cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
    Add-AppxPackage $bundle
}
$rk='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
if (!(Test-Path $rk)) { New-Item $rk | Out-Null }
Install-Release previous
$old=Get-AppxPackage unchihugo.FluentFlyout
$oldExe=Join-Path $old.InstallLocation 'FluentFlyout\FluentFlyout.exe'
Start-Process "shell:AppsFolder\$($old.PackageFamilyName)!App"
Start-Sleep 12
Get-Process FluentFlyout -ErrorAction Stop | Stop-Process -Force
Start-Sleep 2
"before upgrade external=[$((Get-ItemProperty $rk).FluentFlyout)]"
Set-ItemProperty $rk FluentFlyout $oldExe
Install-Release AppxPackages
$pk=Get-AppxPackage unchihugo.FluentFlyout
$exe=Join-Path $pk.InstallLocation 'FluentFlyout\FluentFlyout.exe'
if ([version]$pk.Version -le [version]$old.Version) { throw 'Upgrade failed' }
"upgrade $($old.Version) -> $($pk.Version) oldTargetPresent=$(Test-Path -LiteralPath $oldExe)"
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

Test-Switch read 'MSIX=Enabled'
if ((Get-ItemProperty $rk).FluentFlyout -ne $oldExe) { throw 'Old command changed' }
'case: current path can still launch the app'
Set-ItemProperty $rk FluentFlyout $exe
Test-Switch off 'UI=False .*MSIX=Disabled\b'
if ((Get-ItemProperty $rk).FluentFlyout -ne $exe) { throw 'Active command changed' }
$exe=(Get-ItemProperty $rk).FluentFlyout
Test-Switch read 'UI=False .*MSIX=Disabled\b'
Test-Switch on 'UI=True .*MSIX=Enabled\b'
if ((Get-ItemProperty $rk).FluentFlyout -ne $exe) { throw 'Active command changed' }
'case: external entry removed by test harness'
Remove-ItemProperty $rk FluentFlyout
Test-Switch off 'UI=False .*MSIX=Disabled\b'
Test-Switch read 'UI=False .*MSIX=Disabled\b'
Test-Switch on 'UI=True .*MSIX=Enabled\b'
if ((Get-ItemProperty $rk).FluentFlyout) { throw 'External Run recreated' }
if ($errorsFound.Count) { throw "Unexpected states: $errorsFound" }
