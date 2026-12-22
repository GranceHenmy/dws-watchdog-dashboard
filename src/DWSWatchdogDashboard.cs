using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

[assembly: System.Reflection.AssemblyTitle("DWS 值守仪表盘")]
[assembly: System.Reflection.AssemblyDescription("DWS 值守仪表盘原生窗口")]
[assembly: System.Reflection.AssemblyCompany("DWS Watchdog")]
[assembly: System.Reflection.AssemblyProduct("DWS 值守仪表盘")]
[assembly: System.Reflection.AssemblyVersion("2.2.0.0")]

internal static class Program
{
    private const string WindowTitle = "DWS 值守仪表盘";
    private static Mutex instanceMutex;

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr FindWindow(string className, string windowName);
    [DllImport("user32.dll")]
    private static extern bool ShowWindow(IntPtr handle, int command);
    [DllImport("user32.dll")]
    private static extern bool SetForegroundWindow(IntPtr handle);
    [DllImport("user32.dll")]
    private static extern bool SetProcessDpiAwarenessContext(IntPtr dpiContext);
    [DllImport("user32.dll")]
    private static extern bool SetProcessDPIAware();

    [STAThread]
    private static void Main()
    {
        try
        {
            // DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
            if (!SetProcessDpiAwarenessContext(new IntPtr(-4))) SetProcessDPIAware();
        }
        catch (EntryPointNotFoundException) { SetProcessDPIAware(); }

        bool created;
        instanceMutex = new Mutex(true, "Local\\DWSWatchdogDashboard.NativeWindow", out created);
        if (!created)
        {
            var existing = FindWindow(null, WindowTitle);
            if (existing != IntPtr.Zero)
            {
                ShowWindow(existing, 9);
                SetForegroundWindow(existing);
            }
            return;
        }

        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new DashboardWindow());
        GC.KeepAlive(instanceMutex);
    }
}

internal sealed class DashboardWindow : Form
{
    private const string DashboardUrl = "http://127.0.0.1:18761/";
    private readonly Label statusLabel;
    private WebView2 browser;

    internal DashboardWindow()
    {
        Text = "DWS 值守仪表盘";
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(1180, 780);
        MinimumSize = new Size(800, 580);
        BackColor = Color.FromArgb(244, 247, 251);
        try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

        statusLabel = new Label
        {
            Dock = DockStyle.Fill,
            Text = "正在启动本地值守仪表盘…",
            TextAlign = ContentAlignment.MiddleCenter,
            Font = new Font("Microsoft YaHei UI", 12F),
            ForeColor = Color.FromArgb(45, 60, 88)
        };
        Controls.Add(statusLabel);
        Shown += async delegate { await InitializeDashboardAsync(); };
    }

    private async Task InitializeDashboardAsync()
    {
        try
        {
            var healthy = await Task.Run(() => EnsureDashboardService());
            if (!healthy) throw new InvalidOperationException("本地仪表盘服务未能启动，请稍后重试。");

            browser = new WebView2 { Dock = DockStyle.Fill };
            var dataFolder = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "DWSWatchdog", "WebView2");
            browser.CreationProperties = new CoreWebView2CreationProperties { UserDataFolder = dataFolder };
            Controls.Add(browser);
            browser.BringToFront();
            await browser.EnsureCoreWebView2Async(null);

            browser.CoreWebView2.Settings.AreDevToolsEnabled = false;
            browser.CoreWebView2.Settings.AreDefaultContextMenusEnabled = false;
            browser.CoreWebView2.Settings.IsStatusBarEnabled = false;
            browser.CoreWebView2.WebMessageReceived += delegate(object sender, CoreWebView2WebMessageReceivedEventArgs e)
            {
                try
                {
                    if (e.TryGetWebMessageAsString() == "start-watch") StartWatchInteractive();
                }
                catch (Exception ex)
                {
                    BeginInvoke(new Action(() => ShowFailure("值守启动失败：" + ex.Message)));
                }
            };
            browser.CoreWebView2.NewWindowRequested += delegate(object sender, CoreWebView2NewWindowRequestedEventArgs e) { e.Handled = true; };
            browser.CoreWebView2.NavigationStarting += delegate(object sender, CoreWebView2NavigationStartingEventArgs e)
            {
                if (!e.Uri.StartsWith(DashboardUrl, StringComparison.OrdinalIgnoreCase)) e.Cancel = true;
            };
            browser.CoreWebView2.Navigate(DashboardUrl);
        }
        catch (WebView2RuntimeNotFoundException)
        {
            ShowFailure("缺少 Microsoft Edge WebView2 Runtime，请安装后重新打开。");
        }
        catch (Exception ex)
        {
            ShowFailure(ex.Message);
        }
    }

    private void ShowFailure(string message)
    {
        statusLabel.Text = message;
        MessageBox.Show(this, message, "DWS 值守仪表盘", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }

    private static bool EnsureDashboardService()
    {
        if (IsHealthy()) return true;
        var startInfo = new ProcessStartInfo
        {
            FileName = "schtasks.exe",
            Arguments = "/Run /TN \"DWS-Watchdog-Dashboard\"",
            UseShellExecute = false,
            CreateNoWindow = true,
            WindowStyle = ProcessWindowStyle.Hidden
        };
        using (var process = Process.Start(startInfo)) process.WaitForExit(5000);
        for (var attempt = 0; attempt < 24; attempt++)
        {
            Thread.Sleep(250);
            if (IsHealthy()) return true;
        }
        return false;
    }

    private static bool IsHealthy()
    {
        try
        {
            var request = (HttpWebRequest)WebRequest.Create(DashboardUrl + "health");
            request.Timeout = 1200;
            request.ReadWriteTimeout = 1200;
            using (var response = (HttpWebResponse)request.GetResponse())
                return response.StatusCode == HttpStatusCode.OK;
        }
        catch { return false; }
    }

    private static void StartWatchInteractive()
    {
        var appDir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);
        var runner = Path.Combine(appDir, "safe-run.ps1");
        if (!File.Exists(runner)) throw new FileNotFoundException("找不到值守启动脚本。", runner);

        var powershell = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),
            "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
        var startInfo = new ProcessStartInfo
        {
            FileName = powershell,
            Arguments = "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" + runner + "\" watch",
            WorkingDirectory = appDir,
            UseShellExecute = false,
            CreateNoWindow = true,
            WindowStyle = ProcessWindowStyle.Hidden
        };
        Process.Start(startInfo);
    }
}
