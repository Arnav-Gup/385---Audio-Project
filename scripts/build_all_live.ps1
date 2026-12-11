param(
    [string]$VivadoBin='D:\Vivado\2022.2\bin',
    [string]$VitisBin='D:\Vitis\2022.2\bin',
    [switch]$SkipTests,
    [ValidateSet('live','ddr')][string]$Target='live',
    [string]$ProjectDirectory='',
    [string]$OutputDirectory='',
    [string]$VitisWorkspace=''
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    if (!$ProjectDirectory) { $ProjectDirectory=Join-Path $root "vivado_$Target" }
    if (!$OutputDirectory) { $OutputDirectory=Join-Path $root "build\$Target" }
    if (!$VitisWorkspace) { $VitisWorkspace=Join-Path $root "vitis_workspace_$Target" }
    $ProjectDirectory=[System.IO.Path]::GetFullPath($ProjectDirectory)
    $OutputDirectory=[System.IO.Path]::GetFullPath($OutputDirectory)
    $VitisWorkspace=[System.IO.Path]::GetFullPath($VitisWorkspace)
    $stem = "voicelab_$Target"
    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    if (!$SkipTests) { & ./scripts/run_tests.ps1 -VivadoBin $VivadoBin }
    & (Join-Path $VivadoBin 'vivado.bat') -mode batch -source scripts/create_project.tcl -tclargs $Target $ProjectDirectory
    if ($LASTEXITCODE -ne 0) { throw 'Live project generation failed' }
    & (Join-Path $VivadoBin 'vivado.bat') -mode batch -source scripts/build_live.tcl -tclargs $ProjectDirectory $OutputDirectory
    if ($LASTEXITCODE -ne 0) { throw 'Live hardware implementation failed' }
    & (Join-Path $VivadoBin 'vivado.bat') -mode batch -source scripts/audit_build.tcl -tclargs $Target $ProjectDirectory $OutputDirectory
    if ($LASTEXITCODE -ne 0) { throw 'Live implemented netlist audit failed' }
    $firmwareScript='scripts/create_vitis.tcl'
    if (Test-Path (Join-Path $VitisWorkspace 'voicelab_app/.project')) { $firmwareScript='scripts/update_vitis.tcl' }
    & (Join-Path $VitisBin 'xsct.bat') $firmwareScript (Join-Path $OutputDirectory "$stem.xsa") $VitisWorkspace
    if ($LASTEXITCODE -ne 0) { throw 'Live firmware build failed' }
    & (Join-Path $VitisBin '../gnu/microblaze/nt/bin/mb-size.exe') (Join-Path $OutputDirectory "$stem.elf") |
        Tee-Object -FilePath (Join-Path $OutputDirectory 'firmware_size.txt')
    if ($LASTEXITCODE -ne 0) { throw 'Firmware size report failed' }
    python scripts/package_live.py $VitisWorkspace $Target $OutputDirectory
    if ($LASTEXITCODE -ne 0) { throw 'Live artifact verification failed' }
    Write-Host "PASS: matching BIT/XSA/ELF are in $OutputDirectory"
    Write-Host "Program with: xsct scripts/program_live.tcl tcp:127.0.0.1:3121 $Target $OutputDirectory"
} finally { Pop-Location }