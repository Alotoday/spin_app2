<#
ai-team-framework:generated

TaskCompleted hook - chan danh dau task hoan thanh neu KHONG tim thay dong checkpoint
hop le, khop CHINH XAC (khong phai substring/tim toan dong) voi task_id trong
.ai-team/task-checkpoints.md.

QUY UOC BAT BUOC dinh dang checkpoint (agent so huu task phai ghi dong nay TRUOC khi
TaskUpdate status=completed):

    - [x] task_id: <exact-id> | owner: <owner> | evidence: <evidence>

Vi du:
    - [x] task_id: 3 | owner: backend-developer | evidence: formatter=pass test=pass build=pass

Hook doc TUNG DONG cua file, khop bang regex NEO O DAU DONG (^- \[x\] task_id: ...),
lay RIENG group 'id', roi so sanh CHINH XAC (ordinal, phan biet hoa/thuong, khong
substring) voi task_id trong payload.

Loi da xac nhan thuc nghiem o ban cu can tranh: dung "$line -match [regex]::Escape($taskId)"
la khop substring BAT KY VI TRI trong dong - task_id ngan (vd "2","3") de khop nham
voi chu so trong ngay thang/gate/ket qua test o dong checkpoint cua task KHAC. Ban moi
CHI so sanh gia tri da duoc TACH RIENG boi group 'id', khong bao gio quet toan dong.

Input JSON payload (schema TaskCompleted da xac nhan qua tai lieu Claude Code hien hanh):
  { "session_id", "cwd", "hook_event_name": "TaskCompleted",
    "task_id", "task_subject", "task_description" (tuy chon),
    "teammate_name" (tuy chon), "team_name" (deprecated, khong dung o hook nay) }

Output:
  - Cho hoan thanh: exit 0, khong in gi ra stdout.
  - Chan hoan thanh: ghi ly do ra STDERR, exit 2 (JSON tren stdout se BI BO QUA neu co,
    nen khong in JSON).

Fail mode:
  - Khong doc duoc task_id tu payload => FAIL-OPEN (khong the kiem tra gi, tranh khoa
    cung ca doi vi loi payload ngoai du kien).
  - Co task_id nhung khong tim thay dong checkpoint khop CHINH XAC (thieu file, thieu
    dong, dong sai dinh dang, hoac owner/evidence de trong) => FAIL-CLOSED (chan).
  - Loi khong luong truoc duoc TRONG CHINH HOOK (exception ngoai du kien) => FAIL-OPEN,
    ghi vao hook-errors.log.
#>

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_hook-common.ps1')
. (Join-Path $PSScriptRoot 'project-root-lib.ps1')

$HookName = 'task-completed-quality-guard'
$CheckpointLinePattern = '^-\s*\[x\]\s*task_id:\s*(?<id>\S+)\s*\|\s*owner:\s*(?<owner>[^|]*?)\s*\|\s*evidence:\s*(?<evidence>.*)$'

$projectDir = $null
$taskId = $null
$teammateName = $null

try {
    $raw = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) { Allow-Silent; return }

    $payload = $raw | ConvertFrom-Json
    $projectDir = [string]$payload.cwd
    $taskId = [string]$payload.task_id
    $teammateName = [string]$payload.teammate_name

    Write-HookDiagnosticLog -ProjectDir $projectDir -HookName $HookName -RawPayload $raw

    if (-not $projectDir -or -not $taskId) { Allow-Silent; return }

    $checkpointPath = Join-Path $projectDir '.ai-team\task-checkpoints.md'
    if (-not (Test-Path $checkpointPath)) {
        $reason = "Task '$taskId' bi chan hoan thanh: khong tim thay .ai-team\task-checkpoints.md, chua co ban ghi kiem tra nao."
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCompleted' -TaskId $taskId -TeammateName $teammateName -Action 'block' -Reason $reason
        Deny-WithStderr -Reason $reason
    }

    $lines = Get-Content $checkpointPath -Encoding UTF8
    $matchedLine = $null
    foreach ($line in $lines) {
        $m = [regex]::Match($line, $CheckpointLinePattern)
        if (-not $m.Success) { continue }
        $lineId = $m.Groups['id'].Value.Trim()
        if ([string]::Equals($lineId, $taskId, [System.StringComparison]::Ordinal)) {
            $matchedLine = $m
        }
    }

    if (-not $matchedLine) {
        $reason = "Task '$taskId' bi chan hoan thanh: khong tim thay dong checkpoint dung dinh dang '- [x] task_id: $taskId | owner: ... | evidence: ...' trong task-checkpoints.md."
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCompleted' -TaskId $taskId -TeammateName $teammateName -Action 'block' -Reason $reason
        Deny-WithStderr -Reason $reason
    }

    $owner = $matchedLine.Groups['owner'].Value.Trim()
    $evidence = $matchedLine.Groups['evidence'].Value.Trim()
    if (-not $owner -or -not $evidence) {
        $reason = "Task '$taskId' bi chan hoan thanh: dong checkpoint khop task_id nhung 'owner' hoac 'evidence' bi de trong."
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCompleted' -TaskId $taskId -TeammateName $teammateName -Action 'block' -Reason $reason
        Deny-WithStderr -Reason $reason
    }

    Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCompleted' -TaskId $taskId -TeammateName $teammateName -Action 'allow'

    # Delta v1.2.1 muc IV/V - checkpoint da xac nhan hop le: neu refresh_mode='checkpoint'
    # va graph dang dirty/missing, kich hoat MOT tien trinh Graphify refresh NEN (khong
    # cho doi, khong bao gio lam cham/chan TaskCompleted). Fail-safe tuyet doi ben trong
    # Invoke-AiTeamGraphifyCheckpointTrigger - boc them try/catch o day de chac chan tuyet
    # doi khong co loi nao tu day lam hong quyet dinh 'allow' da xac dinh o tren.
    try { Invoke-AiTeamGraphifyCheckpointTrigger -ProjectDir $projectDir -HookScriptDir $PSScriptRoot } catch { }

    Allow-Silent
}
catch {
    Write-HookErrorLog -ProjectDir $projectDir -HookName $HookName -Message ("Loi khong xu ly duoc: {0}" -f $_.Exception.Message)
    Allow-Silent
}
