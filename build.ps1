# Build Water Tank: tables, program, tests, tape and pictures.
# Usage: powershell -ExecutionPolicy Bypass -File build.ps1 [-Run]
# -Run opens the finished tape in Speccy. Any error, warning or failed
# test stops the build.
param([switch]$Run)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$python = "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe"  # SkoolKit
$imagePython = 'C:\Python314\python.exe'                            # Pillow
$speccy = 'C:\Users\Jeff\Desktop\Coding-Projects\Speccy'
$updates = 144                          # one round of the scene: END_AT

function Invoke-Step($name, $program, $arguments) {
    Write-Host "== $name"
    & $program @arguments
    if ($LASTEXITCODE -ne 0) { throw "$name failed" }
}

New-Item -ItemType Directory -Force builds, src\gen | Out-Null
Invoke-Step 'Tables' $python @('tools/liquid/make_liquid_tables.py', 'src/gen')

# The assembler reports to stderr and does not fail on a warning, so read
# its last line. cmd joins the two outputs; PowerShell 5 would stop on them
Write-Host '== Assemble'
$report = cmd /c ("`"$speccy\sjasm\sjasmplus.exe`" --nologo --msg=all " +
    '--color=off --inc=src/gen --lst=builds/water-tank.lst ' +
    '--sym=builds/water-tank.sym main.asm 2>&1')
$failed = $LASTEXITCODE -ne 0
$report | Where-Object { $_ -match 'error:|warning|^Errors:' } | Write-Host
if ($failed -or -not ($report -match '^Errors: 0, warnings: 0,')) {
    throw 'Assemble failed'
}

Invoke-Step 'Compare with the Python model' $python @(
    'tools/harness/test_liquid.py', 'builds/water-tank.bin',
    'builds/water-tank.sym', "$updates", 'builds/water-tank_frames.bin',
    'builds/water-tank_times.json')
Invoke-Step 'Tape' '.\bin2tap.exe' @('-a', '32768', '-r', '32768', '-c', '32767',
    '-b', '-n', 'water-tank', '-o', 'builds/water-tank.tap',
    'builds/water-tank.bin')
Invoke-Step 'Load the tape and watch it' $python @('tools/harness/test_tape.py',
    'builds/water-tank.tap', 'builds/water-tank.bin', 'builds/water-tank.sym',
    'builds/water-tank_frames.bin')
Invoke-Step 'Pictures' $imagePython @('tools/harness/images.py',
    'builds/water-tank_frames.bin', 'builds/water-tank.png', '2', '9', '16',
    'builds/water-tank.gif', 'builds/water-tank_times.json')
Write-Host 'Built builds/water-tank.tap and builds/water-tank.gif'
if ($Run) {
    & "$speccy\Speccy.exe" -48 -fasttap "$PSScriptRoot\builds\water-tank.tap"
}
