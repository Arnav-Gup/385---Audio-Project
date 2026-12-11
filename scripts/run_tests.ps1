param(
    [string]$VivadoBin='D:\Vivado\2022.2\bin',
    [string[]]$TestNames=@(
        'tb_audio_axi','tb_audio_clip_library','tb_audio_clip_pipeline','tb_audio_effect_modes',
        'tb_audio_effect_stack','tb_audio_level','tb_audio_lms_pipeline','tb_audio_pipeline_control','tb_audio_compression','tb_audio_pipeline','tb_playback_rate_step','tb_audio_pwm_fractional',
        'tb_audio_pwm','tb_audio_speech_cleanup','tb_ddr_clip_axi','tb_ddr_clip_library',
        'tb_echo_effect','tb_fir_pe','tb_fir_top','tb_graphics','tb_reactive_particles','tb_audio_effect_modes_ddr','tb_schroeder_reverb','tb_pdm_decimator_two_stage',
        'tb_pdm_decimator','tb_pdm_rate_40k','tb_robot_effect','tb_shared_fir_spectrum',
        'tb_systolic_array','tb_ui_renderer','tb_video_timing','tb_voicelab_system',
        'tb_waveform_buffer','tb_waveform_fast'
    )
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$testDir=Join-Path $root 'build\tests\current'
New-Item -ItemType Directory -Path $testDir -Force | Out-Null
Push-Location $testDir
try {
    $files=Get-ChildItem (Join-Path $root 'rtl\*.sv') | ForEach-Object {$_.FullName}
    $files+=Join-Path $root 'rtl\ddr_clip_axi.v'
    $files+=Join-Path $root 'reference\385_lab7_2\ip_repo\hdmi_text_controller_1_0\src\font_rom.sv'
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
