<#
ai-team-framework:generated

TaskCreated hook - chan tao task neu:
  1. Subject KHONG bat dau bang tag neo vi tri "[gate:N] " hop le (N=1..4), HOAC
  2. Gate cua task > 1 va Gate truoc do (N-1) trong .ai-team/approvals.json chua o
     trang thai 'approved'/'completed', HOAC
  3. Gate cua chinh task nay dang o trang thai 'locked' trong approvals.json.

Day la co che THUC THI, khong phai loi nhac trong CLAUDE.md.

QUY UOC BAT BUOC: MOI task trong framework phai co subject bat dau bang:
    [gate:N] <ten task>
vi du: "[gate:3] Implement authentication service". Day la NGUON DUY NHAT hook doc de
xac dinh gate - schema payload TaskCreated da cong bo KHONG co field "metadata" tuy y,
nen KHONG doc/tin metadata.gate. Task co the tiep tuc ghi metadata.gate qua tool
TaskCreate de phuc vu bao cao noi bo, nhung do KHONG phai nguon enforcement cua hook
nay.

Parse gate bang regex neo o DAU chuoi subject: ^\[gate:(?<gate>[1-4])\]\s+.+$
Khong suy luan gate tu bat ky so nao khac xuat hien trong subject/description. Tag
phai co noi dung ten task theo sau (khong chap nhan subject chi co tag ma khong co
ten task, vd "[gate:3]" hoac "[gate:3]   " khong co gi phia sau).

Input JSON payload (schema TaskCreated da xac nhan qua tai lieu Claude Code hien hanh):
  { "session_id", "cwd", "hook_event_name": "TaskCreated",
    "task_id", "task_subject", "task_description" (tuy chon),
    "teammate_name" (tuy chon), "team_name" (deprecated, khong dung o hook nay) }

Output:
  - Cho tao task: exit 0, khong in gi ra stdout.
  - Chan tao task: ghi ly do ra STDERR, exit 2 (JSON tren stdout se BI BO QUA neu co,
    nen khong in JSON).

Fail mode:
  - Thieu hoac sai dinh dang tag "[gate:N]" => FAIL-CLOSED (chan). Khac voi ban truoc,
    KHONG con fail-open cho task khong gan gate - moi task deu bat buoc phai co tag.
  - Gate > 1 nhung khong doc/parse duoc approvals.json => FAIL-CLOSED (chan).
  - Loi khong luong truoc duoc TRONG CHINH HOOK (vd payload JSON hong hoan toan,
    khong doc duoc cwd) => FAIL-OPEN (cho qua), ghi vao hook-errors.log - day la
    truong hop DUY NHAT fail-open, de tranh hook loi ha tang lam sap ca phien.
#>

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_hook-common.ps1')

$HookName = 'task-created-gate-guard'
$GateTagPattern = '^\[gate:(?<gate>[1-4])\]\s+.+$'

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
    $subject = [string]$payload.task_subject

    Write-HookDiagnosticLog -ProjectDir $projectDir -HookName $HookName -RawPayload $raw

    if (-not $projectDir) { Allow-Silent; return }

    $gateMatch = $null
    if ($subject) { $gateMatch = [regex]::Match($subject, $GateTagPattern) }

    if (-not $gateMatch -or -not $gateMatch.Success) {
        $reason = "Task '$taskId' bi chan tao: subject phai bat dau bang tag '[gate:N] ' voi N tu 1 den 4 (vi du '[gate:3] Ten task'). Subject hien tai: '$subject'."
        Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCreated' -TaskId $taskId -TeammateName $teammateName -Action 'block' -Reason $reason
        Deny-WithStderr -Reason $reason
    }

    $gate = [int]$gateMatch.Groups['gate'].Value
    $approvalsPath = Join-Path $projectDir '.ai-team\approvals.json'

    $approvals = $null
    if (Test-Path $approvalsPath) {
        try {
            $approvals = Get-Content $approvalsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        } catch {
            $reason = "Task '$taskId' thuoc Gate $gate bi chan: khong parse duoc .ai-team\approvals.json ($($_.Exception.Message))."
            Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCreated' -TaskId $taskId -TeammateName $teammateName -Gate $gate -Action 'block' -Reason $reason
            Deny-WithStderr -Reason $reason
        }
    }

    if ($gate -gt 1) {
        if (-not $approvals) {
            $reason = "Task '$taskId' thuoc Gate $gate bi chan: khong tim thay .ai-team\approvals.json de xac nhan Gate $($gate - 1) da duoc Product Owner phe duyet."
            Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCreated' -TaskId $taskId -TeammateName $teammateName -Gate $gate -Action 'block' -Reason $reason
            Deny-WithStderr -Reason $reason
        }

        $priorGate = $gate - 1
        $priorEntry = $null
        if ($approvals.gates) {
            $priorEntry = $approvals.gates | Where-Object { [int]$_.gate -eq $priorGate } | Select-Object -First 1
        }
        if (-not $priorEntry -or ($priorEntry.status -ne 'approved' -and $priorEntry.status -ne 'completed')) {
            $curStatus = '(chua co entry)'
            if ($priorEntry) { $curStatus = $priorEntry.status }
            $reason = "Task '$taskId' thuoc Gate $gate bi chan: Gate $priorGate dang o trang thai '$curStatus', chua 'approved'/'completed'. Chi Product Owner moi duoc phe duyet Gate $priorGate."
            Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCreated' -TaskId $taskId -TeammateName $teammateName -Gate $gate -Action 'block' -Reason $reason
            Deny-WithStderr -Reason $reason
        }
    }

    if ($approvals -and $approvals.gates) {
        $curEntry = $approvals.gates | Where-Object { [int]$_.gate -eq $gate } | Select-Object -First 1
        if ($curEntry -and $curEntry.status -eq 'locked') {
            $reason = "Task '$taskId' bi chan: Gate $gate dang o trang thai 'locked' trong approvals.json."
            Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCreated' -TaskId $taskId -TeammateName $teammateName -Gate $gate -Action 'block' -Reason $reason
            Deny-WithStderr -Reason $reason
        }
    }

    Write-HookAuditLog -ProjectDir $projectDir -HookEvent 'TaskCreated' -TaskId $taskId -TeammateName $teammateName -Gate $gate -Action 'allow'
    Allow-Silent
}
catch {
    Write-HookErrorLog -ProjectDir $projectDir -HookName $HookName -Message ("Loi khong xu ly duoc: {0}" -f $_.Exception.Message)
    Allow-Silent
}
