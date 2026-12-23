# run.ps1 - run vbl_autoskip.lua against the mock datamodel and assert behaviour.
#   .\run.ps1                      full drive.lua suite (starts in "serve" tutorial phase)
#   .\run.ps1 -Scenario lobby      scenario_lobby.lua + scenario_lobby_drive.lua
# exit code 0 = all checks passed.

param(
    [string]$Scenario = ""
)

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$script = Join-Path $root "vbl_autoskip.lua"

$tools = Join-Path $env:TEMP "luau-cli"
$exe = Join-Path $tools "luau.exe"
if (-not (Test-Path $exe)) {
    New-Item -ItemType Directory -Force -Path $tools | Out-Null
    $zip = Join-Path $tools "luau.zip"
    Write-Host "[*] fetching luau CLI"
    Invoke-WebRequest -Uri "https://github.com/luau-lang/luau/releases/latest/download/luau-windows.zip" -OutFile $zip -UseBasicParsing
    Expand-Archive -Path $zip -DestinationPath $tools -Force
}

$files = @(
    (Join-Path $here "mock.lua"),
    (Join-Path $here "setup.lua")
)
if ($Scenario -ne "") {
    $pre = Join-Path $here ("scenario_" + $Scenario + ".lua")
    if (Test-Path $pre) { $files += $pre }
}
$files += $script
if ($Scenario -ne "") {
    $driveFile = Join-Path $here ("scenario_" + $Scenario + "_drive.lua")
    if (-not (Test-Path $driveFile)) { $driveFile = Join-Path $here "drive.lua" }
} else {
    $driveFile = Join-Path $here "drive.lua"
}
$files += $driveFile

$text = ""
foreach ($f in $files) {
    $text += (Get-Content $f -Raw) + "`n`n"
}
$tag = if ($Scenario -eq "") { "base" } else { $Scenario }
$all = Join-Path $env:TEMP ("vbl_autoskip_all_" + $tag + ".lua")
[System.IO.File]::WriteAllText($all, $text, (New-Object System.Text.UTF8Encoding($false)))

& $exe $all
exit $LASTEXITCODE
