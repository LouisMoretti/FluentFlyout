$ErrorActionPreference='Stop'
. .\.github\build-files\StartupMigration.ps1
function Install-Bundle($dir) {
    $cer=(Get-ChildItem $dir -Recurse -Filter *.cer)[0].FullName
    $bundle=(Get-ChildItem $dir -Recurse -Filter *.msixbundle)[0].FullName
    Import-Certificate $cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
    Add-AppxPackage $bundle
}
function Assert-Run($label,$expected) {
    $actual=(Get-ItemProperty $rk).FluentFlyout
    if ($actual -cne $expected -or (Get-ItemProperty $rk).OtherApp -ne 'sentinel') { throw "FAIL $label [$actual]" }
    "PASS $label"
}
$rk='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
if (!(Test-Path $rk)) { New-Item $rk | Out-Null }
Set-ItemProperty $rk OtherApp 'sentinel'
Install-Bundle previous
$old=Get-FluentFlyoutPackage
if (!$old) { throw 'No original package' }
$oldExe=Join-Path $old.InstallLocation 'FluentFlyout\FluentFlyout.exe'
Set-ItemProperty $rk FluentFlyout $oldExe
try { Invoke-FluentFlyoutInstall { throw 'expected install failure' } }
catch { if ($_.Exception.Message -ne 'expected install failure') { throw } }
Assert-Run 'failed install retains old command' $oldExe
# Run the shipping batch command, replacing only the interactive VS wizard.
$stage=New-Item -ItemType Directory -Path 'Installer test\SystemFiles' -Force
Copy-Item .github/build-files/StartupMigration.ps1 'Installer test'
$command=Get-Content .github/build-files/FluentFlyout_Installer.bat | Where-Object { $_ -match 'Invoke-FluentFlyoutInstall' }
if (!$command) { throw 'Missing migration in installer' }
@($command,'exit /b %errorlevel%') | Set-Content "$stage\install-test.bat" -Encoding ascii
$env:TEST_BUNDLE=(Get-ChildItem AppxPackages -Recurse -Filter *.msixbundle)[0].FullName
$cert=(Get-ChildItem AppxPackages -Recurse -Filter *.cer)[0].FullName
Import-Certificate $cert -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
Push-Location $stage
try {
    'param([switch]$SkipLoggingTelemetry); exit 7' | Set-Content Add-AppDevPackage.ps1
    & .\install-test.bat
    if ($LASTEXITCODE -eq 0) { throw 'Wizard failure not propagated' }
    Assert-Run 'batch command handles failed wizard' $oldExe
    'param([switch]$SkipLoggingTelemetry); Add-AppxPackage $env:TEST_BUNDLE -ErrorAction Stop' | Set-Content Add-AppDevPackage.ps1
    & .\install-test.bat
    if ($LASTEXITCODE -ne 0) { throw 'Batch command failed' }
} finally { Pop-Location }
$pk=Get-FluentFlyoutPackage
"Upgrade $($old.Version) -> $($pk.Version)"
if ([version]$pk.Version -le [version]$old.Version) { throw 'Expected upgrade' }
Assert-Run 'upgrade removes exact previous path' $null
$backup=Get-Item 'HKCU:\Software\FluentFlyout\StartupMigration'
$first=@($backup.GetValueNames() | Where-Object { $_.StartsWith($pk.PackageFullName) })
if ($first.Count -ne 1 -or $backup.GetValue($first[0]) -cne $oldExe) { throw 'Backup mismatch' }
'PASS verified backup'
Invoke-FluentFlyoutInstall {}
Assert-Run 'second pass is a no-op' $null
$exe=Join-Path $pk.InstallLocation 'FluentFlyout\FluentFlyout.exe'
foreach ($cmd in @('C:\Portable\FluentFlyout.exe',($exe+' --custom'),('"'+$exe+'" --startup extra'),($exe+'.bak'))) {
    Set-ItemProperty $rk FluentFlyout $cmd
    Invoke-FluentFlyoutInstall {}
    Assert-Run 'unrelated or customized command preserved' $cmd
}
Set-ItemProperty $rk FluentFlyout $exe
Invoke-FluentFlyoutInstall { Set-ItemProperty $rk FluentFlyout 'changed' }
Assert-Run 'concurrent change preserved' 'changed'
foreach ($cmd in @($exe,('"'+$exe+'"'),('"'+$exe+'" --startup'))) {
    Set-ItemProperty $rk FluentFlyout $cmd
    Invoke-FluentFlyoutInstall {}
    Assert-Run 'recognized command removed' $null
}
if ($backup.GetValue($first[0]) -cne $oldExe) { throw 'Backup overwritten' }
'PASS original backup retained after multiple migrations'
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

if ($errorsFound.Count) { throw "Unexpected states: $errorsFound" }
Assert-Run "switch never recreated Run" $null
