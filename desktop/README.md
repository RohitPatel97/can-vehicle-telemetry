# CAN Telemetry Demo for Windows

A native Windows window for the offline engineering walkthrough. Launch **CAN
Telemetry Demo** from the desktop or Start menu. The installed application uses
its own copy of the HTML and captured evidence; it does not need Codex, Python,
a terminal, a local server, or an internet connection to play the demo.

The app presents recorded host execution and HAL/CMSIS mock results. It does
not run the STM32 firmware or connect to a physical CAN bus.

## Install or update

Requirements: 64-bit Windows, Windows PowerShell 5.1+, .NET Framework 4.8, and
Microsoft Edge WebView2 Runtime. The first build downloads a pinned WebView2
SDK package from NuGet and verifies its SHA-256 checksum. No Visual Studio or
.NET SDK is needed; the script uses the Windows .NET Framework C# compiler.

From the repository root, run:

```powershell
.\scripts\install_desktop.ps1
```

This installs the checked-in `demo/index.html` and `demo/evidence.json`. To
install a freshly generated or downloaded matching pair instead, provide its
directory:

```powershell
.\scripts\install_desktop.ps1 -ContentDirectory .\path\to\demo-content
```

The source is `desktop/Program.cs`; the manifest requests normal user privileges.
Installation requires no administrator access. Close the app before rerunning
the installer to update it. Updates are manual, and preserve the WebView2 profile.

## Controls

| Control | Action |
|---|---|
| Home | Reload the installed offline walkthrough |
| Full screen / F11 | Toggle presentation mode |
| Esc | Leave presentation mode |
| Save evidence… | Export the installed capture as a JSON file |
| Online demo | Open the public GitHub Pages demo in the default browser |
| About | Show the app's purpose and validation boundaries |

The scenario list, Next/Previous buttons, Play, Reset, and presenter notes work
the same way as the browser demo. Only **Online demo** needs internet access.

## Installed files

- Application: `%LOCALAPPDATA%\Programs\CAN Telemetry Demo\`
- Desktop shortcut: `CAN Telemetry Demo.lnk`
- Start menu shortcut: `CAN Telemetry Demo.lnk`
- WebView2 profile: `%LOCALAPPDATA%\CAN Telemetry Demo\WebView2\`

The app folder contains the executable, WebView2 libraries and license notices,
offline content, and `installation.json` recording the captured Git revision.
Keep these files together. The source checkout can be moved without affecting
the installed app.

To uninstall, close the app, remove its two shortcuts and application folder,
and optionally remove its WebView2 profile. There is no startup registration
or background service.

## Verification

The Windows build treats compiler warnings as errors. On November 13, 2026,
the installed executable launched in its own window, loaded local `file:///`
content, and displayed the six-scenario walkthrough. The installed HTML and
JSON matched the published capture for commit `79570119f093` byte for byte;
both shortcuts pointed directly to the installed executable.

The underlying viewer has browser verification for all 36 frame decisions,
playback, navigation, and evidence download. Native full-screen and Save dialog
interaction still need a manual smoke check; they are not included in the
browser test results. Physical CAN/UART validation remains pending.
