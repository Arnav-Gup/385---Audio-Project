param([string]$VivadoBin='D:\Vivado\2022.2\bin')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$testDir=Join-Path $root 'build\tests'
New-Item -ItemType Directory -Path $testDir -Force | Out-Null
Push-Location $testDir
try {
    $files=@('audio_regs','audio_axi','audio_level','waveform_buffer','cdc_snapshot','waveform_renderer','ui_renderer','graphics_top','video_timing') | ForEach-Object {Join-Path $root "rtl\$_.sv"}
    $files+=Join-Path $root 'reference\385_lab7_2\ip_repo\hdmi_text_controller_1_0\src\font_rom.sv'
    $files+=Get-ChildItem (Join-Path $root 'tests\tb_*.sv') | ForEach-Object {$_.FullName}
    & (Join-Path $VivadoBin 'xvlog.bat') --sv @files
    if ($LASTEXITCODE -ne 0) {throw 'xvlog failed'}
    foreach($name in @('tb_audio_axi','tb_audio_level','tb_waveform_buffer','tb_waveform_fast','tb_graphics','tb_video_timing')) {
        & (Join-Path $VivadoBin 'xelab.bat') $name -s $name
        if ($LASTEXITCODE -ne 0) {throw "xelab failed: $name"}
        & (Join-Path $VivadoBin 'xsim.bat') $name -runall -log "$name.log"
        if ($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath "$name.log" -SimpleMatch "PASS $name" -Quiet)) {throw "Simulation failed: $name"}
    }
} finally {Pop-Location}
