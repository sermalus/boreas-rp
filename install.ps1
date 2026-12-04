$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Role = if ($env:BOREAS_ROLE) { $env:BOREAS_ROLE.ToLower().Trim() } else { 'player' }
if ($Role -notin @('player', 'monster', 'leader')) { $Role = 'player' }

$RepoRaw = 'https://raw.githubusercontent.com/sermalus/boreas-rp/main'
$ZipName = if ($Role -eq 'monster') { 'BOREAS_RP_MONSTER.zip' } else { 'BOREAS_RP.zip' }
$CollectionUrl = 'https://steamcommunity.com/sharedfiles/filedetails/?id=3848645326'

Write-Host ''
Write-Host '==================================================' -ForegroundColor Green
Write-Host "  OPERATION FROSTBITE // BOREAS-4 ($($Role.ToUpper()))" -ForegroundColor Green
Write-Host '==================================================' -ForegroundColor Green

function Test-GModDir($dir) {
    if ([string]::IsNullOrWhiteSpace($dir)) { return $false }
    return (Test-Path (Join-Path $dir 'gameinfo.txt')) -or (Test-Path (Join-Path $dir 'addons'))
}

function Find-GModDir {
    $candidates = New-Object System.Collections.Generic.List[string]

    # 1. Steam registry + libraryfolders.vdf
    $steamPaths = @()
    foreach ($reg in @(
        @{ Path = 'HKCU:\Software\Valve\Steam'; Name = 'SteamPath' },
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam'; Name = 'InstallPath' },
        @{ Path = 'HKLM:\SOFTWARE\Valve\Steam'; Name = 'InstallPath' }
    )) {
        try {
            $val = (Get-ItemProperty -Path $reg.Path -Name $reg.Name -ErrorAction Stop).($reg.Name)
            if ($val) { $steamPaths += ($val -replace '/', '\') }
        } catch {}
    }

    foreach ($sp in ($steamPaths | Select-Object -Unique)) {
        $candidates.Add((Join-Path $sp 'steamapps\common\GarrysMod\garrysmod'))
        $vdf = Join-Path $sp 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            try {
                $txt = Get-Content -Path $vdf -Raw -Encoding UTF8
                foreach ($m in [regex]::Matches($txt, '"path"\s+"([^"]+)"')) {
                    $lib = $m.Groups[1].Value -replace '\\\\', '\'
                    $candidates.Add((Join-Path $lib 'steamapps\common\GarrysMod\garrysmod'))
                }
            } catch {}
        }
    }

    # 2. Common locations across all local drives
    foreach ($drv in (Get-PSDrive -PSProvider FileSystem)) {
        $r = $drv.Root
        $candidates.Add((Join-Path $r 'SteamLibrary\steamapps\common\GarrysMod\garrysmod'))
        $candidates.Add((Join-Path $r 'Program Files (x86)\Steam\steamapps\common\GarrysMod\garrysmod'))
        $candidates.Add((Join-Path $r 'Steam\steamapps\common\GarrysMod\garrysmod'))
        $candidates.Add((Join-Path $r 'Games\Steam\steamapps\common\GarrysMod\garrysmod'))
    }

    foreach ($c in ($candidates | Select-Object -Unique)) {
        if (Test-GModDir $c) { return $c }
    }
    return $null
}

$GModDir = if ($env:BOREAS_GMOD_DIR) { $env:BOREAS_GMOD_DIR } else { Find-GModDir }
while (-not (Test-GModDir $GModDir)) {
    Write-Host '[!] Не удалось найти папку Garry''s Mod автоматически.' -ForegroundColor Yellow
    $inputPath = Read-Host 'Вставь путь к папке garrysmod (например D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod)'
    $inputPath = $inputPath.Trim().Trim('"')
    if (Test-GModDir (Join-Path $inputPath 'garrysmod')) {
        $GModDir = Join-Path $inputPath 'garrysmod'
    } else {
        $GModDir = $inputPath
    }
}

Write-Host "[1/4] Найдена папка GMod: $GModDir" -ForegroundColor Cyan

$TmpRoot = Join-Path $env:TEMP ("boreas_install_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$TmpZip  = Join-Path $TmpRoot $ZipName
$TmpExt  = Join-Path $TmpRoot 'extract'
New-Item -ItemType Directory -Force -Path $TmpExt | Out-Null

try {
    $ts = [int][double]::Parse((Get-Date -UFormat %s))
    $ZipUrl = "$RepoRaw/$ZipName`?v=$ts"
    Write-Host "[2/4] Скачивание $ZipName..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri $ZipUrl -OutFile $TmpZip -UseBasicParsing

    Write-Host '[3/4] Установка аддона и конфигов...' -ForegroundColor Cyan
    Expand-Archive -Path $TmpZip -DestinationPath $TmpExt -Force

    $SrcAddon = Join-Path $TmpExt 'files\addons\boreas_rp_core'
    $DstAddon = Join-Path $GModDir 'addons\boreas_rp_core'
    if (-not (Test-Path $SrcAddon)) {
        throw "В архиве не найдена папка files\addons\boreas_rp_core"
    }
    if (Test-Path $DstAddon) {
        Remove-Item -Path $DstAddon -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path (Join-Path $GModDir 'addons') | Out-Null
    Copy-Item -Path $SrcAddon -Destination $DstAddon -Recurse -Force

    $SrcCfg = Join-Path $TmpExt 'files\cfg'
    $DstCfg = Join-Path $GModDir 'cfg'
    if (Test-Path $SrcCfg) {
        New-Item -ItemType Directory -Force -Path $DstCfg | Out-Null
        Copy-Item -Path (Join-Path $SrcCfg '*') -Destination $DstCfg -Recurse -Force
    }

    $DataDir = Join-Path $GModDir 'data'
    New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $DataDir 'boreas_role.txt'), $Role, [System.Text.Encoding]::ASCII)

    Write-Host "[4/4] Готово! Роль установлена: $Role" -ForegroundColor Green
}
finally {
    if (Test-Path $TmpRoot) {
        Remove-Item -Path $TmpRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if (-not $env:BOREAS_NO_OPEN) {
    Write-Host ''
    Write-Host 'Открываю коллекцию Steam Workshop...' -ForegroundColor Cyan
    try {
        Start-Process "steam://openurl/$CollectionUrl"
    } catch {
        try { Start-Process $CollectionUrl } catch {}
    }
}

Write-Host ''
Write-Host '==================================================' -ForegroundColor Green
Write-Host '  УСТАНОВКА ЗАВЕРШЕНА!' -ForegroundColor Green
Write-Host '==================================================' -ForegroundColor Green
Write-Host '1. В открывшейся коллекции Steam нажми "Подписаться на все":'
Write-Host "   $CollectionUrl" -ForegroundColor Yellow
Write-Host '2. В Steam: ПКМ по Garry''s Mod -> Свойства -> Бета-версии -> выбери x86-64.'
Write-Host '3. Перезапусти Garry''s Mod.'
if ($Role -eq 'monster') {
    Write-Host '4. Создай игру: Peer-to-Peer (8 игроков), карта gm_boreas, режим Sandbox.' -ForegroundColor Magenta
}
Write-Host ''
