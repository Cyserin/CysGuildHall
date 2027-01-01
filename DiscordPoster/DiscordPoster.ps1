# -----------------------------------------------------------------------------
# Cys's Guild Hall - Discord poster (PC side of the sign-up bot)
# - When WoW saves Guild Hall's data (/reload, logout, exit), sends the events
#   an officer marked with "Post to Discord" to the bot, which posts or updates
#   them in Discord.
# - Every couple of minutes, fetches the sign-ups made with the Discord buttons
#   and writes them to CysGuildHall\DiscordSignups.lua, which Guild Hall reads
#   at login / reload.
#
#   Start Discord Poster.bat           keep it running
#   Start Discord Poster.bat -Once     sync once and stop
#   Start Discord Poster.bat -Setup    change the bot address / sync key
#
# Settings live in %APPDATA%\CysGuildHall, so addon updates never wipe them.
# -----------------------------------------------------------------------------
param([switch]$Once, [switch]$Setup)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$AppDir = Join-Path $env:APPDATA 'CysGuildHall'
$ConfigPath = Join-Path $AppDir 'discord-config.json'
$SignupsPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'DiscordSignups.lua'
if (-not (Test-Path $AppDir)) { New-Item -ItemType Directory -Path $AppDir | Out-Null }

function Log([string]$msg) { Write-Host ('[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $msg) }

function Read-JsonFile($path) {
    if (-not (Test-Path $path)) { return $null }
    $raw = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    if (-not $raw.Trim()) { return $null }
    return $raw | ConvertFrom-Json
}

function Write-Utf8([string]$path, [string]$text) {
    [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding $false))
}

# -----------------------------------------------------------------------------
# Settings
# -----------------------------------------------------------------------------
function Run-Setup($old) {
    Write-Host ''
    Write-Host "Cys's Guild Hall - Discord poster setup" -ForegroundColor Yellow
    Write-Host 'Your Cloudflare Worker address, e.g. https://guildhall-bot.yourname.workers.dev'
    do {
        $url = (Read-Host 'Worker address').Trim().TrimEnd('/')
    } until ($url -match '^https://[\w.-]+(/[\w./-]*)?$')
    Write-Host ''
    Write-Host 'The SYNC_KEY you set on the Worker (the long password).'
    do { $key = (Read-Host 'Sync key').Trim() } until ($key.Length -ge 8)
    $cfg = [ordered]@{ workerUrl = $url; syncKey = $key; savedVariables = ''; pollSeconds = 5; signupsEverySeconds = 120 }
    if ($old) {
        if ($old.savedVariables) { $cfg.savedVariables = $old.savedVariables }
        if ($old.pollSeconds) { $cfg.pollSeconds = $old.pollSeconds }
        if ($old.signupsEverySeconds) { $cfg.signupsEverySeconds = $old.signupsEverySeconds }
    }
    Write-Utf8 $ConfigPath ($cfg | ConvertTo-Json)
    Write-Host "Saved to $ConfigPath" -ForegroundColor Green
    return Read-JsonFile $ConfigPath
}

$cfg = Read-JsonFile $ConfigPath
if ($Setup -or -not $cfg -or -not $cfg.workerUrl -or -not $cfg.syncKey) { $cfg = Run-Setup $cfg }
# only one poster at a time (two would both post a new event)
$Mutex = New-Object Threading.Mutex($false, 'Local\CysGuildHallDiscordPoster')
$owned = $false
try { $owned = $Mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
if (-not $owned) {
    Write-Host 'The Discord poster is already running in another window. Close that one first (it keeps its old settings until restarted).' -ForegroundColor Yellow
    Start-Sleep -Seconds 8
    exit
}

$Worker = ([string]$cfg.workerUrl).TrimEnd('/')
$Headers = @{ Authorization = 'Bearer ' + $cfg.syncKey }
$Poll = 5
if ($cfg.pollSeconds -and [int]$cfg.pollSeconds -ge 2) { $Poll = [int]$cfg.pollSeconds }
$SignupsEvery = 120
if ($cfg.signupsEverySeconds -and [int]$cfg.signupsEverySeconds -ge 30) { $SignupsEvery = [int]$cfg.signupsEverySeconds }

# -----------------------------------------------------------------------------
# Guild Hall's SavedVariables
# -----------------------------------------------------------------------------
function Find-SavedVariables {
    if ($cfg.savedVariables -and (Test-Path -LiteralPath $cfg.savedVariables)) { return [string]$cfg.savedVariables }
    # this script sits in _forever_\Interface\AddOns\CysGuildHall\DiscordPoster
    $root = $PSScriptRoot
    for ($i = 0; $i -lt 4; $i++) { $root = Split-Path $root -Parent }
    $pattern = Join-Path $root 'WTF\Account\*\SavedVariables\CysGuildHall.lua'
    $file = Get-ChildItem -Path $pattern -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    if ($file) { return $file.FullName }
    return $null
}

# the JSON line Guild Hall wrote at logout / reload (game escapes \ and " inside it)
function Read-ExportText($path) {
    $text = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    $m = [regex]::Match($text, '\["posterJSON"\]\s*=\s*"((?:[^"\\]|\\.)*)"')
    if (-not $m.Success) { return $null }
    return [regex]::Replace($m.Groups[1].Value, '\\(.)', '$1')
}

# -----------------------------------------------------------------------------
# Talking to the bot
# -----------------------------------------------------------------------------
function Call-Worker([string]$method, [string]$path, [string]$jsonBody) {
    $req = @{ Method = $method; Uri = ($Worker + $path); Headers = $Headers }
    if ($jsonBody) {
        $req.Body = [Text.Encoding]::UTF8.GetBytes($jsonBody)
        $req.ContentType = 'application/json; charset=utf-8'
    }
    return Invoke-RestMethod @req
}

# -----------------------------------------------------------------------------
# DiscordSignups.lua (read by Guild Hall at login / reload)
# -----------------------------------------------------------------------------
function Lua-Str($v) {
    if ($null -eq $v -or [string]$v -eq '') { return 'nil' }
    $s = ([string]$v) -replace '\\', '\\' -replace '"', '\"' -replace "[`r`n]", ' '
    return '"' + $s + '"'
}

$LastSignups = $null
function Lua-Num($v) { if ($null -eq $v) { return 0 }; return [int]$v }
function Lua-Bool($v) { if ($v) { return 'true' }; return 'false' }

# raid teams and seats (only when the bot is connected to a raid audit page)
function Write-Teams($sb, $teams) {
    if (-not $teams -or -not $teams.chars -or -not $teams.plans) { return }
    [void]$sb.AppendLine('CysGuildHall_RaidTeams = {')
    [void]$sb.AppendLine('    plans = {')
    foreach ($p in ($teams.plans.PSObject.Properties | Sort-Object Name)) {
        $v = $p.Value
        # tentative core raiders who changed their answer after the held seats opened up
        $late = ''
        # how many melee and ranged, when the event says so
        $split = ''
        if ($null -ne $v.melee) { $split = ' melee = {0}, ranged = {1},' -f (Lua-Num $v.melee), (Lua-Num $v.ranged) }
        if ($v.late) { foreach ($l in ($v.late.PSObject.Properties | Sort-Object Name)) { $late += (' [{0}] = {1},' -f (Lua-Str $l.Name), (Lua-Num $l.Value)) } }
        [void]$sb.AppendLine(('        [{0}] = {{ team = {1}, name = {2}, size = {3}, tanks = {4}, healers = {5},{8} cut = {6}, late = {{{7}}} }},' -f (Lua-Str $p.Name), (Lua-Str $v.team), (Lua-Str $v.name), (Lua-Num $v.size), (Lua-Num $v.tanks), (Lua-Num $v.healers), (Lua-Num $v.cut), $late, $split))
    }
    [void]$sb.AppendLine('    },')
    [void]$sb.AppendLine('    chars = {')
    foreach ($p in ($teams.chars.PSObject.Properties | Sort-Object Name)) {
        $v = $p.Value
        [void]$sb.AppendLine(('        [{0}] = {{ team = {1}, main = {2}, core = {3}, r = {4} }},' -f (Lua-Str $p.Name), (Lua-Str $v.team), (Lua-Bool $v.main), (Lua-Bool $v.core), (Lua-Str $v.r)))
    }
    [void]$sb.AppendLine('    },')
    [void]$sb.AppendLine('}')
}

function Write-Signups($events, $teams) {
    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('-- Written by the Guild Hall Discord poster. Sign-ups made with the Discord buttons.')
    [void]$sb.AppendLine('CysGuildHall_DiscordSignups = {')
    if ($events) {
        foreach ($p in ($events.PSObject.Properties | Sort-Object Name)) {
            [void]$sb.AppendLine(('    [{0}] = {{' -f (Lua-Str $p.Name)))
            foreach ($s in @($p.Value)) {
                if (-not $s -or -not $s.n) { continue }
                $t = 0; if ($s.t) { $t = [long]$s.t }
                $o = $t; if ($s.o) { $o = [long]$s.o }
                [void]$sb.AppendLine(('        {{ n = {0}, c = {1}, r = {2}, b = {3}, t = {4}, o = {5} }},' -f (Lua-Str $s.n), (Lua-Str $s.c), (Lua-Str $s.r), (Lua-Str $s.b), $t, $o))
            }
            [void]$sb.AppendLine('    },')
        }
    }
    [void]$sb.AppendLine('}')
    Write-Teams $sb $teams
    $text = $sb.ToString()
    # the time goes on its own line at the end, so Guild Hall can say how old the list is
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $old = $null
    if (Test-Path -LiteralPath $SignupsPath) { $old = [IO.File]::ReadAllText($SignupsPath, [Text.Encoding]::UTF8) -replace 'CysGuildHall_DiscordTime = \d+\s*$', '' }
    Write-Utf8 $SignupsPath ($text + "CysGuildHall_DiscordTime = $now`r`n")
    if ($text -ne $old -and $text -ne $script:LastSignups) {
        $count = 0; if ($events) { foreach ($p in $events.PSObject.Properties) { $count += @($p.Value).Count } }
        Log ('Discord sign-ups saved for Guild Hall ({0}). They show in game after your next /reload or login.' -f $count)
    }
    $script:LastSignups = $text
}

function Sync-Game([string]$sv) {
    $json = Read-ExportText $sv
    if (-not $json) { Log 'No Discord events saved yet. In game: Guild Hall > Calendar > pick an event > Post to Discord.'; return }
    $res = Call-Worker 'POST' '/sync' $json
    foreach ($t in @($res.posted)) { if ($t) { Log ('Posted "{0}"' -f $t) } }
    foreach ($t in @($res.updated)) { if ($t) { Log ('Updated "{0}"' -f $t) } }
    foreach ($t in @($res.errors)) { if ($t) { Log ('Could not send {0}' -f $t) } }
    Write-Signups $res.events $res.teams
}

function Fetch-Signups {
    $res = Call-Worker 'GET' '/signups' $null
    Write-Signups $res.events $res.teams
}

# -----------------------------------------------------------------------------
# Main loop
# -----------------------------------------------------------------------------
$host.UI.RawUI.WindowTitle = "Cys's Guild Hall - Discord poster"
Log 'Discord poster started. Updates go out when WoW saves (/reload or logout).'
$lastWrite = $null
$lastFetch = [DateTime]::MinValue
$warned = $false
while ($true) {
    $sv = Find-SavedVariables
    if (-not $sv) {
        if (-not $warned) { Log 'Could not find CysGuildHall.lua under WTF\Account\...\SavedVariables. Log in once with Guild Hall on, or set savedVariables in the config.'; $warned = $true }
    } else {
        $t = (Get-Item -LiteralPath $sv).LastWriteTimeUtc
        if ($t -ne $lastWrite) {
            Start-Sleep -Seconds 2   # let WoW finish writing
            try {
                Sync-Game $sv
                $lastWrite = $t
                $lastFetch = Get-Date
            } catch {
                Log ('Error: {0}' -f $_.Exception.Message)
            }
        }
    }
    if (((Get-Date) - $lastFetch).TotalSeconds -ge $SignupsEvery) {
        try { Fetch-Signups } catch { Log ('Could not fetch Discord sign-ups: {0}' -f $_.Exception.Message) }
        $lastFetch = Get-Date
    }
    if ($Once) { break }
    Start-Sleep -Seconds $Poll
}
