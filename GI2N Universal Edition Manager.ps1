# GI2N Universal Edition Manager 1.1 - local edition configuration.
# No Xbox authentication, licence import, binary patch or background process.
# Supported interface: owned_addons in the runner's GTA VI settings.ini.
# Sources: RicerBoy/DropItLikeItsHot, settings.rs, settings/file.rs, modules/xstore.rs.
[CmdletBinding()]
param(
    [ValidateSet('1','2','3','4')][string]$Action,
    [string]$RunnerPath,
    [switch]$Preview
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:Utf8 = New-Object Text.UTF8Encoding($false, $true)
$script:KeyPattern = '(?m)^[\t ]*owned_addons[\t ]*=[^\r\n]*'
$script:Profiles = @('data\7952987A\settings.ini', 'donnees\7952987A\settings.ini')

function Read-Line([string]$Prompt) {
    if ([Console]::IsInputRedirected) {
        Write-Host "$Prompt`: " -NoNewline
        return [Console]::In.ReadLine()
    }
    return Read-Host $Prompt
}
function Assert-Path([string]$Root, [string]$Path) {
    $full = [IO.Path]::GetFullPath($Path)
    $prefix = $Root.TrimEnd('\') + '\'
    if (-not $full.Equals($Root, [StringComparison]::OrdinalIgnoreCase) -and
        -not $full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Chemin hors du dossier selectionne.'
    }
    $check = $full
    while ($check) {
        if (Test-Path -LiteralPath $check) {
            if ((Get-Item -LiteralPath $check -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Jonction ou lien symbolique non pris en charge : $check"
            }
        }
        if ($check.Equals($Root, [StringComparison]::OrdinalIgnoreCase)) { break }
        $check = Split-Path -Parent $check
    }
}
function Get-Hash([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '') }
    finally { $sha.Dispose() }
}
function Write-Atomic([string]$Root, [string]$Path, [byte[]]$Bytes) {
    Assert-Path $Root $Path
    $temp = $Path + '.gi2n-' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllBytes($temp, $Bytes)
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temp, $Path, [NullString]::Value) }
        else { [IO.File]::Move($temp, $Path) }
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}
function Test-Interface([string]$Path) {
    # Read small chunks; no execution and no external dependency.
    $info = Get-Item -LiteralPath $Path
    if ($info.Length -lt 2 -or $info.Length -gt 100MB) { return $false }
    $stream = [IO.File]::OpenRead($Path)
    try {
        if ($stream.ReadByte() -ne 77 -or $stream.ReadByte() -ne 90) { return $false }
        $buffer = New-Object byte[] 65536
        $tail = ''
        $hasSource = $false
        $hasKey = $false
        while (($count = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $part = $tail + [Text.Encoding]::ASCII.GetString($buffer, 0, $count)
            if ($part.Contains('LARP_OWNED_DURABLES')) { $hasSource = $true }
            if ($part.Contains('owned_addons in settings.ini')) { $hasKey = $true }
            if ($hasSource -and $hasKey) { return $true }
            $tail = $part.Substring([Math]::Max(0, $part.Length - 80))
        }
        return $false
    } finally { $stream.Dispose() }
}
function Get-Candidate([string]$Folder, [bool]$Restoring) {
    $statePath = Join-Path $Folder '.gi2n-editions\state.json'
    if ($Restoring -and (Test-Path -LiteralPath $statePath -PathType Leaf)) {
        return @{ Root = $Folder; Exe = $null }
    }
    $binaries = @(Get-ChildItem -LiteralPath $Folder -File -Filter '*.exe' |
        Select-Object -First 12)
    $bin = Join-Path $Folder 'bin'
    if (Test-Path -LiteralPath $bin -PathType Container) {
        Assert-Path $Folder $bin
        $binaries += @(Get-ChildItem -LiteralPath $bin -File -Filter '*.exe' |
            Select-Object -First 12)
    }
    foreach ($binary in $binaries) {
        Assert-Path $Folder $binary.FullName
        if (Test-Interface $binary.FullName) {
            return @{ Root = $Folder; Exe = $binary.FullName }
        }
    }
    return $null
}
function Find-Runner([string]$Path, [bool]$Restoring) {
    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'Dossier non indique.' }
    $item = Get-Item -LiteralPath $Path.Trim().Trim('"') -Force
    if ($item.PSProvider.Name -ne 'FileSystem' -or -not $item.PSIsContainer) {
        throw 'Indiquez le dossier du runner.'
    }
    Assert-Path $item.FullName $item.FullName
    $queue = New-Object Collections.Queue
    $queue.Enqueue(@{ Path = $item.FullName; Depth = 0 })
    $found = @()
    $visited = 0
    while ($queue.Count -gt 0 -and $visited -lt 64) {
        $entry = $queue.Dequeue()
        $visited++
        $candidate = Get-Candidate $entry.Path $Restoring
        if ($candidate) {
            $found += $candidate
            if ($entry.Depth -eq 0) { return $candidate }
            if ($found.Count -gt 1) { throw 'Plusieurs runners trouves. Selectionnez le dossier exact.' }
            continue
        }
        if ($entry.Depth -ge 2) { continue }
        foreach ($child in @(Get-ChildItem -LiteralPath $entry.Path -Directory -Force |
            Where-Object { $_.Name -notin @('bin','cache','data','donnees','logs','licenses',
                '.gi2n-editions','.git','node_modules','pack') -and
                -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
            Select-Object -First 64)) {
            if ($visited + $queue.Count -ge 64) { break }
            $queue.Enqueue(@{ Path = $child.FullName; Depth = $entry.Depth + 1 })
        }
    }
    if ($found.Count -eq 1) { return $found[0] }
    return $null
}
function Get-KeyLines([string]$Text) {
    foreach ($match in [regex]::Matches($Text, $script:KeyPattern)) { $match.Value }
}
function Get-Values([string]$Text) {
    foreach ($line in @(Get-KeyLines $Text)) {
        (($line -split '=', 2)[1] -split '[;#]', 2)[0].Trim()
    }
}
function Same-Values([object[]]$A, [object[]]$B) {
    if ($A.Count -ne $B.Count) { return $false }
    for ($i = 0; $i -lt $A.Count; $i++) {
        if (-not ([string]$A[$i]).Equals([string]$B[$i], [StringComparison]::OrdinalIgnoreCase)) {
            return $false
        }
    }
    return $true
}
function Set-Values([string]$Text, [string]$Value) {
    $matches = [regex]::Matches($Text, $script:KeyPattern)
    if ($matches.Count -eq 0) {
        $eol = if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
        $gap = if ($Text.Length -and -not $Text.EndsWith("`n")) { $eol } else { '' }
        return $Text + $gap + 'owned_addons = ' + $Value + $eol
    }
    for ($i = $matches.Count - 1; $i -ge 0; $i--) {
        $m = $matches[$i]
        $comment = [regex]::Match($m.Value, '[;#].*$').Value
        if ($comment) { $comment = ' ' + $comment }
        $replacement = 'owned_addons = ' + $Value + $comment
        $Text = $Text.Remove($m.Index, $m.Length).Insert($m.Index, $replacement)
    }
    return $Text
}
function Undo-Values([string]$Text, [string]$Original) {
    $oldLines = @(Get-KeyLines $Original)
    if ($oldLines.Count -eq 0) {
        return [regex]::Replace($Text, $script:KeyPattern + '(?:\r?\n|$)', '')
    }
    $matches = [regex]::Matches($Text, $script:KeyPattern)
    if ($matches.Count -ne $oldLines.Count) { throw 'Conflit de lignes owned_addons.' }
    for ($i = $matches.Count - 1; $i -ge 0; $i--) {
        $m = $matches[$i]
        $Text = $Text.Remove($m.Index, $m.Length).Insert($m.Index, $oldLines[$i])
    }
    return $Text
}
function Save-State([string]$Root, $State) {
    $json = $State | ConvertTo-Json -Depth 5
    Write-Atomic $Root (Join-Path $Root '.gi2n-editions\state.json') $script:Utf8.GetBytes($json)
}
function Invoke-Manager([string]$Choice, [string]$Path) {
    $runner = Find-Runner $Path ($Choice -eq '4')
    if (-not $runner) {
        Write-Host 'INCOMPATIBLE : interface owned_addons verifiable absente, aucun fichier modifie.'
        return 2
    }
    $root = $runner.Root
    Write-Host "Runner : $root"
    $statePath = Join-Path $root '.gi2n-editions\state.json'
    Assert-Path $root $statePath
    $state = $null
    $original = $null
    if (Test-Path -LiteralPath $statePath -PathType Leaf) {
        $state = [IO.File]::ReadAllText($statePath) | ConvertFrom-Json
        if ($state.Schema -ne 1 -or $state.Session -notmatch '^[a-f0-9]{32}$' -or
            $state.Relative -cnotin $script:Profiles) { throw 'Sauvegarde GI2N non reconnue.' }
        $backup = Join-Path $root ('.gi2n-editions\' + $state.Session + '\original.ini')
        Assert-Path $root $backup
        $original = [IO.File]::ReadAllBytes($backup)
        if ((Get-Hash $original) -ne $state.OriginalHash) { throw 'Sauvegarde alteree : restauration refusee.' }
    }
    if ($Choice -eq '4' -and (-not $state -or $state.Restored)) {
        Write-Host 'Aucune modification GI2N a annuler.'
        return 0
    }
    if ($state -and -not $state.Restored) { $relative = $state.Relative }
    else {
        $profiles = @($script:Profiles | Where-Object {
            Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf
        })
        if ($profiles.Count -ne 1) {
            Write-Host 'INCOMPATIBLE : profil GTA VI absent ou ambigu. Lancez le runner une fois.'
            return 2
        }
        $relative = $profiles[0]
    }
    $settings = Join-Path $root $relative
    Assert-Path $root $settings
    if ((Get-Item -LiteralPath $settings).Length -gt 1MB) { throw 'settings.ini anormalement volumineux.' }
    [byte[]]$bytes = [IO.File]::ReadAllBytes($settings)
    $hash = Get-Hash $bytes
    $text = $script:Utf8.GetString($bytes)
    $values = @(Get-Values $text)
    if ($state -and -not $state.Restored -and $hash -ne $state.OriginalHash -and
        -not (Same-Values $values @($state.Values)) -and
        -not (Same-Values $values @($state.PreviousValues))) {
        throw 'owned_addons modifie hors GI2N. Aucun ecrasement ; sauvegarde conservee.'
    }
    if ($Choice -eq '4') {
        $originalText = $script:Utf8.GetString($original)
        if ($hash -eq $state.AppliedHash -or $hash -eq $state.OriginalHash) {
            [byte[]]$next = $original
            $message = 'Fichier original restaure.'
        } else {
            [byte[]]$next = $script:Utf8.GetBytes((Undo-Values $text $originalText))
            $message = 'Reglage editions restaure ; autres changements conserves.'
        }
    } else {
        $ids = New-Object 'Collections.Generic.List[string]'
        if ($values.Count -and $values[0] -notmatch '^(|none|off|false|0)$') {
            foreach ($id in ($values[0] -split '[,\s]+' | Where-Object { $_ })) {
                if ($id -notmatch '^[a-zA-Z0-9]{12}$') { throw 'Liste owned_addons existante invalide.' }
                $id = $id.ToUpperInvariant()
                if (-not $ids.Contains($id)) { $ids.Add($id) }
            }
        }
        $wanted = switch ($Choice) {
            '1' { '9PN4LLBR8RCH' }
            '2' { '9PLVSSH8849X' }
            '3' { '9PN4LLBR8RCH'; '9PLVSSH8849X' }
        }
        foreach ($id in $wanted) { if (-not $ids.Contains($id)) { $ids.Add($id) } }
        $value = $ids -join ','
        Write-Host "Reglage : owned_addons = $value"
        if ($values.Count -and @($values | Where-Object { $_ -ine $value }).Count -eq 0) {
            Write-Host 'Deja configure. Aucun fichier modifie.'
            return 0
        }
        [byte[]]$next = $script:Utf8.GetBytes((Set-Values $text $value))
        $message = 'Activation locale configuree. Relancez le jeu pour la prendre en compte.'
        foreach ($name in @('LARP_OWNED_DURABLES','LARP_OWNED','VICTORY_OWNED_DURABLES')) {
            if (Test-Path -LiteralPath "Env:\$name") {
                Write-Host "NOTE : $name est defini et peut prendre priorite selon votre lanceur."
            }
        }
    }
    if ($Preview) {
        Write-Host "APERCU : $settings ; aucune ecriture."
        return 0
    }
    foreach ($name in @('game_scarlett_master','larp','larp-launcher',
        $(if ($runner.Exe) { [IO.Path]::GetFileNameWithoutExtension($runner.Exe) }))) {
        if ($name -and (Get-Process -Name $name -ErrorAction SilentlyContinue)) {
            throw "Fermez le jeu et le runner avant modification ($name)."
        }
    }
    if ($Choice -ne '4') {
        if (-not $state -or $state.Restored) {
            $session = [guid]::NewGuid().ToString('N')
            $backupDir = Join-Path $root ('.gi2n-editions\' + $session)
            Assert-Path $root $backupDir
            [void][IO.Directory]::CreateDirectory($backupDir)
            $backup = Join-Path $backupDir 'original.ini'
            [IO.File]::WriteAllBytes($backup, $bytes)
            if ((Get-Hash ([IO.File]::ReadAllBytes($backup))) -ne $hash) { throw 'Echec verification sauvegarde.' }
            $state = [pscustomobject]@{
                Schema = 1; Session = $session; Relative = $relative; OriginalHash = $hash
                AppliedHash = $hash; Restored = $false; CreatedUtc = [DateTime]::UtcNow.ToString('o')
                Values = @(); PreviousValues = @()
            }
        }
        $state.PreviousValues = @($values)
        $state.Values = @(Get-Values ($script:Utf8.GetString($next)))
        $state.AppliedHash = Get-Hash $next
        # Record both old/new key values first: interrupted writes remain undoable.
        Save-State $root $state
    }
    if ((Get-Hash ([IO.File]::ReadAllBytes($settings))) -ne $hash) {
        throw 'Le fichier a change pendant la preparation. Aucun ecrasement.'
    }
    Write-Atomic $root $settings $next
    if ((Get-Hash ([IO.File]::ReadAllBytes($settings))) -ne (Get-Hash $next)) {
        throw 'Le fichier a change pendant la verification. Sauvegarde conservee.'
    }
    if ($Choice -eq '4') { $state.Restored = $true; Save-State $root $state }
    Write-Host $message
    Write-Host "Sauvegarde : $backup"
    Write-Host 'Etat reel dans le jeu a verifier apres lancement ; aucun achat Xbox verifie.'
    return 0
}
if ($Action) {
    try { $result = Invoke-Manager $Action $RunnerPath; exit $result }
    catch { Write-Host "ERREUR : $($_.Exception.Message)"; exit 1 }
}
while ($true) {
    Write-Host ''
    Write-Host '============================================='
    Write-Host ' GI2N - UNIVERSAL EDITION MANAGER'
    Write-Host '============================================='
    Write-Host ''
    Write-Host '[1] Restore Ultimate Edition'
    Write-Host '[2] Restore Pre-Order Bonuses'
    Write-Host '[3] Restore Both Editions'
    Write-Host '[4] Restore Original Files'
    Write-Host '[5] Exit'
    Write-Host ''
    Write-Host 'Activation locale via owned_addons, sans verification Xbox.'
    Write-Host 'Fermez le jeu et le runner avant une modification.'
    Write-Host ''
    $choice = Read-Line 'Enter an option'
    if ($null -eq $choice) { exit 0 }
    $choice = $choice.Trim()
    if ($choice -eq '5') { exit 0 }
    if ($choice -notin @('1','2','3','4')) { Write-Host 'Option invalide.'; continue }
    $folder = Read-Line 'Dossier du runner (chemin complet, Entree pour annuler)'
    if ([string]::IsNullOrWhiteSpace($folder)) { continue }
    try { $result = Invoke-Manager $choice $folder }
    catch { Write-Host "ERREUR : $($_.Exception.Message)" }
    [void](Read-Line 'Entree pour revenir au menu')
}
