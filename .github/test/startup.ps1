param($dir)
$ErrorActionPreference="Stop"
$cer=(Get-ChildItem $dir -Recurse -Filter *.cer)[0].FullName; $msix=(Get-ChildItem $dir -Recurse -Filter *.msixbundle)[0].FullName
Import-Certificate $cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
Add-AppxPackage $msix -EA Stop
$pk=Get-AppxPackage *FluentFlyout*; $app="shell:AppsFolder\$($pk.PackageFamilyName)!App"; $exe="$($pk.InstallLocation)\FluentFlyout\FluentFlyout.exe"; $pk.PackageFullName
$rk='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; if(-not (Test-Path $rk)){ New-Item $rk -Force | Out-Null; 'created missing Run key' }
 $file="$env:LOCALAPPDATA\Packages\$($pk.PackageFamilyName)\LocalState\switch.txt"
$errorsFound=@()
function Test-Switch($mode,$expected) {
    Remove-Item $file -ErrorAction SilentlyContinue
    $proc=Start-Process $exe "--probe-$mode" -PassThru
    if (!$proc.WaitForExit(35000)) { throw "Probe timeout $mode" }
    $line=Get-Content $file -Raw
    $external=(Get-ItemProperty $rk).FluentFlyout
    "$env:VARIANT => $line externalRun=[$external]"
    if ($line -match 'ERROR') { throw $line }
    if ($env:VARIANT -eq 'native' -and $line -notmatch $expected) { $script:errorsFound+=$line }
}
Test-Switch read 'MSIX=Enabled'
Test-Switch off 'UI=False .*MSIX=Disabled\b'
Test-Switch read 'UI=False .*MSIX=Disabled\b'
Test-Switch on 'UI=True .*MSIX=Enabled\b'
Test-Switch read 'UI=True .*MSIX=Enabled\b'
Set-ItemProperty $rk FluentFlyout $exe
'legacy entry seeded'
Test-Switch off 'UI=False .*MSIX=Disabled\b'
Test-Switch read 'UI=False .*MSIX=Disabled\b'
Test-Switch on 'UI=True .*MSIX=Enabled\b'
if ($errorsFound.Count) { throw "Unexpected states: $errorsFound" }