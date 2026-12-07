param(
    [int]$PullIntervalSeconds = 60,
    [int]$DebounceSeconds = 3
)

$ErrorActionPreference = "Continue"
$RepoDir = Split-Path -Parent $PSScriptRoot
$SyncScript = Join-Path $PSScriptRoot "sync.ps1"
$PidFile = Join-Path $PSScriptRoot "watch.pid"
$LogFile = Join-Path $PSScriptRoot "sync.log"

# Prevent duplicate watcher instances
if (Test-Path $PidFile) {
    $oldPid = (Get-Content $PidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
    if ($oldPid -and (Get-Process -Id $oldPid -ErrorAction SilentlyContinue)) {
        exit 0
    }
}
Set-Content -Path $PidFile -Value $PID -Encoding ASCII

function Write-WatchLog {
    param([string]$Message)
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Add-Content -Path $LogFile -Value "[$ts] [WATCH] $Message" -Encoding UTF8
}

Write-WatchLog "Watcher started (PID=$PID, PullInterval=${PullIntervalSeconds}s, Debounce=${DebounceSeconds}s)"

# Initial sync on startup
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $SyncScript

$watcher = New-Object System.IO.FileSystemWatcher
$watcher.Path = $RepoDir
$watcher.Filter = "*.*"
$watcher.IncludeSubdirectories = $true
$watcher.NotifyFilter = [System.IO.NotifyFilters]'FileName, LastWrite, DirectoryName, Size'
$watcher.EnableRaisingEvents = $true

$script:dirty = $false
$script:lastChange = Get-Date

$onChange = {
    $path = $Event.SourceEventArgs.FullPath
    if ($path -match '[\\/]\.git([\\/]|$)') { return }
    if ($path -match '[\\/]\.sync[\\/].*\.(log|lock|pid)$') { return }
    $script:dirty = $true
    $script:lastChange = Get-Date
}

$handlers = @(
    Register-ObjectEvent $watcher Changed -Action $onChange
    Register-ObjectEvent $watcher Created -Action $onChange
    Register-ObjectEvent $watcher Deleted -Action $onChange
    Register-ObjectEvent $watcher Renamed -Action $onChange
)

$lastPull = Get-Date

try {
    while ($true) {
        Start-Sleep -Seconds 1
        $now = Get-Date

        if ($script:dirty -and (($now - $script:lastChange).TotalSeconds -ge $DebounceSeconds)) {
            $script:dirty = $false
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $SyncScript
            $lastPull = Get-Date
        } elseif (($now - $lastPull).TotalSeconds -ge $PullIntervalSeconds) {
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $SyncScript
            $lastPull = Get-Date
        }
    }
} finally {
    foreach ($h in $handlers) {
        Unregister-Event -SubscriptionId $h.Id -ErrorAction SilentlyContinue
    }
    $watcher.Dispose()
    Remove-Item $PidFile -ErrorAction SilentlyContinue
}
