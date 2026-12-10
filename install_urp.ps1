$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$ZipName = 'UNIVERSAL_RP_CORE.zip'
$ZipUrlBase = 'https://raw.githubusercontent.com/sermalus/boreas-rp/main/UNIVERSAL_RP_CORE.zip'

Write-Host ''
Write-Host '==================================================' -ForegroundColor Green
Write-Host '  UNIVERSAL RP CORE // INSTALLER' -ForegroundColor Green
Write-Host '==================================================' -ForegroundColor Green

function Test-GModDir($dir) {
    if ([string]::IsNullOrWhiteSpace($dir)) { return $false }
    return (Test-Path (Join-Path $dir 'gameinfo.txt')) -or (Test-Path (Join-Path $dir 'addons'))
}

function Find-GModDir {
    $candidates = New-Object System.Collections.Generic.List[string]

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

$GModDir = if ($env:URP_GMOD_DIR) { $env:URP_GMOD_DIR } else { Find-GModDir }
while (-not (Test-GModDir $GModDir)) {
    Write-Host "[!] Could not find Garry's Mod folder automatically." -ForegroundColor Yellow
    $inputPath = Read-Host 'Enter path to garrysmod folder (e.g. D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod)'
    $inputPath = $inputPath.Trim().Trim('"')
    if (Test-GModDir (Join-Path $inputPath 'garrysmod')) {
        $GModDir = Join-Path $inputPath 'garrysmod'
    } else {
        $GModDir = $inputPath
    }
}

Write-Host "[1/4] Found GMod folder: $GModDir" -ForegroundColor Cyan

$TmpRoot = Join-Path $env:TEMP ('urp_install_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$TmpZip  = Join-Path $TmpRoot $ZipName
$TmpExt  = Join-Path $TmpRoot 'extract'
New-Item -ItemType Directory -Force -Path $TmpExt | Out-Null

try {
    $ts = [int][double]::Parse((Get-Date -UFormat %s))
    $ZipUrl = "$ZipUrlBase`?v=$ts"
    Write-Host "[2/4] Downloading $ZipName..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri $ZipUrl -OutFile $TmpZip -UseBasicParsing

    Write-Host '[3/4] Installing universal_rp_core addon...' -ForegroundColor Cyan
    Expand-Archive -Path $TmpZip -DestinationPath $TmpExt -Force

    $SrcAddon = Join-Path $TmpExt 'universal_rp_core'
    $CheckFile = Join-Path $SrcAddon 'lua\autorun\sh_urp_config.lua'
    if (-not (Test-Path $CheckFile)) {
        throw 'Archive is missing universal_rp_core\lua\autorun\sh_urp_config.lua'
    }

    $AddonsDir = Join-Path $GModDir 'addons'
    New-Item -ItemType Directory -Force -Path $AddonsDir | Out-Null

    $DstAddon = Join-Path $AddonsDir 'universal_rp_core'
    if (Test-Path $DstAddon) {
        Remove-Item -Path $DstAddon -Recurse -Force
    }
    Copy-Item -Path $SrcAddon -Destination $DstAddon -Recurse -Force

    $srcCount = (Get-ChildItem -Path $SrcAddon -Recurse -File).Count
    $dstCount = (Get-ChildItem -Path $DstAddon -Recurse -File).Count
    if ($srcCount -ne $dstCount) {
        throw "File count mismatch after copy: expected $srcCount, got $dstCount"
    }

    Write-Host "[4/4] Done! Installed $dstCount files to addons\universal_rp_core." -ForegroundColor Green
}
finally {
    if (Test-Path $TmpRoot) {
        Remove-Item -Path $TmpRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$ConflictAddon = Join-Path $GModDir 'addons\boreas_rp_core'
if (Test-Path $ConflictAddon) {
    Write-Host ''
    Write-Host '[!] WARNING: Found addons\boreas_rp_core!' -ForegroundColor Yellow
    Write-Host '    Move or remove addons\boreas_rp_core before hosting to avoid HUD/radio/voice conflicts.' -ForegroundColor Yellow
}

Write-Host ''
Write-Host '==================================================' -ForegroundColor Green
Write-Host '  INSTALLATION COMPLETE!' -ForegroundColor Green
Write-Host '==================================================' -ForegroundColor Green
Write-Host "1. In Steam: Garry's Mod -> Properties -> Betas -> select x86-64."
Write-Host '2. Make sure you are subscribed to map gm_vacant_industry and required Workshop addons.'
Write-Host "3. Restart Garry's Mod."
Write-Host '4. Start a Peer-to-Peer Sandbox server on gm_vacant_industry (press F4 in-game to open GM panel).'
Write-Host ''
