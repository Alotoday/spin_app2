<#
ai-team-framework:generated

Executor Graphify Checkpoint Auto-Refresh (delta v1.2.1, muc VI/VII chi thi trien khai).
KHONG phai PreToolUse hook - day la script THUC THI duoc goi:
  - Tu dong, NEN (background, khong -Wait), boi Invoke-AiTeamGraphifyCheckpointTrigger
    (project-root-lib.ps1) tu ben trong task-completed-quality-guard.ps1, CHI trong
    refresh_mode 'checkpoint' va CHI sau khi checkpoint da duoc xac nhan hop le.
  - Thu cong: '-Action status' de xem trang thai hien tai, KHONG chay refresh gi ca.

An toan thuc thi (muc VI cua chi thi trien khai):
  - KHONG nhan tham so project-root tu agent - luon TU SUY RA tu vi tri vat ly cua chinh
    script ($PSScriptRoot\..\..) roi doi chieu voi AI_TEAM_PROJECT_ROOT da dang ky trong
    .claude/settings.json (Test-AiTeamProjectRootConsistency, giong het project-file-
    guard.ps1) - fail-closed (AUTO_REFRESH_UNAVAILABLE) neu lech.
  - Dung interpreter DA duoc phat hien/xac minh tu luc cai dat (doc truc tiep truong
    'mcpServers.graphify.command' trong .mcp.json cua chinh project - KHONG tu do PATH
    tim lai o runtime).
  - KHONG tu cai/nang cap Graphify (chi goi CLI da co san).
  - KHONG mo network service (chi goi 'extract --code-only', khong --neo4j-push/
    --falkordb-push/--mcp).
  - KHONG chay song song nhieu refresh: khoa file doc quyen tao nguyen tu
    ([System.IO.File]::Open ... FileMode.CreateNew) tai .ai-team/runtime/graphify-refresh.lock
    (project-local runtime state, KHONG nam trong graphify-out - tranh vong dirty voi
    Test-AiTeamGraphifyPathIsDirty). Lock qua han (>30 phut, coi la orphan tu crash) duoc
    tu thu hoi.
  - Timeout huu han cho tien trinh con (mac dinh 300s, tham so -TimeoutSeconds CHI de
    phuc vu test noi bo, khong phai giao dien cong khai cho Product Owner).
  - Capture toan bo stdout/stderr/exit code vao .ai-team/reports/graphify-refresh.log.
  - Tham so duy nhat tu nguoi goi la -Action (refresh|status) - khong nhan bat ky raw
    shell command/path/source noi dung nao tu agent.

Neu KHONG xac dinh duoc mot invocation Graphify local, non-interactive, duoc chinh
package hien tai ho tro (kiem tra qua '<python> -m graphify --help' phai co dong lenh
'extract <path>' + co '--code-only') -> AUTO_REFRESH_UNAVAILABLE, KHONG gia lap, KHONG tu
goi /graphify qua text automation, giu manual/fallback an toan.

QUAN TRONG - vi sao KHONG dung 'graphify update <path>' (da doi tu ban dau, xac nhan
thuc nghiem 2026-07-19 theo yeu cau xac minh cua Product Owner): CLI 'update' KHONG ke
thua pham vi '--code-only' tu lan 'extract' dau tien - no tu quet lai TOAN BO project va
tu them ca node tu file .md/document vao graph (quan sat truc tiep: graph xay bang
'extract --code-only' chi co code node, nhung sau 'update' xuat hien them node
'README.md'/'My Project' kieu 'document' du KHONG dat GEMINI_API_KEY/GOOGLE_API_KEY).
Day la vi pham ranh gioi privacy/scope (muc IX chi thi trien khai: "graph refresh mac
dinh khong index tai lieu ngoai policy"). Vi vay moi refresh (ca lan dau lan gia tang)
DEU dung DUY NHAT 'extract <path> --code-only --out <temp>' roi atomic-swap vao
'graphify-out' that - khong bao gio goi 'update'. Danh doi: moi refresh la 1 lan quet lai
toan bo code (khong tan dung incremental-cache cua chinh Graphify), nhung day la lua chon
dung dan uu tien an toan/dung ranh gioi hon hieu nang (AST-only, khong LLM, khong ton phi
API - chi ton thoi gian CPU cuc bo).

Atomic graph replacement (muc VII): MOI lan refresh (ca lan dau lan gia tang) deu build
vao thu muc tam qua 'extract <path> --code-only --out <temp>' - that su atomic vi khong
bao gio ghi truc tiep len 'graphify-out' dang dung. Sau khi validate PASS: doi ten
'graphify-out' hien co (neu co) sang vi tri backup-tam trong '.ai-team/runtime/', move
ban moi vao dung vi tri, roi xoa backup-tam. Neu validate FAIL hoac loi giua chung khi
swap: phuc hoi ban cu tu backup-tam (neu co), giu graph_dirty=true de thu lai o checkpoint
ke tiep, KHONG bao gio de graph "dang dung tot" bi mat.
#>

[CmdletBinding()]
param(
    [ValidateSet('refresh', 'status')][string]$Action = 'refresh',
    [int]$TimeoutSeconds = 300
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'project-root-lib.ps1')

function Write-GraphifyRefreshLog {
    param([string]$ProjectDir, [string]$Message)
    try {
        if (-not $ProjectDir) { return }
        $dir = Join-Path $ProjectDir '.ai-team\reports'
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Add-Content -Path (Join-Path $dir 'graphify-refresh.log') -Encoding UTF8 `
            -Value ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message)
    } catch { }
}

function Get-LogTail {
    param([string]$Text)
    if (-not $Text) { return '' }
    $t = ($Text -replace '[\r\n]+', ' ')
    if ($t.Length -gt 500) { return $t.Substring($t.Length - 500) }
    return $t
}

function Set-GraphifyState {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot, [Parameter(Mandatory = $true)][scriptblock]$Mutate)
    $statePath = Get-AiTeamGraphifyStatePath -ProjectRoot $ProjectRoot
    if (-not (Test-Path -LiteralPath $statePath)) { return }
    for ($i = 0; $i -lt 5; $i++) {
        try {
            $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
            & $Mutate $state
            ($state | ConvertTo-Json -Depth 10) | Set-Content -Path $statePath -Encoding UTF8
            return
        } catch {
            Start-Sleep -Milliseconds (Get-Random -Minimum 20 -Maximum 80)
        }
    }
}

function Test-GraphifyOutputValid {
    <#
    Muc VII buoc 4 - validate graph.json MOI truoc khi coi la active: ton tai, JSON hop
    le, khong rong bat thuong (0 node). Neu co PreviousGraphPath, tu ap dung mot shrink-
    guard rieng (giam qua nua so node so voi ban truoc -> tu choi) - DOC LAP voi shrink-
    guard noi bo cua chinh Graphify (khong chac CLI 'update' luon ap dung guard do).
    #>
    param([Parameter(Mandatory = $true)][string]$GraphPath, [string]$PreviousGraphPath)
    if (-not (Test-Path -LiteralPath $GraphPath)) {
        return @{ Ok = $false; Reason = "graph.json khong ton tai sau khi refresh: $GraphPath" }
    }
    try {
        $data = Get-Content -LiteralPath $GraphPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        return @{ Ok = $false; Reason = "graph.json moi khong parse duoc JSON: $($_.Exception.Message)" }
    }
    $nodeCount = @($data.nodes).Count
    if ($nodeCount -eq 0) {
        return @{ Ok = $false; Reason = 'graph.json moi co 0 node - coi la ket qua bat thuong, tu choi.' }
    }
    if ($PreviousGraphPath -and (Test-Path -LiteralPath $PreviousGraphPath)) {
        try {
            $prevData = Get-Content -LiteralPath $PreviousGraphPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $prevCount = @($prevData.nodes).Count
            if ($prevCount -gt 0 -and $nodeCount -lt [math]::Ceiling($prevCount * 0.5)) {
                return @{ Ok = $false; Reason = "graph.json moi co $nodeCount node, giam qua nua so voi ban truoc ($prevCount) - coi la bat thuong, tu choi (shrink-guard)." }
            }
        } catch { }
    }
    return @{ Ok = $true; Reason = 'ok' }
}

function ConvertTo-AiTeamProcessArgumentString {
    <#
    Windows PowerShell 5.1 (.NET Framework) - [System.Diagnostics.ProcessStartInfo] KHONG
    co property 'ArgumentList' (chi co tu .NET Core/.NET Standard 2.1 tro len) - BAT BUOC
    dung 'Arguments' dang 1 chuoi da quote dung, giong quy uoc da co san trong
    tests/test-project-file-guard.ps1 (Invoke-PsScript). Wrap TUNG argument trong dau
    ngoac kep (an toan cho path co khoang trang), escape dau ngoac kep noi bo bang '\"'.
    #>
    param([string[]]$Arguments)
    $parts = foreach ($a in $Arguments) {
        $escaped = $a -replace '"', '\"'
        '"' + $escaped + '"'
    }
    return ($parts -join ' ')
}

function Invoke-ProcessWithTimeout {
    <#
    Chay 1 tien trinh con voi timeout huu han, capture stdout/stderr/exit code. Dung
    '.NET Task' (ReadToEndAsync) thay vi Register-ObjectEvent/BeginOutputReadLine - loi da
    XAC NHAN THUC NGHIEM: PowerShell chi "bom" hang doi event cua Register-ObjectEvent
    giua cac lenh trong 1 pipeline TUONG TAC; khi chay doc lap/detached (dung nhu
    graphify-refresh.ps1 duoc Start-Process -WindowStyle Hidden goi), cac event
    OutputDataReceived/ErrorDataReceived co the KHONG duoc xu ly kip => mat gan het
    stdout (quan sat truc tiep: help text ~12KB bi cat con 27 ky tu). ReadToEndAsync()
    la .NET Task thuan, khong phu thuoc PowerShell event pump nen dang tin cay trong moi
    boi canh. Tra ve @{ TimedOut; ExitCode; Stdout; Stderr }.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string[]]$ArgumentList,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory,
        [Parameter(Mandatory = $true)][int]$TimeoutSeconds
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = ConvertTo-AiTeamProcessArgumentString -Arguments $ArgumentList
    $psi.WorkingDirectory = $WorkingDirectory
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    try {
        [void]$proc.Start()
        $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
        $stderrTask = $proc.StandardError.ReadToEndAsync()
        $exited = $proc.WaitForExit($TimeoutSeconds * 1000)
        if (-not $exited) {
            # QUAN TRONG: [Process]::Kill(bool includeChildren) CHI co tu .NET Core 3.0+,
            # KHONG ton tai trong .NET Framework co dien (nen tang thuc cua Windows
            # PowerShell 5.1) - goi se fail-im-lang (khong loi ro rang) va CHI tien trinh
            # con truc tiep bi/khong bi giet, KHONG giet chau (vd cmd.exe -> ping.exe).
            # Loi da xac nhan thuc nghiem: neu chau con song, no giu handle pipe stdout/
            # stderr mo, khien ReadToEndAsync treo cho den khi chau tu thoat (vd het 30s
            # cua 'ping -n 30' du timeout danh cau la 3s). Dung 'taskkill /T /F' (co san
            # tren moi Windows) de giet CA CAY tien trinh mot cach dang tin cay.
            try { & taskkill.exe /PID $proc.Id /T /F 2>$null 1>$null } catch { }
            try { $proc.Kill() } catch { }
            $stdoutPartial = ''
            $stderrPartial = ''
            try { if ($stdoutTask.Wait(3000)) { $stdoutPartial = $stdoutTask.Result } } catch { }
            try { if ($stderrTask.Wait(3000)) { $stderrPartial = $stderrTask.Result } } catch { }
            return @{ TimedOut = $true; ExitCode = -1; Stdout = $stdoutPartial; Stderr = $stderrPartial }
        }
        [void]$stdoutTask.Wait()
        [void]$stderrTask.Wait()
        return @{ TimedOut = $false; ExitCode = $proc.ExitCode; Stdout = $stdoutTask.Result; Stderr = $stderrTask.Result }
    } finally {
        $proc.Dispose()
    }
}

function Finish-Success {
    param([string]$Root, $RunResult, [string]$RunAction)
    Set-GraphifyState -ProjectRoot $Root -Mutate {
        param($s)
        $s.graph_dirty = $false
        $s.dirty_files = @()
        $s.last_refresh_finished_at = (Get-Date -Format o)
        $s.last_refresh_status = 'GRAPH_REFRESHED'
        $s.last_refresh_reason = "Refresh thanh cong ($RunAction)."
        $s.last_refresh_exit_code = $RunResult.ExitCode
    }
    Write-GraphifyRefreshLog -ProjectDir $Root -Message "GRAPH_REFRESHED ($RunAction). exit=$($RunResult.ExitCode) stdout_tail=$(Get-LogTail $RunResult.Stdout) stderr_tail=$(Get-LogTail $RunResult.Stderr)"
    Write-Output (@{ status = 'GRAPH_REFRESHED'; action = $RunAction; exit_code = $RunResult.ExitCode } | ConvertTo-Json -Compress)
}

function Finish-Failed {
    param([string]$Root, $RunResult, [string]$Reason)
    $timeoutNote = ''
    if ($RunResult.TimedOut) { $timeoutNote = ' (TIMEOUT)' }
    Set-GraphifyState -ProjectRoot $Root -Mutate {
        param($s)
        $s.last_refresh_finished_at = (Get-Date -Format o)
        $s.last_refresh_status = 'GRAPH_REFRESH_FAILED'
        $s.last_refresh_reason = "$Reason$timeoutNote"
        $s.last_refresh_exit_code = $RunResult.ExitCode
        # graph_dirty giu nguyen $true - se thu lai o checkpoint ke tiep (muc VII buoc 6).
    }
    Write-GraphifyRefreshLog -ProjectDir $Root -Message "GRAPH_REFRESH_FAILED: $Reason$timeoutNote exit=$($RunResult.ExitCode) stdout_tail=$(Get-LogTail $RunResult.Stdout) stderr_tail=$(Get-LogTail $RunResult.Stderr)"
    Write-Output (@{ status = 'GRAPH_REFRESH_FAILED'; reason = "$Reason$timeoutNote"; exit_code = $RunResult.ExitCode } | ConvertTo-Json -Compress)
}

function Finish-Unavailable {
    param([string]$Root, [string]$Reason)
    Set-GraphifyState -ProjectRoot $Root -Mutate {
        param($s)
        $s.last_refresh_finished_at = (Get-Date -Format o)
        $s.last_refresh_status = 'AUTO_REFRESH_UNAVAILABLE'
        $s.last_refresh_reason = $Reason
        $s.last_refresh_exit_code = $null
    }
    Write-GraphifyRefreshLog -ProjectDir $Root -Message "AUTO_REFRESH_UNAVAILABLE: $Reason"
    Write-Output (@{ status = 'AUTO_REFRESH_UNAVAILABLE'; reason = $Reason } | ConvertTo-Json -Compress)
}

function Finish-Skipped {
    param([string]$Root, [string]$Reason)
    Write-GraphifyRefreshLog -ProjectDir $Root -Message "GRAPH_REFRESH_SKIPPED: $Reason"
    Write-Output (@{ status = 'GRAPH_REFRESH_SKIPPED'; reason = $Reason } | ConvertTo-Json -Compress)
}

$projectDir = $null
try {
    $projectDir = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $consistency = Test-AiTeamProjectRootConsistency -HookScriptDir $PSScriptRoot -ProjectDir $projectDir
    if (-not $consistency.Ok) {
        Write-Output (@{ status = 'AUTO_REFRESH_UNAVAILABLE'; reason = "Project root khong hop le - fail-closed: $($consistency.Reason)" } | ConvertTo-Json -Compress)
        exit 1
    }
    $root = $consistency.RegisteredRoot

    $statePath = Get-AiTeamGraphifyStatePath -ProjectRoot $root
    if (-not (Test-Path -LiteralPath $statePath)) {
        Write-Output (@{ status = 'disabled'; reason = 'Graphify chua duoc cau hinh cho project nay (khong co .ai-team/graphify-state.json).' } | ConvertTo-Json -Compress)
        exit 0
    }

    if ($Action -eq 'status') {
        $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $graphStatus = Get-AiTeamGraphifyGraphStatus -ProjectRoot $root
        Write-Output (@{
            refresh_mode = $state.refresh_mode; graph_dirty = $state.graph_dirty
            graph_status = $graphStatus.Status; last_refresh_status = $state.last_refresh_status
            last_refresh_reason = $state.last_refresh_reason
        } | ConvertTo-Json -Compress)
        exit 0
    }

    $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$state.refresh_mode -eq 'disabled') {
        Finish-Skipped -Root $root -Reason 'refresh_mode=disabled'
        exit 0
    }

    $graphPath = Join-Path $root 'graphify-out\graph.json'
    $graphMissing = -not (Test-Path -LiteralPath $graphPath)
    $isDirty = [bool]$state.graph_dirty
    $isStale = $false
    if (-not $graphMissing -and -not $isDirty) {
        # QUAN TRONG: phai kiem tra CA GRAPH_STALE (mtime that su cu hon), khong chi
        # graph_dirty - da xac nhan thuc nghiem khoang trong: neu chi kiem tra dirty flag,
        # truong hop graph bi stale nhung dirty-tracking khong ghi nhan duoc (vd source
        # bi sua ngoai Claude Code) se bi script nay TU SKIP ngay ca khi
        # Invoke-AiTeamGraphifyCheckpointTrigger da quyet dinh dung spawn (2 noi phai dong
        # bo cung 1 dieu kien, khong chi mot ben).
        $freshnessCheck = Get-AiTeamGraphifyGraphStatus -ProjectRoot $root
        $isStale = ($freshnessCheck.Status -eq 'GRAPH_STALE')
    }
    if (-not $graphMissing -and -not $isDirty -and -not $isStale) {
        Finish-Skipped -Root $root -Reason 'Graph khong dirty va khong stale, khong can refresh.'
        exit 0
    }

    $quarantineRoot = Join-Path $root '.ai-team\quarantine'
    if (Test-Path -LiteralPath $quarantineRoot) {
        $pendingOrProcessing = @(Get-ChildItem -LiteralPath $quarantineRoot -Recurse -File -Include 'pending.json', 'processing.json' -ErrorAction SilentlyContinue)
        if ($pendingOrProcessing.Count -gt 0) {
            Finish-Skipped -Root $root -Reason "Co $($pendingOrProcessing.Count) structured operation dang pending/processing."
            exit 0
        }
    }

    $runtimeDir = Join-Path $root '.ai-team\runtime'
    if (-not (Test-Path $runtimeDir)) { New-Item -ItemType Directory -Path $runtimeDir -Force | Out-Null }
    $lockPath = Join-Path $runtimeDir 'graphify-refresh.lock'
    if (Test-Path -LiteralPath $lockPath) {
        $lockAge = (Get-Date) - (Get-Item -LiteralPath $lockPath).LastWriteTime
        if ($lockAge.TotalMinutes -lt 30) {
            Finish-Skipped -Root $root -Reason 'Refresh khac dang chay (lock con hieu luc).'
            exit 0
        }
        Write-GraphifyRefreshLog -ProjectDir $root -Message 'Lock qua han (>30 phut) - coi la orphan tu crash, tu thu hoi.'
        Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue
    }

    $lockHandle = $null
    try {
        $lockHandle = [System.IO.File]::Open($lockPath, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        $lockBytes = [System.Text.Encoding]::UTF8.GetBytes("pid=$PID`nstarted=$(Get-Date -Format o)")
        $lockHandle.Write($lockBytes, 0, $lockBytes.Length)
        $lockHandle.Flush()
    } catch {
        Finish-Skipped -Root $root -Reason 'Khong claim duoc lock (co refresh khac vua bat dau gan nhu dong thoi).'
        exit 0
    }

    try {
        # Muc 5 xac minh: ghi GRAPH_REFRESHING vao CHINH state file (khong chi log) ngay
        # khi bat dau - de bat ky lan doc trang thai nao (vd task tiep theo) trong luc dang
        # chay deu thay dung "dang refresh", khong phai trang thai cu tu lan truoc.
        Set-GraphifyState -ProjectRoot $root -Mutate {
            param($s)
            $s.last_refresh_started_at = (Get-Date -Format o)
            $s.last_refresh_status = 'GRAPH_REFRESHING'
            $s.last_refresh_reason = $null
        }
        Write-GraphifyRefreshLog -ProjectDir $root -Message 'GRAPH_REFRESHING: bat dau'

        $mcpPath = Join-Path $root '.mcp.json'
        $pythonPath = $null
        if (Test-Path -LiteralPath $mcpPath) {
            try {
                $mcp = Get-Content -LiteralPath $mcpPath -Raw -Encoding UTF8 | ConvertFrom-Json
                $pythonPath = [string]$mcp.mcpServers.graphify.command
            } catch { $pythonPath = $null }
        }
        if (-not $pythonPath -or -not (Test-Path -LiteralPath $pythonPath)) {
            Finish-Unavailable -Root $root -Reason "Khong tim thay interpreter da xac minh trong .mcp.json (mcpServers.graphify.command) - khong tu do tim lai qua PATH o runtime."
            return
        }

        # Capability probe - CHI can 'extract <path>' + '--code-only' (KHONG con kiem tra
        # 'update' - khong bao gio goi lenh do nua, xem ly do o dau file).
        $helpResult = Invoke-ProcessWithTimeout -FilePath $pythonPath -ArgumentList @('-m', 'graphify', '--help') -WorkingDirectory $root -TimeoutSeconds 20
        $helpText = $helpResult.Stdout + "`n" + $helpResult.Stderr
        $supportsExtract = ($helpText -match 'extract\s+<path>') -and ($helpText -match '--code-only')
        if (-not $supportsExtract) {
            Finish-Unavailable -Root $root -Reason "Package Graphify hien tai khong ho tro non-interactive 'extract <path> --code-only' (kiem tra qua '--help')."
            return
        }

        # MOI refresh (lan dau lan gia tang) deu build vao thu muc tam qua
        # 'extract --code-only --out <temp>' roi atomic-swap - KHONG bao gio goi 'update'
        # (xac nhan thuc nghiem: 'update' khong ke thua --code-only, tu them node document).
        $previousGraphPath = $null
        if (-not $graphMissing) { $previousGraphPath = $graphPath }

        $tempOut = Join-Path $runtimeDir ("graphify-build-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $tempOut -Force | Out-Null
        $runResult = Invoke-ProcessWithTimeout -FilePath $pythonPath -ArgumentList @('-m', 'graphify', 'extract', $root, '--code-only', '--out', $tempOut) -WorkingDirectory $root -TimeoutSeconds $TimeoutSeconds
        $newGraphPath = Join-Path $tempOut 'graphify-out\graph.json'
        $valid = Test-GraphifyOutputValid -GraphPath $newGraphPath -PreviousGraphPath $previousGraphPath
        if ($runResult.TimedOut -or $runResult.ExitCode -ne 0 -or -not $valid.Ok) {
            Remove-Item -LiteralPath $tempOut -Recurse -Force -ErrorAction SilentlyContinue
            $failReason = $valid.Reason
            if ($runResult.TimedOut) { $failReason = "Vuot qua timeout ${TimeoutSeconds}s khi chay 'extract --code-only'." }
            elseif ($runResult.ExitCode -ne 0) { $failReason = "'extract --code-only' tra ve exit code $($runResult.ExitCode)." }
            Finish-Failed -Root $root -RunResult $runResult -Reason $failReason
            return
        }

        # Atomic swap: doi ten 'graphify-out' hien co (neu co) sang backup-tam TRUOC khi
        # move ban moi vao - dam bao graph cu KHONG BAO GIO mat neu co loi xay ra giua
        # chung (vd process bi crash o giua 2 lan Move-Item).
        $destOut = Join-Path $root 'graphify-out'
        $swapBackup = $null
        if (Test-Path -LiteralPath $destOut) {
            $swapBackup = Join-Path $runtimeDir ("graphify-out-old-" + [guid]::NewGuid().ToString('N'))
            Move-Item -LiteralPath $destOut -Destination $swapBackup -Force
        }
        try {
            Move-Item -LiteralPath (Join-Path $tempOut 'graphify-out') -Destination $destOut -Force
        } catch {
            if ($swapBackup -and (Test-Path -LiteralPath $swapBackup) -and -not (Test-Path -LiteralPath $destOut)) {
                Move-Item -LiteralPath $swapBackup -Destination $destOut -Force -ErrorAction SilentlyContinue
                $swapBackup = $null
            }
            Remove-Item -LiteralPath $tempOut -Recurse -Force -ErrorAction SilentlyContinue
            Finish-Failed -Root $root -RunResult $runResult -Reason "Loi khi atomic-swap graphify-out: $($_.Exception.Message)"
            return
        }
        if ($swapBackup -and (Test-Path -LiteralPath $swapBackup)) { Remove-Item -LiteralPath $swapBackup -Recurse -Force -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath $tempOut -Recurse -Force -ErrorAction SilentlyContinue

        $actionLabel = 'extract --code-only (lan dau)'
        if (-not $graphMissing) { $actionLabel = 'extract --code-only (refresh, atomic swap)' }
        Finish-Success -Root $root -RunResult $runResult -RunAction $actionLabel
    } finally {
        try { if ($lockHandle) { $lockHandle.Close() } } catch { }
        Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue
    }
}
catch {
    Write-GraphifyRefreshLog -ProjectDir $projectDir -Message ("GRAPH_REFRESH_FAILED: loi khong xu ly duoc: {0}" -f $_.Exception.Message)
    Write-Output (@{ status = 'GRAPH_REFRESH_FAILED'; reason = $_.Exception.Message } | ConvertTo-Json -Compress)
    exit 1
}
