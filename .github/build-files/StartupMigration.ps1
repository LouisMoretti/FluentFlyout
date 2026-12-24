# Run from the unpackaged installer, in the installing user's session.
function Get-FluentFlyoutPackage {
    $packages = @(Get-AppxPackage -Name 'unchihugo.FluentFlyout' -ErrorAction Stop |
        Where-Object { $_.PackageFamilyName -eq 'unchihugo.FluentFlyout_69b7b6qge1ahj' })
    if ($packages.Count -eq 1) { return $packages[0] }
}

function Get-FluentFlyoutLegacyEntry {
    $package = Get-FluentFlyoutPackage
    if (!$package) { return }
    $exe = Join-Path $package.InstallLocation 'FluentFlyout\FluentFlyout.exe'
    if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { return }
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Microsoft\Windows\CurrentVersion\Run')
    if (!$key) { return }
    try {
        $value = $key.GetValue('FluentFlyout', $null, 'DoNotExpandEnvironmentNames')
        if ($value -isnot [string] -or $key.GetValueKind('FluentFlyout') -ne 'String') { return }
        if ($value -in @($exe, ('"' + $exe + '"'), ('"' + $exe + '" --startup'))) {
            return $value
        }
    } finally { $key.Dispose() }
}

function Invoke-FluentFlyoutInstall([scriptblock]$Install) {
    $ErrorActionPreference = 'Stop'
    $legacy = $null
    try { $legacy = Get-FluentFlyoutLegacyEntry }
    catch { Write-Warning "Skipping startup migration: $_" }

    & $Install
    if (!$legacy) { return }
    try {
        $package = Get-FluentFlyoutPackage
        if (!$package -or $package.Status -ne 'Ok') { return }
        [xml]$manifest = Get-AppxPackageManifest -Package $package.PackageFullName
        $task = $manifest.SelectSingleNode("//*[local-name()='Extension' and @Category='windows.startupTask']/*[local-name()='StartupTask' and @TaskId='FluentFlyoutStartup']")
        if (!$task) { return }
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Microsoft\Windows\CurrentVersion\Run', $true)
        if (!$key) { return }
        try {
            if ($key.GetValue('FluentFlyout') -cne $legacy -or $key.GetValueKind('FluentFlyout') -ne 'String') { return }
            $backup = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Software\FluentFlyout\StartupMigration')
            try {
                $name = $package.PackageFullName + '-' + [guid]::NewGuid().ToString('N')
                $backup.SetValue($name, $legacy, 'String')
                if ($backup.GetValue($name) -cne $legacy) { return }
            } finally { $backup.Dispose() }
            if ($key.GetValue('FluentFlyout') -ceq $legacy -and $key.GetValueKind('FluentFlyout') -eq 'String') {
                $key.DeleteValue('FluentFlyout', $false)
                Write-Host 'Removed duplicate FluentFlyout startup entry. Backup saved under HKCU\Software\FluentFlyout\StartupMigration.'
            }
        } finally { $key.Dispose() }
    } catch { Write-Warning "Startup migration skipped: $_" }
}
