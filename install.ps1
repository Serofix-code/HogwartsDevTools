# Copies the mod into your Hogwarts Legacy UE4SS folder and enables it.
# Usage: .\install.ps1 -GameDir "C:\Program Files (x86)\Steam\steamapps\common\Hogwarts Legacy"
param(
    [string]$GameDir = "C:\Program Files (x86)\Steam\steamapps\common\Hogwarts Legacy"
)

$win64 = Join-Path $GameDir "Phoenix\Binaries\Win64"
$mods = Join-Path $win64 "ue4ss\Mods"
if (-not (Test-Path $mods)) { $mods = Join-Path $win64 "Mods" }
if (-not (Test-Path $mods)) {
    Write-Error "No UE4SS Mods folder found under $win64. Install UE4SS first."
    exit 1
}

$src = Join-Path $PSScriptRoot "mod\HogwartsDevTools"
$dst = Join-Path $mods "HogwartsDevTools"
New-Item -ItemType Directory -Force $dst | Out-Null
Copy-Item -Recurse -Force (Join-Path $src "*") $dst

$list = Join-Path $mods "mods.txt"
if (Test-Path $list) {
    $lines = Get-Content $list
    if (-not ($lines -match "^\s*HogwartsDevTools\s*:")) {
        $out = @("HogwartsDevTools : 1") + $lines
        # No BOM, UE4SS would read it as part of the first mod name.
        [System.IO.File]::WriteAllLines($list, $out, (New-Object System.Text.UTF8Encoding $false))
    }
}
Write-Host "Installed to $dst"
