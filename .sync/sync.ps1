param(
    [string]$RepoDir = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Continue"
$SyncDir = Join-Path $RepoDir ".sync"
$LogFile = Join-Path $SyncDir "sync.log"
$LockFile = Join-Path $SyncDir "sync.lock"

function Invoke-Git {
    param([string[]]$ArgsList)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $output = & git @ArgsList 2>&1 | ForEach-Object { "$_" }
        return [PSCustomObject]@{
            ExitCode = $LASTEXITCODE
            Output   = ($output -join " ")
        }
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Write-SyncLog {
    param([string]$Message)
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "[$ts] $Message"
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
    # Keep log file bounded (~200 KB)
    if ((Test-Path $LogFile) -and ((Get-Item $LogFile).Length -gt 204800)) {
        $tail = Get-Content -Path $LogFile -Tail 300 -Encoding UTF8
        Set-Content -Path $LogFile -Value $tail -Encoding UTF8
    }
}

# Acquire exclusive file lock to prevent concurrent git operations
$lockStream = $null
try {
    $lockStream = [System.IO.File]::Open(
        $LockFile,
        [System.IO.FileMode]::OpenOrCreate,
        [System.IO.FileAccess]::ReadWrite,
        [System.IO.FileShare]::None
    )
} catch {
    # Another sync instance is currently running
    exit 0
}

try {
    Push-Location $RepoDir

    # Ensure git repo exists
    if (-not (Test-Path (Join-Path $RepoDir ".git"))) {
        Write-SyncLog "ERROR: $RepoDir is not a git repository."
        exit 1
    }

    # Check if origin remote exists
    $remoteRes = Invoke-Git @("remote", "get-url", "origin")
    if ($remoteRes.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($remoteRes.Output)) {
        Write-SyncLog "SKIP: remote 'origin' is not configured yet."
        exit 0
    }

    # Determine current branch
    $branchRes = Invoke-Git @("rev-parse", "--abbrev-ref", "HEAD")
    $branch = $branchRes.Output.Trim()
    if ([string]::IsNullOrWhiteSpace($branch) -or $branch -eq "HEAD") {
        $branch = "main"
    }

    # 1. Commit any local changes first
    $statusRes = Invoke-Git @("status", "--porcelain")
    if (-not [string]::IsNullOrWhiteSpace($statusRes.Output)) {
        Invoke-Git @("add", "-A") | Out-Null
        $stagedRes = Invoke-Git @("diff", "--cached", "--name-only")
        if (-not [string]::IsNullOrWhiteSpace($stagedRes.Output)) {
            $hostName = $env:COMPUTERNAME
            $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
            $commitMsg = "sync($hostName): auto-sync rules at $ts"
            $commitRes = Invoke-Git @("commit", "-m", $commitMsg)
            if ($commitRes.ExitCode -eq 0) {
                Write-SyncLog "COMMIT: $commitMsg"
            } else {
                Write-SyncLog "WARN: git commit returned exit code $($commitRes.ExitCode): $($commitRes.Output)"
            }
        }
    }

    # 2. Pull remote changes with rebase
    $pullRes = Invoke-Git @("pull", "--rebase", "--autostash", "origin", $branch)
    if ($pullRes.ExitCode -ne 0) {
        Write-SyncLog "ERROR: git pull --rebase failed: $($pullRes.Output)"
        if ((Test-Path (Join-Path $RepoDir ".git\rebase-merge")) -or (Test-Path (Join-Path $RepoDir ".git\rebase-apply"))) {
            Invoke-Git @("rebase", "--abort") | Out-Null
            Write-SyncLog "WARN: rebase aborted to keep repo clean; manual merge needed."
        }
        exit 1
    }

    # 3. Push if local is ahead or upstream not yet set
    $aheadRes = Invoke-Git @("rev-list", "--count", "origin/$branch..HEAD")
    if ($aheadRes.ExitCode -ne 0) {
        $pushRes = Invoke-Git @("push", "-u", "origin", $branch)
        if ($pushRes.ExitCode -eq 0) {
            Write-SyncLog "PUSH: initialized origin/$branch"
        } else {
            Write-SyncLog "ERROR: git push -u failed: $($pushRes.Output)"
            exit 1
        }
    } elseif ([int]$aheadRes.Output.Trim() -gt 0) {
        $aheadCount = [int]$aheadRes.Output.Trim()
        $pushRes = Invoke-Git @("push", "origin", $branch)
        if ($pushRes.ExitCode -eq 0) {
            Write-SyncLog "PUSH: pushed $aheadCount commit(s) to origin/$branch"
        } else {
            Write-SyncLog "ERROR: git push failed: $($pushRes.Output)"
            exit 1
        }
    }
} finally {
    Pop-Location
    if ($lockStream) {
        $lockStream.Close()
        $lockStream.Dispose()
    }
}
