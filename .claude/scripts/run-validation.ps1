<#
ai-team-framework:generated

run-validation.ps1 - Runner/wrapper dung chung cho validation command (v1.2.2 Phase 2,
muc II/III chi thi trien khai). KHONG phai hook - la script THUC THI duoc Team Lead/agent
tu goi qua Bash tool:

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "<project_root>\.claude\scripts\run-validation.ps1" -Label test

An toan thuc thi (bat buoc theo chi thi Phase 2 muc II - KHONG tu chon cach nguy hiem):

  - CHI nhan '-Label' (ten field trong validation-commands.json, vd 'format'/'analyze'/
    'test'/'build_debug'/'syntax_check'/'setup') - KHONG co tham so '-Command' hay bat ky
    kieu nhan chuoi lenh tuy y nao tu nguoi goi. Lenh THUC SU duoc thuc thi luon duoc tra
    ve tu '.claude/validation-commands.json' cua chinh du an dich (file cau hinh, khong
    phai input tu agent) - day khong phai mot "generic shell tunnel".
  - KHONG dung Invoke-Expression. KHONG dung 'cmd /c'. KHONG dung 'powershell -Command'
    voi chuoi lenh. Thuc thi truc tiep qua [System.Diagnostics.Process] voi FileName/
    Arguments da tokenize tuong minh tu truoc - khong bao gio di qua bat ky shell parser
    nao o giua.
  - Tokenize (ConvertTo-AiTeamCommandTokens) TU CHOI (throw) neu command con chua ky tu
    chi co y nghia khi di qua shell (';','|','&','`','$(','>','<') - lop phong thu bo
    sung (defense-in-depth): command da duoc installer loc dangerous pattern luc sinh
    permission.allow (ConvertTo-SafeBashAllowRule trong installer/lib/common.ps1), nhung
    khong dam bao van dung neu Product Owner tu sua tay validation-commands.json sau nay.
  - Project root TU SUY RA tu vi tri vat ly cua chinh script (Test-AiTeamProjectRootConsistency,
    dung chung voi graphify-refresh.ps1/project-file-guard.ps1), doi chieu voi
    AI_TEAM_PROJECT_ROOT da dang ky trong .claude/settings.json - fail-closed neu lech.
    Tien trinh con LUON chay voi WorkingDirectory = project root DA XAC MINH nay - khong
    bao gio phu thuoc $PWD cua tien trinh goi (Bash tool co the dang o thu muc bat ky).
  - Day KHONG phai duong vong qua Safe Autopilot: script nay khong tao/sua/xoa/di chuyen
    file/thu muc san pham - chi thuc thi 1 lenh validation da duoc cau hinh san (format/
    analyze/test/build) va ghi log. Khong dung structured action, khong goi
    project-file-guard.ps1.

  STRUCTURED COMMAND SCHEMA (v1.2.2 Phase 3, muc II/III chi thi): field trong
  validation-commands.json co the la OBJECT { id, label, category, executable,
  arguments[], working_directory, timeout_seconds } thay vi string. Duong nay KHONG
  tokenize (khong can regex tach token) - executable/arguments da tach san tu JSON,
  loai bo hoan toan rui ro string-splitting. Day la cach chinh thuc de cau hinh command
  dang duong dan tuong doi (vd Laravel/WordPress vendor/bin/* - xem bao cao Phase 3 muc
  IV, da xac minh thuc nghiem 'executable: php, arguments: [vendor/bin/pint]' hoat dong
  dung tren Windows, khong can .bat companion). String legacy (Phase 2) TIEP TUC duoc ho
  tro nguyen ven cho command an toan dang bare-PATH (vd 'flutter test') - khong pha
  project v1.2.1/template cu. Command dang duong dan tuong doi o CA HAI dang (string
  hoac structured voi 'executable' tu no la duong dan tuong doi - cau hinh sai) deu tra
  ve VALIDATION_UNSUPPORTED_COMMAND_SHAPE, khong doan cach thuc thi.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Label,
    [int]$TimeoutSeconds = 900,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\hooks\project-root-lib.ps1')

$script:MaxTailLines = 100
$script:MaxTailBytes = 32768
$script:ValidCommandCategories = @('targeted_test', 'full_test', 'analyze', 'lint', 'format_check', 'build', 'security_check', 'custom_validation')

function ConvertTo-AiTeamProcessArgumentString {
    <#
    Sao chep tu graphify-refresh.ps1 (KHONG sua file do - Phase 2 muc VII yeu cau khong
    dung den Graphify refresh mechanism). Windows PowerShell 5.1 (.NET Framework) khong
    co ProcessStartInfo.ArgumentList (chi tu .NET Core/.NET Standard 2.1) - bat buoc dung
    'Arguments' dang 1 chuoi da tu quote dung. Wrap tung argument trong dau ngoac kep, an
    toan cho path co khoang trang, escape dau ngoac kep noi bo.
    #>
    param([string[]]$Arguments)
    $parts = foreach ($a in $Arguments) {
        $escaped = $a -replace '"', '\"'
        '"' + $escaped + '"'
    }
    return ($parts -join ' ')
}

function Resolve-AiTeamExecutablePath {
    <#
    LOI THAT DA PHAT HIEN QUA PILOT TEST THUC NGHIEM (v1.2.2 Phase 4): Windows
    CreateProcess (qua .NET [System.Diagnostics.Process]::Start voi UseShellExecute=$false)
    KHONG tu dong ap dung PATHEXT nhu cmd.exe/PowerShell call operator '&' khi FileName la
    ten lenh KHONG co duoi mo rong (vd 'flutter') va lenh do thuc ra la '.bat'/'.cmd'
    (khong phai '.exe') - xac nhan truc tiep: 'flutter analyze' tren pilot that fail voi
    "The system cannot find the file specified" du 'flutter' co tren PATH, vi Flutter SDK
    tren Windows chi co 'flutter.bat' (khong co 'flutter.exe'). Anh huong tiem tang: bat
    ky bare command nao thuc ra la .bat/.cmd tren Windows (flutter, npm, npx, yarn, ...).

    Khac phuc: dung 'Get-Command -CommandType Application' (CHI tim file thuc thi THAT
    tren dia qua PATH+PATHEXT, khong phai alias/function/cmdlet PowerShell - khong di qua
    shell) de tu resolve dung file (dung duoi, dung thu tu PATHEXT) TRUOC khi goi
    Process.Start - "gia lap" chinh xac hanh vi PATHEXT ma van khong can shell that.

    Path da tuyet doi thi giu nguyen (khong resolve lai). Khong resolve duoc (khong tren
    PATH voi bat ky duoi PATHEXT nao) -> tra ve nguyen $ExecutableToken de Process.Start
    tu bao loi ro rang nhu cu, khong che giau.
    #>
    param([Parameter(Mandatory = $true)][string]$ExecutableToken)
    if ([System.IO.Path]::IsPathRooted($ExecutableToken)) { return $ExecutableToken }
    $cmd = Get-Command -Name $ExecutableToken -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd -and $cmd.Source) { return $cmd.Source }
    return $ExecutableToken
}

function Invoke-ProcessWithTimeout {
    <#
    Sao chep tu graphify-refresh.ps1 (cung ly do tren). Dung '.NET Task' (ReadToEndAsync)
    thay vi Register-ObjectEvent/BeginOutputReadLine - da xac nhan thuc nghiem: PowerShell
    chi "bom" hang doi event giua cac lenh trong 1 pipeline TUONG TAC, khong dang tin cay
    khi script chay doc lap. 'taskkill /T /F' de giet CA CAY tien trinh khi timeout
    ([Process]::Kill(bool) khong ton tai tren .NET Framework, chi giet duoc tien trinh
    truc tiep, khong giet duoc tien trinh chau).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string[]]$ArgumentList,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory,
        [Parameter(Mandatory = $true)][int]$TimeoutSeconds
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Resolve-AiTeamExecutablePath -ExecutableToken $FilePath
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

function ConvertTo-AiTeamCommandTokens {
    <#
    Tokenize 1 command string tu validation-commands.json thanh argv array, ho tro doan
    trong dau ngoac kep don gian. TU CHOI (throw) neu command chua ky tu chi co y nghia
    khi di qua shell - lop phong thu bo sung, KHONG phai co che loc chinh (co che chinh
    la ConvertTo-SafeBashAllowRule luc installer sinh permission.allow).

    QUAN TRONG (bug da phat hien va sua thuc nghiem luc viet Phase 2): PowerShell tu
    "unwrap" mot array 1 phan tu thanh scalar khi function tra ve qua pipeline/'return'
    binh thuong - voi command 1-token (vd './vendor/bin/pint', khong co tham so), ket
    qua se bi xep thanh CHUOI (khong phai array 1 phan tu), khien '$result[0]' o noi goi
    tra ve KY TU DAU TIEN cua chuoi thay vi ca chuoi ('.' thay vi './vendor/bin/pint') -
    loi im lang, khong throw, rat de bo sot. Khac phuc bang 'Write-Output -NoEnumerate'
    (KHONG dung 'return $tokens' hay ',$tokens' - ca hai deu KHONG xu ly dung dong thoi ca
    truong hop 1 phan tu LAN nhieu phan tu).
    #>
    param([Parameter(Mandatory = $true)][string]$CommandLine)
    $shellOnlyPatterns = @(';', '\|', '&', '`', '\$\(', '>', '<', "`r", "`n")
    foreach ($p in $shellOnlyPatterns) {
        if ($CommandLine -match $p) {
            throw "Command chua ky tu chi co y nghia khi di qua shell ('$p') - tu choi thuc thi truc tiep (khong shell)."
        }
    }
    $tokenMatches = [regex]::Matches($CommandLine, '"([^"]*)"|(\S+)')
    $tokens = New-Object System.Collections.Generic.List[string]
    foreach ($m in $tokenMatches) {
        if ($m.Groups[1].Success) { $tokens.Add($m.Groups[1].Value) }
        else { $tokens.Add($m.Groups[2].Value) }
    }
    Write-Output -NoEnumerate $tokens.ToArray()
}

function Test-AiTeamExecutableToken {
    <#
    Kiem tra 1 executable token (dung chung cho ca legacy-string-sau-tokenize LAN
    structured-schema field 'executable') an toan de thuc thi truc tiep (khong shell):
    khong chua ky tu chi co y nghia khi di qua shell, va KHONG phai duong dan tuong doi
    kieu Unix thieu duoi thuc thi Windows. Phan biet 2 loai tu choi: 'UnsupportedShape'
    (chua ho tro, khong nguy hiem - vd './vendor/bin/pint') vs khong an toan thuc su (co
    ky tu shell). Tra ve @{ Safe; UnsupportedShape; Reason }.
    #>
    param([Parameter(Mandatory = $true)][string]$ExecutableToken)
    $shellOnlyPatterns = @(';', '\|', '&', '`', '\$\(', '>', '<', "`r", "`n")
    foreach ($p in $shellOnlyPatterns) {
        if ($ExecutableToken -match $p) {
            return @{ Safe = $false; UnsupportedShape = $false; Reason = "Executable chua ky tu chi co y nghia khi di qua shell ('$p')." }
        }
    }
    $isRelativeScriptPath = ($ExecutableToken -match '^\.[\\/]') -and ($ExecutableToken -notmatch '\.(exe|bat|cmd|ps1)$')
    if ($isRelativeScriptPath) {
        return @{ Safe = $false; UnsupportedShape = $true; Reason = "Executable '$ExecutableToken' la duong dan tuong doi khong co duoi thuc thi Windows (.exe/.bat/.cmd)." }
    }
    return @{ Safe = $true; UnsupportedShape = $false; Reason = 'ok' }
}

function Resolve-AiTeamStructuredCommand {
    <#
    Xu ly 1 field validation-commands.json dang STRUCTURED OBJECT (schema v1.2.2 Phase 3
    muc II chi thi): { id, label, category, executable, arguments[], working_directory,
    timeout_seconds }. Validate day du roi tra ve exe/args DA TACH SAN - khong can
    tokenize chuoi (loai bo hoan toan rui ro tu string-splitting cho dang cau hinh nay,
    day chinh la ly do structured schema an toan hon legacy string cho command phuc tap).

    Gioi han da biet: 'arguments' la JSON array trong file, nhung ConvertFrom-Json unwrap
    array 1 phan tu thanh scalar (cung mot hanh vi PowerShell da gap o
    ConvertTo-AiTeamCommandTokens) - khong the phan biet chac chan "JSON array 1 phan tu"
    voi "JSON string do nham dat thay vi array" sau khi da qua ConvertFrom-Json; ca hai
    duoc chap nhan nhu nhau (coi la 1 argument) - danh doi thuc dung, khong phai lo hong
    an toan (van khong di qua shell du hieu sai y dinh cua Product Owner).

    Tra ve @{ Ok; UnsupportedShape; Reason; ExeToken; ArgList; WorkingDir; TimeoutSeconds;
    Category; DisplayCommand }.
    #>
    param(
        [Parameter(Mandatory = $true)]$CommandObject,
        [Parameter(Mandatory = $true)][string]$ProjectRoot
    )
    $requiredFields = @('id', 'label', 'category', 'executable', 'arguments', 'working_directory', 'timeout_seconds')
    foreach ($f in $requiredFields) {
        if ($null -eq $CommandObject.$f) {
            return @{ Ok = $false; UnsupportedShape = $false; Reason = "Structured command thieu field bat buoc '$f'." }
        }
    }
    if ([string]$CommandObject.id -notmatch '^[a-zA-Z0-9_-]{1,64}$') {
        return @{ Ok = $false; UnsupportedShape = $false; Reason = "Field 'id' khong hop le (chi a-z A-Z 0-9 _ - toi da 64 ky tu)." }
    }
    if ([string]$CommandObject.label -notmatch '^[a-zA-Z0-9_-]{1,64}$') {
        return @{ Ok = $false; UnsupportedShape = $false; Reason = "Field 'label' khong hop le (chi a-z A-Z 0-9 _ - toi da 64 ky tu)." }
    }
    $category = [string]$CommandObject.category
    if ($script:ValidCommandCategories -notcontains $category) {
        return @{ Ok = $false; UnsupportedShape = $false; Reason = "Field 'category' khong hop le: '$category'. Phai la mot trong: $($script:ValidCommandCategories -join '|')." }
    }

    $executable = [string]$CommandObject.executable
    $execCheck = Test-AiTeamExecutableToken -ExecutableToken $executable
    if (-not $execCheck.Safe) {
        return @{ Ok = $false; UnsupportedShape = $execCheck.UnsupportedShape; Reason = $execCheck.Reason }
    }

    # QUAN TRONG: KHONG tu choi ky tu shell (';','|','&',...) trong tung phan tu
    # 'arguments' - khac voi 'executable'. Moi argument duoc truyen NGUYEN VAN cho tien
    # trinh con qua ProcessStartInfo (moi argument tu quote rieng trong
    # ConvertTo-AiTeamProcessArgumentString), KHONG BAO GIO di qua shell parser nao nen
    # cac ky tu nay khong the bi hieu la operator du gia tri that su chua chung (vd 1
    # tham so tim kiem hop le nhu "foo|bar" hay "a;b") - day la thuoc tinh CAU TRUC cua
    # co che thuc thi (System.Diagnostics.Process truc tiep), da xac nhan bang test
    # ("Shell operator trong argument khong duoc thuc thi nhu operator", xem
    # tests/test-run-validation.ps1). Chi 'executable' moi bi tu choi cac ky tu nay (qua
    # Test-AiTeamExecutableToken o tren) vi executable PHAI la ten lenh/interpreter don
    # gian, khong phai noi hop ly de chua ky tu shell.
    $argumentsRaw = $CommandObject.arguments
    $argList = @()
    if ($null -ne $argumentsRaw) {
        if ($argumentsRaw -is [array]) {
            $argList = @($argumentsRaw | ForEach-Object { [string]$_ })
        } else {
            $argList = @([string]$argumentsRaw)
        }
    }
    foreach ($a in $argList) {
        # Duong dan TUYET DOI ngoai project root trong 1 argument bi tu choi (chong path
        # traversal/exfiltration qua validation-commands.json bi sua tay) - khong ap dung
        # cho 'executable' (co the la lenh he thong tren PATH, khong phai duong dan).
        if ($a -match '^[A-Za-z]:[\\/]' -or $a -match '^\\\\') {
            $argContainment = Test-AiTeamPathContainment -CandidatePath $a -RootPath $ProjectRoot
            if (-not $argContainment.Contained) {
                return @{ Ok = $false; UnsupportedShape = $false; Reason = "Argument '$a' la duong dan tuyet doi ngoai project root - tu choi ($($argContainment.Reason))." }
            }
        }
    }

    $workingDirRaw = [string]$CommandObject.working_directory
    $workingDirResolved = $ProjectRoot
    if ($workingDirRaw -and $workingDirRaw -ne '.') { $workingDirResolved = Join-Path $ProjectRoot $workingDirRaw }
    $workingDirResolved = [System.IO.Path]::GetFullPath($workingDirResolved)
    $wdContainment = Test-AiTeamPathContainment -CandidatePath $workingDirResolved -RootPath $ProjectRoot
    if (-not $wdContainment.Contained) {
        return @{ Ok = $false; UnsupportedShape = $false; Reason = "working_directory '$workingDirRaw' resolve ra ngoai project root - tu choi ($($wdContainment.Reason))." }
    }

    $timeoutParsed = 0
    if (-not [int]::TryParse([string]$CommandObject.timeout_seconds, [ref]$timeoutParsed) -or $timeoutParsed -le 0 -or $timeoutParsed -gt 3600) {
        return @{ Ok = $false; UnsupportedShape = $false; Reason = "Field 'timeout_seconds' phai la so nguyen duong, toi da 3600 giay (thuc te: '$($CommandObject.timeout_seconds)')." }
    }

    return @{
        Ok = $true; UnsupportedShape = $false; Reason = 'ok'
        ExeToken = $executable; ArgList = $argList; WorkingDir = $workingDirResolved
        TimeoutSeconds = $timeoutParsed; Category = $category
        DisplayCommand = "$executable $($argList -join ' ')".Trim()
    }
}

function Get-AiTeamTailText {
    <#
    Lay tail cua $Text, gioi han CA theo dong LAN theo byte, lay gioi han chat hon (nho
    hon) trong 2 gioi han: cat theo dong truoc, neu ket qua van vuot $MaxBytes thi cat
    tiep theo byte (giu phan CUOI).
    #>
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text, [int]$MaxLines, [int]$MaxBytes)
    if (-not $Text) { return '' }
    $lines = $Text -split "`r?`n"
    if ($lines.Count -gt $MaxLines) {
        $lines = $lines[($lines.Count - $MaxLines)..($lines.Count - 1)]
    }
    $joined = ($lines -join "`n")
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($joined)
    if ($bytes.Length -le $MaxBytes) { return $joined }
    $suffixBytes = $bytes[($bytes.Length - $MaxBytes)..($bytes.Length - 1)]
    return [System.Text.Encoding]::UTF8.GetString($suffixBytes)
}

function Protect-AiTeamSecretText {
    <#
    Redact CHI ban trinh bay ra console (khong bao gio sua log goc tren dia - muc III chi
    thi: "Khong duoc sua noi dung log goc chi de che loi. Log goc van giu cho nguoi van
    hanh kiem tra tai may local"). Bat: password/token/secret/api key/private key block/
    keystore password (dang '<ten>[:=]<gia_tri>'), Authorization/Bearer header.
    #>
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)
    if (-not $Text) { return $Text }
    $result = $Text
    $result = $result -replace '(?im)(-----BEGIN [A-Z ]*PRIVATE KEY-----)[\s\S]*?(-----END [A-Z ]*PRIVATE KEY-----)', '$1 ***REDACTED*** $2'
    $result = $result -replace '(?im)([\w.\-]*\b(?:PASSWORD|SECRET|TOKEN|API[_-]?KEY|PRIVATE[_-]?KEY|KEYSTORE[_-]?PASSWORD)\b[\w.\-]*\s*[:=]\s*)(\S+)', '$1***REDACTED***'
    $result = $result -replace '(?im)(\bAuthorization\s*:\s*)(\S+)', '$1***REDACTED***'
    $result = $result -replace '(?im)(\bBearer\s+)(\S+)', '$1***REDACTED***'
    return $result
}

try {
    if ($Label -notmatch '^[a-zA-Z0-9_-]{1,64}$') {
        Write-Output 'VALIDATION_CONFIG_ERROR'
        Write-Output "reason=Label khong hop le (chi cho a-z A-Z 0-9 _ - toi da 64 ky tu, chong path traversal): '$Label'"
        exit 2
    }
    $safeLabel = $Label

    # Project root: KHONG nhan tu tham so/agent, tu suy ra tu vi tri vat ly cua chinh
    # script nay ('.claude\scripts' cung do sau voi '.claude\hooks' nen phep tinh
    # HookScriptDir\..\.. giong het cach graphify-refresh.ps1/project-file-guard.ps1 dung).
    $projectDir = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $consistency = Test-AiTeamProjectRootConsistency -HookScriptDir $PSScriptRoot -ProjectDir $projectDir
    if (-not $consistency.Ok) {
        Write-Output 'VALIDATION_CONFIG_ERROR'
        Write-Output "reason=Project root khong hop le - fail-closed: $($consistency.Reason)"
        exit 2
    }
    $root = $consistency.RegisteredRoot

    $vcPath = Join-Path $root '.claude\validation-commands.json'
    if (-not (Test-Path -LiteralPath $vcPath)) {
        Write-Output 'VALIDATION_CONFIG_ERROR'
        Write-Output "reason=Khong tim thay .claude\validation-commands.json (template 'base' khong co file nay, hoac chua cai stack template co ho tro validation command)."
        exit 2
    }
    try {
        $vc = Get-Content -LiteralPath $vcPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        Write-Output 'VALIDATION_CONFIG_ERROR'
        Write-Output "reason=.claude\validation-commands.json khong parse duoc JSON: $($_.Exception.Message)"
        exit 2
    }

    $rawCommandValue = $vc.$Label
    if ($null -eq $rawCommandValue -or ($rawCommandValue -is [string] -and -not $rawCommandValue.Trim())) {
        Write-Output 'VALIDATION_CONFIG_ERROR'
        Write-Output "reason=Label '$Label' khong ton tai (hoac rong) trong .claude\validation-commands.json."
        exit 2
    }

    # Schema v1.2.2 Phase 3 muc II/III: field co the la STRUCTURED OBJECT (uu tien cho
    # command moi/command dang duong dan tuong doi) HOAC legacy STRING (tiep tuc ho tro
    # nguyen ven cho command an toan da duoc Phase 2 ho tro - khong pha project v1.2.1/
    # template cu). Phan biet bang kieu du lieu sau ConvertFrom-Json: PSCustomObject =
    # structured, string = legacy.
    $exeToken = $null
    $argList = @()
    $workingDir = $root
    $effectiveTimeout = $TimeoutSeconds
    $displayCommand = $null

    if ($rawCommandValue -is [System.Management.Automation.PSCustomObject]) {
        $structured = Resolve-AiTeamStructuredCommand -CommandObject $rawCommandValue -ProjectRoot $root
        if (-not $structured.Ok) {
            if ($structured.UnsupportedShape) {
                Write-Output 'VALIDATION_UNSUPPORTED_COMMAND_SHAPE'
                Write-Output "label=$Label"
                Write-Output "reason=$($structured.Reason) Chay truc tiep qua Bash tool (permission.allow hien co, khong doi) thay the."
                exit 2
            }
            Write-Output 'VALIDATION_CONFIG_ERROR'
            Write-Output "reason=Structured command cua label '$Label' khong hop le: $($structured.Reason)"
            exit 2
        }
        $exeToken = $structured.ExeToken
        $argList = $structured.ArgList
        $workingDir = $structured.WorkingDir
        # -TimeoutSeconds tuong minh tu nguoi goi luon uu tien hon timeout_seconds trong
        # schema (Product Owner/Team Lead override tai thoi diem goi thang hon config).
        if (-not $PSBoundParameters.ContainsKey('TimeoutSeconds')) { $effectiveTimeout = $structured.TimeoutSeconds }
        $displayCommand = $structured.DisplayCommand
    } else {
        $rawCommand = [string]$rawCommandValue
        $tokens = $null
        try {
            # KHONG bao '@()' o day - 'Write-Output -NoEnumerate' ben trong ham da tra ve
            # dung 1 object la array (khong bi PowerShell unwrap ke ca khi array chi co 1
            # phan tu). Boc them '@()' o day se LONG mang 2 lan (da xac nhan thuc nghiem:
            # $tokens[0] tro thanh chinh array 3 phan tu thay vi string dau tien), gay loi
            # binh tham so 'FilePath' ("Cannot convert value to type System.String") khi
            # goi Invoke-ProcessWithTimeout ben duoi.
            $tokens = ConvertTo-AiTeamCommandTokens -CommandLine $rawCommand
        } catch {
            Write-Output 'VALIDATION_CONFIG_ERROR'
            Write-Output "reason=Command cua label '$Label' bi tu choi: $($_.Exception.Message)"
            exit 2
        }
        if (@($tokens).Count -eq 0) {
            Write-Output 'VALIDATION_CONFIG_ERROR'
            Write-Output "reason=Command cua label '$Label' rong sau khi tokenize."
            exit 2
        }

        $exeToken = $tokens[0]
        $execCheck = Test-AiTeamExecutableToken -ExecutableToken $exeToken
        if (-not $execCheck.Safe) {
            if ($execCheck.UnsupportedShape) {
                Write-Output 'VALIDATION_UNSUPPORTED_COMMAND_SHAPE'
                Write-Output "label=$Label"
                Write-Output "reason=Command '$rawCommand' la duong dan tuong doi khong co duoi thuc thi Windows (.exe/.bat/.cmd) - script nay CHUA ho tro thuc thi an toan dang nay ma khong doan/dung shell (xem chu thich dau file). Doi cau hinh sang structured object (executable/arguments, xem docs/token-profiles.md) hoac chay truc tiep qua Bash tool (permission.allow hien co, khong doi) thay the."
                exit 2
            }
            Write-Output 'VALIDATION_CONFIG_ERROR'
            Write-Output "reason=Command cua label '$Label' bi tu choi: $($execCheck.Reason)"
            exit 2
        }

        if ($tokens.Count -gt 1) { $argList = $tokens[1..($tokens.Count - 1)] }
        $displayCommand = $rawCommand
    }

    $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $logDir = Join-Path $root '.ai-team\runtime\logs'
    $logFileName = "$safeLabel-$timestamp-$PID.log"
    $logPathRelative = ".ai-team\runtime\logs\$logFileName"
    $logPath = Join-Path $logDir $logFileName

    if ($DryRun) {
        Write-Output 'VALIDATION_DRYRUN'
        Write-Output "label=$Label"
        Write-Output "command=$displayCommand"
        Write-Output "working_directory=$workingDir"
        Write-Output "would_log_path=$logPathRelative"
        exit 0
    }

    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }

    $startedAt = Get-Date
    $result = Invoke-ProcessWithTimeout -FilePath $exeToken -ArgumentList $argList -WorkingDirectory $workingDir -TimeoutSeconds $effectiveTimeout
    $finishedAt = Get-Date
    $durationSeconds = [math]::Round(($finishedAt - $startedAt).TotalSeconds, 1)

    $fullLog = @(
        "command: $displayCommand"
        "working_directory: $workingDir"
        "started_at: $($startedAt.ToString('o'))"
        "finished_at: $($finishedAt.ToString('o'))"
        "timed_out: $($result.TimedOut)"
        "exit_code: $($result.ExitCode)"
        '--- stdout ---'
        $result.Stdout
        '--- stderr ---'
        $result.Stderr
    ) -join "`n"
    Set-Content -Path $logPath -Value $fullLog -Encoding UTF8

    $combinedForTail = ($result.Stdout + "`n" + $result.Stderr)
    $tailRaw = Get-AiTeamTailText -Text $combinedForTail -MaxLines $script:MaxTailLines -MaxBytes $script:MaxTailBytes
    $tailRedacted = Protect-AiTeamSecretText -Text $tailRaw

    if ($result.TimedOut) {
        Write-Output 'VALIDATION_FAIL'
        Write-Output "label=$Label"
        Write-Output "duration=${durationSeconds}s"
        Write-Output "exit_code=-1 (TIMEOUT sau ${effectiveTimeout}s)"
        Write-Output "log_path=$logPathRelative"
        Write-Output "--- tail (toi da $script:MaxTailLines dong / $script:MaxTailBytes byte, da redact) ---"
        Write-Output $tailRedacted
        exit 124
    }
    if ($result.ExitCode -eq 0) {
        Write-Output 'VALIDATION_PASS'
        Write-Output "label=$Label"
        Write-Output "duration=${durationSeconds}s"
        Write-Output 'exit_code=0'
        Write-Output "log_path=$logPathRelative"
        exit 0
    }
    Write-Output 'VALIDATION_FAIL'
    Write-Output "label=$Label"
    Write-Output "duration=${durationSeconds}s"
    Write-Output "exit_code=$($result.ExitCode)"
    Write-Output "log_path=$logPathRelative"
    Write-Output "--- tail (toi da $script:MaxTailLines dong / $script:MaxTailBytes byte, da redact) ---"
    Write-Output $tailRedacted
    exit $result.ExitCode
}
catch {
    Write-Output 'VALIDATION_CONFIG_ERROR'
    Write-Output "reason=Loi khong xu ly duoc: $($_.Exception.Message)"
    exit 2
}
