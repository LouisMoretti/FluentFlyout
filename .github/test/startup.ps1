param($dir)
Add-Type @'
using System;using System.Text;using System.Collections.Generic;using System.Runtime.InteropServices;
public class W{delegate bool P(IntPtr h,IntPtr l);[DllImport("user32.dll")]static extern bool EnumWindows(P p,IntPtr l);[DllImport("user32.dll")]static extern bool IsWindowVisible(IntPtr h);[DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);[DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern int GetWindowText(IntPtr h,StringBuilder s,int n);
public static string L(uint pid){var o=new List<string>();EnumWindows((h,l)=>{uint p;GetWindowThreadProcessId(h,out p);if(p==pid&&IsWindowVisible(h)){var s=new StringBuilder(200);GetWindowText(h,s,200);o.Add("'"+s+"'");}return true;},IntPtr.Zero);return string.Join(" | ",o);}}
'@
Add-Type -A System.Windows.Forms,System.Drawing
New-Item -ItemType Directory shots -Force | Out-Null
$script:i=0
function Show($n){ $script:i++; $q=@(Get-Process FluentFlyout -EA SilentlyContinue); "$n => processes=$($q.Count) windows: $(($q|%{[W]::L($_.Id)}) -join ' || ')"
  try{ $r=[Windows.Forms.SystemInformation]::VirtualScreen; $b=New-Object Drawing.Bitmap $r.Width,$r.Height; $g=[Drawing.Graphics]::FromImage($b); $g.CopyFromScreen(0,0,0,0,$b.Size); $b.Save("$pwd\shots\$script:i.png") }catch{ "no screenshot: $($_.Exception.Message)" } }
$cer=(Get-ChildItem $dir -Recurse -Filter *.cer)[0].FullName; $msix=(Get-ChildItem $dir -Recurse -Filter *.msixbundle)[0].FullName
Import-Certificate $cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
Add-AppxPackage $msix -EA Stop
$pk=Get-AppxPackage *FluentFlyout*; $app="shell:AppsFolder\$($pk.PackageFamilyName)!App"; $exe="$($pk.InstallLocation)\FluentFlyout\FluentFlyout.exe"; $pk.PackageFullName
$rk='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; if(-not (Test-Path $rk)){ New-Item $rk -Force | Out-Null; 'created missing Run key' }
[xml]$manifest=Get-AppxPackageManifest -Package $pk.PackageFullName
$task=$manifest.SelectSingleNode("//*[local-name()='Extension' and @Category='windows.startupTask']")
$marker=$task.GetAttribute('Parameters','http://schemas.microsoft.com/appx/manifest/uap/windows10/10')
"registered task => $($task.OuterXml)"
if ($marker -ne '--startup') { throw 'Missing startup argument in installed manifest' }
# first run shows onboarding, so start once and restart to get a normal state
Start-Process $app; Start-Sleep 12; Show 'very first run'
Get-Process FluentFlyout -EA SilentlyContinue | Stop-Process -Force; Start-Sleep 2
$ErrorActionPreference='Stop'
function Check-Window($label,$expected) {
    Show $label
    $procs=@(Get-Process FluentFlyout)
    if ($procs.Count -ne 1 -or $procs[0].Id -ne $script:primary) { throw 'Primary process changed' }
    $visible=[W]::L($script:primary).Contains("'FluentFlyout'")
    if ($visible -ne $expected) { $script:failures += $label }
}
function Start-Primary {
    Start-Process $app
    Start-Sleep 7
    $script:primary=(Get-Process FluentFlyout).Id
    Check-Window 'primary' $false
}
function Stop-Primary {
    Stop-Process -Id $script:primary -Force
    Start-Sleep 2
}
$script:failures=@()
$fixed=$env:VARIANT -eq 'with-fix'
"clean Run after onboarding => [$((Get-ItemProperty $rk).FluentFlyout)]"
Set-ItemProperty $rk FluentFlyout $exe
Start-Primary
$actual=(Get-ItemProperty $rk).FluentFlyout
"seeded Run after launch => [$actual]"
if ($actual -eq $exe) { Start-Process $exe }
elseif ($actual -eq ('"'+$exe+'" --startup')) { Start-Process $exe '--startup' }
else { throw "Unexpected command: $actual" }
Start-Sleep 5
Check-Window 'replay observed Run' (-not ($fixed -and $actual.EndsWith('--startup')))
Stop-Primary
Start-Process $exe
Start-Sleep 5
$script:primary=(Get-Process FluentFlyout).Id
Check-Window 'Run first' $false
Start-Process $exe $marker
Start-Sleep 5
Check-Window 'explicit startup' (-not $fixed)
Stop-Primary
Remove-ItemProperty $rk FluentFlyout -ErrorAction SilentlyContinue
Start-Primary
"after removal and restart => [$((Get-ItemProperty $rk).FluentFlyout)]"
Start-Process $app
Start-Sleep 5
Check-Window 'manual AppsFolder' $true
if ($script:failures.Count) { throw "Unexpected windows: $script:failures" }