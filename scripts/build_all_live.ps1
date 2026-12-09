param(
    [string]$VivadoBin='D:\Vivado\2022.2\bin',
    [string]$VitisBin='D:\Vitis\2022.2\bin',
    [switch]$SkipTests,
    [ValidateSet('live','ddr')][string]$Target='live'
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    $output = "build/$Target"
    $stem = "voicelab_$Target"
    $workspace = "vitis_workspace_$Target"
    New-Item -ItemType Directory -Path build -Force | Out-Null
    if (!$SkipTests) { & ./scripts/run_tests.ps1 -VivadoBin $VivadoBin }
    & (Join-Path $VivadoBin 'vivado.bat') -mode batch -source scripts/create_project.tcl -tclargs $Target
    if ($LASTEXITCODE -ne 0) { throw 'Live project generation failed' }
    & (Join-Path $VivadoBin 'vivado.bat') -mode batch -source scripts/build_live.tcl -tclargs "vivado_$Target"
    if ($LASTEXITCODE -ne 0) { throw 'Live hardware implementation failed' }
    & (Join-Path $VivadoBin 'vivado.bat') -mode batch -source scripts/audit_build.tcl -tclargs $Target
    if ($LASTEXITCODE -ne 0) { throw 'Live implemented netlist audit failed' }
    $firmwareScript='scripts/create_vitis.tcl'
    if (Test-Path "$workspace/voicelab_app/.project") { $firmwareScript='scripts/update_vitis.tcl' }
    & (Join-Path $VitisBin 'xsct.bat') $firmwareScript "$output/$stem.xsa"
    if ($LASTEXITCODE -ne 0) { throw 'Live firmware build failed' }
    & (Join-Path $VitisBin '../gnu/microblaze/nt/bin/mb-size.exe') "$output/$stem.elf" | Tee-Object -FilePath "$output/firmware_size.txt"
    if ($LASTEXITCODE -ne 0) { throw 'Firmware size report failed' }
    python scripts/package_live.py $workspace $Target
    if ($LASTEXITCODE -ne 0) { throw 'Live artifact verification failed' }
    Write-Host "PASS: matching BIT/XSA/ELF are in $output"
} finally { Pop-Location }
