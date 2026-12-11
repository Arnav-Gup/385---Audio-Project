param([string]$VivadoBin='D:\Vivado\2022.2\bin', [string[]]$TestNames=@('tb_audio_axi','tb_audio_level','tb_waveform_buffer','tb_waveform_fast','tb_graphics','tb_particle_engine','tb_ui_renderer','tb_audio_clip_library','tb_ddr_clip_library','tb_ddr_clip_axi','tb_pdm_rate_40k','tb_audio_clip_pipeline','tb_audio_speech_cleanup','tb_video_timing','tb_fir_pe','tb_systolic_array','tb_fir_top','tb_audio_pwm','tb_audio_pwm_fractional','tb_pdm_decimator','tb_pdm_decimator_two_stage','tb_audio_pipeline','tb_audio_pipeline_control','tb_audio_compression','tb_schroeder_reverb','tb_voicelab_system'))
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$testDir=Join-Path $root 'build\tests\current'
New-Item -ItemType Directory -Path $testDir -Force | Out-Null
Push-Location $testDir
try {
    $files=@('audio_regs','audio_axi','audio_clip_library','ddr_clip_library','audio_level','waveform_buffer','cdc_snapshot','waveform_renderer','ui_renderer','particle_audio_bands','particle_engine','graphics_top','video_timing','fir_pe','systolic_array','fir_history','fir_coefficients','fir_controller','fir_top','audio_pwm','pdm_capture','pdm_decimator','pdm_decimator_cic','pdm_decimator_two_stage','urbana_headphone_level','audio_speech_cleanup','audio_mac_scheduler','audio_output_gain','schroeder_reverb','audio_pipeline') | ForEach-Object {Join-Path $root "rtl\$_.sv"}
    $files+=Join-Path $root 'reference\385_lab7_2\ip_repo\hdmi_text_controller_1_0\src\font_rom.sv'
    $files+=Join-Path $root 'rtl\ddr_clip_axi.v'
    $files+=Get-ChildItem (Join-Path $root 'tests\tb_*.sv') | ForEach-Object {$_.FullName}
    & (Join-Path $VivadoBin 'xvlog.bat') --sv @files
    if ($LASTEXITCODE -ne 0) {throw 'xvlog failed'}
    foreach($name in $TestNames) {
        & (Join-Path $VivadoBin 'xelab.bat') $name -s $name
        if ($LASTEXITCODE -ne 0) {throw "xelab failed: $name"}
        & (Join-Path $VivadoBin 'xsim.bat') $name -runall -log "$name.log"
        if ($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath "$name.log" -Pattern "PASS:? $name" -Quiet)) {throw "Simulation failed: $name"}
    }
} finally {Pop-Location}
