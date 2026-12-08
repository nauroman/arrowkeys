# This exercise registers a temporary test certificate only on a disposable hosted runner.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
    throw 'Run this installation test on a disposable GitHub-hosted Windows runner.'
}
$store = (Resolve-Path 'dist/store').Path
$package = (Get-ChildItem $store -Filter 'ArrowKeys.CI_*.msix').FullName
$cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject 'CN=ArrowKeys.CI' -CertStoreLocation Cert:\CurrentUser\My
$public = Join-Path $env:RUNNER_TEMP 'ArrowKeys.CI.cer'
Export-Certificate -Cert $cert -FilePath $public | Out-Null
Import-Certificate -FilePath $public -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
$sdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
$sign = Get-ChildItem $sdk -Directory | Where-Object Name -match '^10\.' | Sort-Object { [version]$_.Name } -Descending |
    ForEach-Object { Join-Path $_.FullName 'x64\signtool.exe' } | Where-Object { Test-Path $_ } | Select-Object -First 1
$update = (Get-ChildItem (Resolve-Path 'dist/store-update') -Filter 'ArrowKeys.CI_*.msix').FullName
& $sign sign /fd SHA256 /sha1 $cert.Thumbprint $package $update
if ($LASTEXITCODE) { throw 'Package signing failed' }
Add-AppxPackage -Path $package
$app = Get-AppxPackage -Name ArrowKeys.CI
if (!$app) { throw 'Package registration failed' }
$appModel = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
$startupTask = Join-Path $appModel "$($app.PackageFamilyName)\ArrowKeysStartup"
try {
    Start-Process explorer.exe -ArgumentList ("shell:AppsFolder\{0}!ArrowKeys" -f $app.PackageFamilyName)
    for ($i = 0; $i -lt 60; $i++) {
        $proc = Get-Process ArrowKeys -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($proc) { break }
        Start-Sleep -Milliseconds 500
    }
    if (!$proc -or $proc.Path -ne (Join-Path $app.InstallLocation 'ArrowKeys.exe')) { throw 'Packaged app did not start' }
    Add-Type -AssemblyName System.Drawing
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public class ProcessWindows {
    delegate bool EnumProc(IntPtr hwnd, IntPtr lParam);
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left,Top,Right,Bottom; }
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc proc, IntPtr lParam);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int max);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr hwnd, StringBuilder text, int max);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hwnd, out Rect rect);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr hwnd, uint msg, IntPtr wParam, string lParam, uint flags, uint timeout, out IntPtr result);
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] static extern IntPtr GetDpiAwarenessContextForProcess(IntPtr process);
    [DllImport("user32.dll")] static extern bool AreDpiAwarenessContextsEqual(IntPtr a, IntPtr b);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern int GetApplicationRestartSettings(IntPtr process, StringBuilder commandLine, ref uint size, out uint flags);
    // The flags the process registered with RegisterApplicationRestart, or the error as text.
    public static string RestartSettings(uint pid) {
        var process = OpenProcess(0x0410, false, pid); // PROCESS_QUERY_INFORMATION | PROCESS_VM_READ
        try {
            uint size = 1024, flags; var line = new StringBuilder(1024);
            int hr = GetApplicationRestartSettings(process, line, ref size, out flags);
            return hr == 0 ? string.Format("flags {0}, command line '{1}'", flags, line) : string.Format("error 0x{0:X8}", hr);
        } finally { CloseHandle(process); }
    }
    // Visible windows with their titles, or every window of one class.
    public static List<IntPtr> Find(uint target, string className, bool visibleOnly) {
        var found = new List<IntPtr>();
        EnumWindows((hwnd, _) => {
            uint pid; GetWindowThreadProcessId(hwnd, out pid);
            if (pid != target || (visibleOnly && !IsWindowVisible(hwnd))) return true;
            var c = new StringBuilder(256); GetClassName(hwnd, c, 256);
            if (className == null || c.ToString() == className) found.Add(hwnd);
            return true;
        }, IntPtr.Zero);
        return found;
    }
    public static string Title(IntPtr hwnd) { var b = new StringBuilder(256); GetWindowText(hwnd, b, 256); return b.ToString(); }
    public static bool IsPerMonitorV2(uint pid) {
        var process = OpenProcess(0x1000, false, pid);
        try { return AreDpiAwarenessContextsEqual(GetDpiAwarenessContextForProcess(process), new IntPtr(-4)); }
        finally { CloseHandle(process); }
    }
}
'@
    Start-Sleep -Seconds 2
    # The Store edition has no window. A script error opens a dialog titled after the executable.
    $titles = @([ProcessWindows]::Find([uint32]$proc.Id, $null, $true) | ForEach-Object { [ProcessWindows]::Title($_) })
    if ($titles -contains 'ArrowKeys.exe') { throw "The Store edition showed a script error at startup: $($titles -join ', ')" }
    if ($titles.Count) { throw "The Store edition opened a window: $($titles -join ', ')" }
    if (![ProcessWindows]::IsPerMonitorV2([uint32]$proc.Id)) { throw 'The Store edition is not per-monitor DPI aware (PerMonitorV2)' }
    Write-Host 'The Store edition runs without a window and is PerMonitorV2 DPI aware.'
    $seen = Join-Path $env:LOCALAPPDATA "Packages\$($app.PackageFamilyName)\LocalState\guide-seen"
    if (!(Test-Path $seen)) { throw 'First-launch marker missing' }
    $state = Get-ItemPropertyValue -LiteralPath $startupTask -Name State
    if ($state -ne 2) { throw "Expected Windows to enable startup after first launch, got state $state" }
    Write-Host 'Windows enabled the startup task on first launch.'

    # Open the tray menu with a left click in light and dark app mode; it must follow the mode.
    $script = @([ProcessWindows]::Find([uint32]$proc.Id, 'AutoHotkey', $false))[0]
    if (!$script) { throw 'Cannot find the Arrow Keys message window' }
    $personalize = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    if (!(Test-Path $personalize)) { New-Item -Path $personalize -Force | Out-Null }
    $oldDpi = [ProcessWindows]::SetThreadDpiAwarenessContext([IntPtr](-4))
    try {
        foreach ($mode in @(@{ Name = 'light'; Light = 1 }, @{ Name = 'dark'; Light = 0 })) {
            Set-ItemProperty -Path $personalize -Name AppsUseLightTheme -Value $mode.Light -Type DWord
            $ignored = [IntPtr]::Zero
            [void][ProcessWindows]::SendMessageTimeout([IntPtr]0xFFFF, 0x1A, [IntPtr]::Zero, 'ImmersiveColorSet', 2, 5000, [ref]$ignored)
            Start-Sleep -Seconds 1
            [void][ProcessWindows]::PostMessage($script, 0x404, [IntPtr]::Zero, [IntPtr]0x202) # tray icon, left button up
            $menu = $null
            for ($i = 0; $i -lt 20 -and !$menu; $i++) {
                Start-Sleep -Milliseconds 250
                $menu = @([ProcessWindows]::Find([uint32]$proc.Id, '#32768', $true))[0]
            }
            if (!$menu) { throw "A left click on the tray icon did not open the menu ($($mode.Name) mode)" }
            Start-Sleep -Milliseconds 500
            $rect = New-Object ProcessWindows+Rect
            [void][ProcessWindows]::GetWindowRect($menu, [ref]$rect)
            $bitmap = [Drawing.Bitmap]::new(($rect.Right - $rect.Left), ($rect.Bottom - $rect.Top))
            $graphics = [Drawing.Graphics]::FromImage($bitmap)
            $graphics.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bitmap.Size)
            $graphics.Dispose()
            $bitmap.Save((Join-Path $store "Menu-$($mode.Name).png"), [Drawing.Imaging.ImageFormat]::Png)
            $total = 0.0; $count = 0
            for ($x = 0; $x -lt $bitmap.Width; $x += 3) {
                for ($y = 0; $y -lt $bitmap.Height; $y += 3) { $total += $bitmap.GetPixel($x, $y).GetBrightness(); $count++ }
            }
            $bitmap.Dispose()
            $brightness = $total / $count
            Write-Host ("Tray menu in {0} mode: {1}x{2}, mean brightness {3:N2}" -f $mode.Name, ($rect.Right - $rect.Left), ($rect.Bottom - $rect.Top), $brightness)
            if (($mode.Light -and $brightness -lt 0.6) -or (!$mode.Light -and $brightness -gt 0.4)) {
                throw "The tray menu does not follow the Windows $($mode.Name) mode"
            }
            [void][ProcessWindows]::PostMessage($menu, 0x100, [IntPtr]0x1B, [IntPtr]::Zero) # Escape
            for ($i = 0; $i -lt 20 -and [ProcessWindows]::Find([uint32]$proc.Id, '#32768', $true).Count; $i++) { Start-Sleep -Milliseconds 250 }
            if ([ProcessWindows]::Find([uint32]$proc.Id, '#32768', $true).Count) { throw 'The tray menu did not close' }
        }
    } finally {
        [void][ProcessWindows]::SetThreadDpiAwarenessContext($oldDpi)
        Set-ItemProperty -Path $personalize -Name AppsUseLightTheme -Value 1 -Type DWord
    }
    $trace = Join-Path $env:RUNNER_TEMP 'cursor-msix.log'
    $probePath = Join-Path $env:RUNNER_TEMP 'ArrowKeys-cursor-probe.exe'
    $probe = Start-Process $probePath -ArgumentList ('msix "{0}"' -f $trace) -PassThru
    if (!$probe.WaitForExit(60000)) { $probe.Kill(); throw 'Packaged cursor test timed out' }
    Get-Content $trace
    if ($probe.ExitCode) { throw 'Packaged cursor test failed' }

    # A Store update closes the running app. Windows restarts it only after 60 seconds of running.
    Write-Host "Restart registration: $([ProcessWindows]::RestartSettings([uint32]$proc.Id))"
    $running = ((Get-Date) - $proc.StartTime).TotalSeconds
    if ($running -lt 65) { Start-Sleep -Seconds ([math]::Ceiling(65 - $running)) }
    Add-AppxPackage -Path $update -ForceApplicationShutdown
    $app = Get-AppxPackage -Name ArrowKeys.CI
    if ($app.Version -ne '1.1.3.0') { throw "The update did not install, found $($app.Version)" }
    if (!$proc.WaitForExit(30000)) { throw 'The update left the old version running' }
    $updated = $null
    for ($i = 0; $i -lt 120 -and !$updated; $i++) {
        Start-Sleep -Milliseconds 500
        $updated = Get-Process ArrowKeys -ErrorAction SilentlyContinue |
            Where-Object Path -eq (Join-Path $app.InstallLocation 'ArrowKeys.exe') | Select-Object -First 1
    }
    if (!$updated) {
        Get-Process ArrowKeys -ErrorAction SilentlyContinue | Format-Table Id, StartTime, Path -AutoSize | Out-String | Write-Host
        Get-WinEvent -LogName 'Microsoft-Windows-AppXDeploymentServer/Operational' -MaxEvents 40 -ErrorAction SilentlyContinue |
            Where-Object TimeCreated -gt $proc.StartTime | Sort-Object TimeCreated |
            ForEach-Object { Write-Host ("{0:HH:mm:ss} {1} {2}" -f $_.TimeCreated, $_.Id, ($_.Message -replace '\s+', ' ')) }
        Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'Microsoft-Windows-RestartManager'; StartTime = $proc.StartTime } -ErrorAction SilentlyContinue |
            ForEach-Object { Write-Host ("{0:HH:mm:ss} RM {1} {2}" -f $_.TimeCreated, $_.Id, ($_.Message -replace '\s+', ' ')) }
        throw 'Arrow Keys did not start again after the update'
    }
    if (@(Get-Process ArrowKeys -ErrorAction SilentlyContinue).Count -ne 1) { throw 'More than one Arrow Keys runs after the update' }
    Write-Host "Arrow Keys started again from $($app.Version) after the update."
} finally {
    Remove-AppxPackage -Package $app.PackageFullName
}
if (Get-AppxPackage -Name ArrowKeys.CI) { throw 'Store package survived uninstall' }
if (Test-Path -LiteralPath $startupTask) { throw 'Store startup task registration survived uninstall' }
if (Get-Process ArrowKeys -ErrorAction SilentlyContinue) { throw 'Store runtime survived uninstall' }
if (Get-StartApps | Where-Object AppID -eq "$($app.PackageFamilyName)!ArrowKeys") { throw 'Store Start registration survived uninstall' }
$removed = Join-Path $env:RUNNER_TEMP 'cursor-removed-msix.log'
$probe = Start-Process $probePath -ArgumentList ('removed "{0}"' -f $removed) -PassThru
if (!$probe.WaitForExit(60000)) { $probe.Kill(); throw 'Post-removal cursor test timed out' }
Get-Content $removed
if ($probe.ExitCode) { throw 'Normal typing was not restored after MSIX removal' }
