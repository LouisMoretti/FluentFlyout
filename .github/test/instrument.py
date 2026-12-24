from pathlib import Path
p=Path("FluentFlyoutWPF/MainWindow.xaml.cs")
s=p.read_text(encoding="utf-8-sig")
anchor="        // display tray icon if enabled"
assert anchor in s
p.write_text(s.replace(anchor, """
        var probe = Environment.GetCommandLineArgs().FirstOrDefault(a => a.StartsWith("--probe-"));
        if (probe != null)
        {
            Dispatcher.InvokeAsync(async () => await Pages.SystemPage.ProbeAsync(probe));
            return;
        }
""" + anchor),encoding="utf-8")
Path("FluentFlyoutWPF/Pages/Probe.cs").write_bytes(Path(".github/test/Probe.cs").read_bytes())

# Distinct package version only on the disposable CI machine.
manifest=Path("FluentFlyoutMSIX/Package.appxmanifest")
manifest.write_bytes(manifest.read_bytes().replace(b'Version="2.18.1.0"',b'Version="2.18.2.0"'))
