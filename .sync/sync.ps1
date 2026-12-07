param(
    [string]$RepoDir = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"
$SyncDir = Join-Path $RepoDir ".sync"
$LogFile = Join-Path $SyncDir "sync.log"
$LockFile = Join-Path $SyncDir "sync.lock"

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
    $remoteUrl = (& git remote get-url origin 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($remoteUrl)) {
        Write-SyncLog "SKIP: remote 'origin' is not configured yet."
        exit 0
    }

    # Determine current branch
    $branch = (& git rev-parse --abbrev-ref HEAD 2>$null).Trim()
    if ([string]::IsNullOrWhiteSpace($branch) -or $branch -eq "HEAD") {
        $branch = "main"
    }

    # 1. Commit any local changes first
    $status = & git status --porcelain
    if ($status) {
        & git add -A | Out-Null
        $staged = & git diff --cached --name-only
        if ($staged) {
            $hostName = $env:COMPUTERNAME
            $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
            $commitMsg = "sync($hostName): auto-sync rules at $ts"
            & git commit -m $commitMsg 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Write-SyncLog "COMMIT: $commitMsg"
            } else {
                Write-SyncLog "WARN: git commit returned exit code $LASTEXITCODE"
            }
        }
    }

    # 2. Pull remote changes with rebase
    $pullOut = & git pull --rebase --autostash origin $branch 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-SyncLog "ERROR: git pull --rebase failed: $($pullOut -join ' ')"
        if (Test-Path (Join-Path $RepoDir ".git\rebase-merge") -or (Test-Path (Join-Path $RepoDir ".git\rebase-apply"))) {
            & git rebase --abort 2>&1 | Out-Null
            Write-SyncLog "WARN: rebase aborted to keep repo clean; manual merge needed."
        }
        exit 1
    }

    # 3. Push if local is ahead or upstream not yet set
    $ahead = & git rev-list --count "origin/$branch..HEAD" 2>$null
    if ($LASTEXITCODE -ne 0) {
        # Remote branch might not exist yet
        $pushOut = & git push -u origin $branch 2>&1
        if ($LASTEXITCODE -eq 0) {
            Write-SyncLog "PUSH: initialized origin/$branch"
        } else {
            Write-SyncLog "ERROR: git push -u failed: $($pushOut -join ' ')"
            exit 1
        }
    } elseif ([int]$ahead -gt 0) {
        $pushOut = & git push origin $branch 2>&1
        if ($LASTEXITCODE -eq 0) {
            Write-SyncLog "PUSH: pushed $ahead commit(s) to origin/$branch"
        } else {
            Write-SyncLog "ERROR: git push failed: $($pushOut -join ' ')"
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
