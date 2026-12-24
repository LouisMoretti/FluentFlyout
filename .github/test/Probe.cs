using System;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using Microsoft.Win32;
using Windows.ApplicationModel;
using Windows.Storage;
namespace FluentFlyoutWPF.Pages;
public partial class SystemPage
{
    internal static async Task ProbeAsync(string mode)
    {
        var path = Path.Combine(ApplicationData.Current.LocalFolder.Path, "switch.txt");
        try
        {
            var page = new SystemPage();
            page.RaiseEvent(new RoutedEventArgs(FrameworkElement.LoadedEvent));
            await Task.Delay(1000);
            if (mode == "--probe-on" || mode == "--probe-off")
            {
                page.StartupSwitch.SetCurrentValue(System.Windows.Controls.Primitives.ToggleButton.IsCheckedProperty, mode == "--probe-on");
                page.StartupSwitch_Click(page.StartupSwitch, new RoutedEventArgs());
                await Task.Delay(1500);
            }
            if (mode == "--probe-return")
            {
                var externalTask = await StartupTask.GetAsync("FluentFlyoutStartup");
                externalTask.Disable();
                page.RefreshStartup(null, EventArgs.Empty);
                await Task.Delay(1000);
            }
            var task = await StartupTask.GetAsync("FluentFlyoutStartup");
            using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run");
            File.WriteAllText(path, $"{mode} UI={page.StartupSwitch.IsChecked} interactive={page.StartupSwitch.IsEnabled} MSIX={task.State} packageView=[{key?.GetValue("FluentFlyout")}]");
        }
        catch (Exception ex) { File.WriteAllText(path, "ERROR " + ex); }
        Environment.Exit(0);
    }
}
