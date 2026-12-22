# Open the installed Store package as the Start menu does and return its process. Explorer can drop a
# launch request on a runner that is still busy signing in, so ask up to three times.
function Start-StoreApp($App) {
    $path = Join-Path $App.InstallLocation 'ArrowKeys.exe'
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        Start-Process explorer.exe -ArgumentList ("shell:AppsFolder\{0}!ArrowKeys" -f $App.PackageFamilyName)
        for ($i = 0; $i -lt 40; $i++) {
            $found = Get-Process ArrowKeys -ErrorAction SilentlyContinue | Where-Object Path -eq $path | Select-Object -First 1
            if ($found) { return $found }
            Start-Sleep -Milliseconds 500
        }
        Write-Host "The packaged app did not start within 20 seconds (attempt $attempt of 3)"
    }
    # Say why, for the next time.
    foreach ($log in 'Microsoft-Windows-AppModel-Runtime/Admin', 'Microsoft-Windows-TWinUI/Operational', 'Application') {
        Get-WinEvent -LogName $log -MaxEvents 8 -ErrorAction SilentlyContinue |
            Format-Table TimeCreated, Id, Message -Wrap | Out-String | Write-Host
    }
    throw 'Packaged app did not start'
}
