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
$first = 82                             # updates until the first glass is up
$round = 297                            # updates in a round after that
$updates = $first + 2 * $round

function Invoke-Step($name, $program, $arguments) {
    Write-Host "== $name"
    & $program @arguments
    if ($LASTEXITCODE -ne 0) { throw "$name failed" }
}

# Start a program without waiting for it; its output goes to a file.
function Start-Step($file, $program, $arguments) {
    $job = Start-Process $program $arguments -NoNewWindow -PassThru `
        -RedirectStandardOutput "builds/$file.txt" `
        -RedirectStandardError "builds/$file.err"
    $null = $job.Handle                 # needed to read ExitCode later
    $job
}

# Wait for such programs, show what they said, and stop if one failed.
function Wait-Steps($jobs, $files) {
    $jobs | ForEach-Object { $_.WaitForExit() }
    foreach ($file in $files) {
        Get-Content "builds/$file.txt", "builds/$file.err" | Write-Host
    }
    if ($jobs | Where-Object { $_.ExitCode -ne 0 }) { throw 'A test failed' }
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

# The test of the scene comes first: the later steps use its screens
Invoke-Step 'Compare with the Python model' $python @(
    'tools/harness/test_liquid.py', 'builds/water-tank.bin',
    'builds/water-tank.sym', "$updates", 'builds/water-tank_frames.bin',
    'builds/water-tank_times.json')
Invoke-Step 'Tape' '.\bin2tap.exe' @('-a', '32768', '-r', '32768', '-c', '24575',
    '-b', '-n', 'water-tank', '-o', 'builds/water-tank.tap',
    'builds/water-tank.bin')
Write-Host '== Shake the balls, load the tape and watch it, make the pictures'
$program = 'builds/water-tank.bin', 'builds/water-tank.sym'
$jobs = @()
$files = @()
foreach ($shove in 60, 120, 250) {      # the tipping glass pulls with 107
    $files += "shaking$shove"
    $jobs += Start-Step "shaking$shove" $python (
        @('tools/harness/test_shaking.py') + $program + '3000', "$shove", "$shove")
}
$files += 'tape'
$jobs += Start-Step 'tape' $python (@('tools/harness/test_tape.py',
    'builds/water-tank.tap') + $program + 'builds/water-tank_frames.bin')
$files += 'pictures'
$jobs += Start-Step 'pictures' $imagePython @('tools/harness/images.py',
    'builds/water-tank_frames.bin', 'builds/water-tank.png', '10', '20', '16',
    'builds/water-tank.gif', 'builds/water-tank_times.json', "$first", "$round")
Wait-Steps $jobs $files
Write-Host 'Built builds/water-tank.tap and builds/water-tank.gif'
if ($Run) {
    & "$speccy\Speccy.exe" -48 -fasttap "$PSScriptRoot\builds\water-tank.tap"
}
