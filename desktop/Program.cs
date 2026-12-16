using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

[assembly: AssemblyTitle("CAN Telemetry Demo")]
[assembly: AssemblyProduct("CAN Telemetry Demo")]
[assembly: AssemblyDescription("Offline CAN telemetry engineering walkthrough")]
[assembly: AssemblyVersion("1.0.0.0")]

namespace CanTelemetryDesktop
{
    internal static class Program
    {
        [STAThread]
        private static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new DemoWindow());
        }
    }

    internal sealed class DemoWindow : Form
    {
        private readonly string appDirectory = AppDomain.CurrentDomain.BaseDirectory;
        private readonly string profileDirectory = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "CAN Telemetry Demo", "WebView2");
        private readonly WebView2 browser = new WebView2();
        private readonly ToolStrip toolbar = new ToolStrip();
        private readonly StatusStrip status = new StatusStrip();
        private readonly ToolStripStatusLabel statusText = new ToolStripStatusLabel("Loading offline demo...");
        private bool fullScreen;
        private Rectangle previousBounds;
        private FormWindowState previousState;

        public DemoWindow()
        {
            Text = "CAN Telemetry Demo";
            AutoScaleMode = AutoScaleMode.Dpi;
            Font = new Font("Segoe UI", 9F);
            BackColor = Color.FromArgb(13, 22, 35);
            MinimumSize = new Size(850, 650);
            StartPosition = FormStartPosition.CenterScreen;
            Rectangle available = Screen.PrimaryScreen.WorkingArea;
            Size = new Size(Math.Min(1440, available.Width), Math.Min(1000, available.Height));
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            KeyPreview = true;

            toolbar.GripStyle = ToolStripGripStyle.Hidden;
            toolbar.Padding = new Padding(8, 4, 8, 4);
            toolbar.Items.Add(Button("Home", delegate { NavigateHome(); }));
            toolbar.Items.Add(Button("Full screen (F11)", delegate { ToggleFullScreen(); }));
            toolbar.Items.Add(new ToolStripSeparator());
            toolbar.Items.Add(Button("Save evidence...", delegate { SaveEvidence(); }));
            toolbar.Items.Add(Button("Online demo", delegate {
                Process.Start(new ProcessStartInfo("https://rohitpatel97.github.io/can-vehicle-telemetry/") {
                    UseShellExecute = true
                });
            }));
            toolbar.Items.Add(Button("About", delegate {
                MessageBox.Show(this,
                    "CAN Telemetry Demo\nRohit Patel | Embedded systems portfolio\n\n"
                    + "This app works offline and replays recorded C/C++ host execution. "
                    + "The STM32 adapter tests use HAL/CMSIS mocks.\n\n"
                    + "Physical CAN/UART validation and a complete Cube firmware build remain pending.\n\n"
                    + "F11: full screen. Esc: leave full screen.\n"
                    + "Select a scenario, then use Next or Play to inspect the recorded frames.",
                    "About CAN Telemetry Demo", MessageBoxButtons.OK, MessageBoxIcon.Information);
            }));
            status.Items.Add(statusText);
            status.BackColor = SystemColors.Control;
            status.ForeColor = SystemColors.ControlText;
            browser.Dock = DockStyle.Fill;
            Controls.Add(browser);
            Controls.Add(toolbar);
            Controls.Add(status);
            Shown += InitializeBrowser;
        }

        private static ToolStripButton Button(string text, EventHandler action)
        {
            ToolStripButton button = new ToolStripButton(text);
            button.DisplayStyle = ToolStripItemDisplayStyle.Text;
            button.Click += action;
            return button;
        }

        private async void InitializeBrowser(object sender, EventArgs args)
        {
            try
            {
                if (!File.Exists(Path.Combine(appDirectory, "content", "index.html")))
                    throw new FileNotFoundException("The offline demo is missing. Run the desktop installer again.");
                CoreWebView2Environment environment = await CoreWebView2Environment.CreateAsync(
                    null, profileDirectory, null);
                await browser.EnsureCoreWebView2Async(environment);
                browser.CoreWebView2.Settings.IsStatusBarEnabled = false;
                browser.CoreWebView2.WebMessageReceived += delegate(object origin, CoreWebView2WebMessageReceivedEventArgs message)
                {
                    string action = message.TryGetWebMessageAsString();
                    if (action == "toggle-fullscreen" || (fullScreen && action == "exit-fullscreen"))
                        ToggleFullScreen();
                };
                await browser.CoreWebView2.AddScriptToExecuteOnDocumentCreatedAsync(
                    "document.addEventListener('keydown', function(event) {"
                    + "if (event.key === 'F11') {event.preventDefault(); window.chrome.webview.postMessage('toggle-fullscreen');}"
                    + "else if (event.key === 'Escape') {window.chrome.webview.postMessage('exit-fullscreen');}"
                    + "}, true);");
                browser.CoreWebView2.NavigationCompleted += delegate(object origin, CoreWebView2NavigationCompletedEventArgs navigation)
                {
                    statusText.Text = navigation.IsSuccess
                        ? "Offline demo  |  Recorded host execution + HAL mocks  |  F11: full screen"
                        : "Could not load the offline demo: " + navigation.WebErrorStatus;
                };
                NavigateHome();
            }
            catch (Exception error)
            {
                statusText.Text = "Unable to start the demo";
                MessageBox.Show(this, error.Message + "\n\nThis app needs Microsoft Edge WebView2 Runtime and its installed content folder.",
                    "CAN Telemetry Demo", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }

        private void NavigateHome()
        {
            if (browser.CoreWebView2 != null)
                browser.CoreWebView2.Navigate(new Uri(Path.Combine(appDirectory, "content", "index.html")).AbsoluteUri);
        }

        private void SaveEvidence()
        {
            using (SaveFileDialog dialog = new SaveFileDialog())
            {
                dialog.Title = "Save captured telemetry evidence";
                dialog.FileName = "can-telemetry-evidence.json";
                dialog.Filter = "JSON evidence (*.json)|*.json";
                dialog.InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
                dialog.OverwritePrompt = true;
                if (dialog.ShowDialog(this) != DialogResult.OK) return;
                try
                {
                    File.Copy(Path.Combine(appDirectory, "content", "evidence.json"), dialog.FileName, true);
                    statusText.Text = "Evidence saved: " + dialog.FileName;
                }
                catch (Exception error)
                {
                    MessageBox.Show(this, error.Message, "Could not save evidence", MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
            }
        }

        private void ToggleFullScreen()
        {
            if (!fullScreen)
            {
                previousBounds = Bounds;
                previousState = WindowState;
                WindowState = FormWindowState.Normal;
                FormBorderStyle = FormBorderStyle.None;
                Bounds = Screen.FromControl(this).Bounds;
                toolbar.Visible = false;
                status.Visible = false;
                fullScreen = true;
            }
            else
            {
                fullScreen = false;
                FormBorderStyle = FormBorderStyle.Sizable;
                Bounds = previousBounds;
                WindowState = previousState;
                toolbar.Visible = true;
                status.Visible = true;
            }
        }

        protected override bool ProcessCmdKey(ref Message message, Keys keyData)
        {
            if (keyData == Keys.F11 || (fullScreen && keyData == Keys.Escape))
            {
                ToggleFullScreen();
                return true;
            }
            return base.ProcessCmdKey(ref message, keyData);
        }
    }
}
