# A Store update closes the running app. Arrow Keys asks Windows to start it again afterwards.
# Windows Server does not restart apps this way, so this test needs a Windows 10 or 11 runner.
# It registers a temporary test certificate, so it runs only on a disposable hosted runner.
param([Parameter(Mandatory)][string]$Packages)
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
    throw 'Run this update test on a disposable GitHub-hosted Windows runner.'
}
if ((Get-CimInstance Win32_OperatingSystem).ProductType -ne 1) { throw 'Run this update test on Windows 10 or 11, not Windows Server.' }
$old = (Get-ChildItem $Packages -Filter 'ArrowKeys.CI_1.1.2.0_*.msix').FullName
$new = (Get-ChildItem $Packages -Filter 'ArrowKeys.CI_1.1.3.0_*.msix').FullName
Import-Certificate -FilePath (Join-Path $Packages 'ArrowKeys.CI.cer') -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class Restart {
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern int GetApplicationRestartSettings(IntPtr process, StringBuilder commandLine, ref uint size, out uint flags);
    // The flags the process registered with RegisterApplicationRestart, or -1.
    public static long Flags(uint pid) {
        var process = OpenProcess(0x0410, false, pid); // PROCESS_QUERY_INFORMATION | PROCESS_VM_READ
        try {
            uint size = 1024, flags; var line = new StringBuilder(1024);
            return GetApplicationRestartSettings(process, line, ref size, out flags) == 0 ? (long)flags : -1L;
        } finally { CloseHandle(process); }
    }
}
'@

function Wait-ArrowKeys([string]$Folder) {
    for ($i = 0; $i -lt 120; $i++) {
        $found = Get-Process ArrowKeys -ErrorAction SilentlyContinue |
            Where-Object Path -eq (Join-Path $Folder 'ArrowKeys.exe') | Select-Object -First 1
        if ($found) { return $found }
        Start-Sleep -Milliseconds 500
    }
}

Add-AppxPackage -Path $old
$app = Get-AppxPackage -Name ArrowKeys.CI
try {
    Start-Process explorer.exe -ArgumentList ("shell:AppsFolder\{0}!ArrowKeys" -f $app.PackageFamilyName)
    $proc = Wait-ArrowKeys $app.InstallLocation
    if (!$proc) { throw 'Arrow Keys 1.1.2.0 did not start' }
    Start-Sleep -Seconds 2
    # 1 + 2 + 8: restart after an update, not after a crash, a hang or a reboot.
    $flags = [Restart]::Flags([uint32]$proc.Id)
    if ($flags -ne 11) { throw "Expected Arrow Keys to register for restart with flags 11, got $flags" }

    # Windows restarts only apps that ran for at least 60 seconds.
    $running = ((Get-Date) - $proc.StartTime).TotalSeconds
    if ($running -lt 65) { Start-Sleep -Seconds ([math]::Ceiling(65 - $running)) }
    Add-AppxPackage -Path $new -ForceApplicationShutdown
    $app = Get-AppxPackage -Name ArrowKeys.CI
    if ($app.Version -ne '1.1.3.0') { throw "The update did not install, found $($app.Version)" }
    if (!$proc.WaitForExit(30000)) { throw 'The update left the old version running' }
    $updated = Wait-ArrowKeys $app.InstallLocation
    if (!$updated) {
        Get-Process ArrowKeys -ErrorAction SilentlyContinue | Format-Table Id, StartTime, Path -AutoSize | Out-String | Write-Host
        throw 'Arrow Keys did not start again after the update'
    }
    Start-Sleep -Seconds 2
    if (@(Get-Process ArrowKeys -ErrorAction SilentlyContinue).Count -ne 1) { throw 'More than one Arrow Keys runs after the update' }
    Write-Host "Arrow Keys $($app.Version) started again by itself after the update."
} finally {
    Remove-AppxPackage -Package $app.PackageFullName
}
