Param(
    [string]$tb = "tb_complex_mac.v",
    [string]$rtlGlob = "rtl\*.v",
    [switch]$OpenVcd
)

# Determine project (fpga) root; script is stored under fpga/scripts/run_tb.ps1
$scriptFolder = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectRoot = Split-Path -Parent $scriptFolder

# Resolve paths
$rtlPaths = Join-Path $projectRoot $rtlGlob
$tbPath = Join-Path $projectRoot ("tb\" + $tb)
$simDir = Join-Path $projectRoot "sim"

if (-not (Test-Path $simDir)) {
    New-Item -Path $simDir -ItemType Directory | Out-Null
}

# Compute output vvp file
$tbName = [System.IO.Path]::GetFileNameWithoutExtension($tb)
$vvpOut = Join-Path $simDir "test_${tbName}.vvp"

Write-Host "Running iverilog on: $rtlPaths and $tbPath"

# Run iverilog
$iverilogCmd = "iverilog -o `"$vvpOut`" $rtlPaths $tbPath"
Write-Host "Cmd: $iverilogCmd"
$iverilogProcess = Start-Process -FilePath iverilog -ArgumentList "-o", $vvpOut, $rtlPaths, $tbPath -NoNewWindow -Wait -PassThru

if ($iverilogProcess.ExitCode -ne 0) {
    Write-Error "iverilog failed with exit code $($iverilogProcess.ExitCode). Check file paths and port names."
    exit $iverilogProcess.ExitCode
}

# Run vvp
Write-Host "Running simulation: vvp $vvpOut"
$vvpProcess = Start-Process -FilePath vvp -ArgumentList $vvpOut -NoNewWindow -Wait -PassThru
if ($vvpProcess.ExitCode -ne 0) {
    Write-Error "vvp failed with exit code $($vvpProcess.ExitCode)."
    exit $vvpProcess.ExitCode
}

Write-Host "Simulation completed: $vvpOut" -ForegroundColor Green
    
    # Optionally launch GTKWAVE with the most recent VCD for this TB
    if ($OpenVcd) {
        # TB should have created a VCD in the project sim folder with conventional name
        $tbBase = [System.IO.Path]::GetFileNameWithoutExtension($tb)
        # Many TB files name the VCD like: lms_filter_wave.vcd; we'll open the first matching *wave*.vcd
        $vcdFile = Get-ChildItem -Path $projectRoot\sim -Filter "*$tbBase*wave*.vcd" -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $vcdFile) {
            Write-Host "Opening VCD: $($vcdFile.FullName)"
            Start-Process -FilePath gtkwave -ArgumentList $vcdFile.FullName
        } else {
            Write-Warning "VCD file not found in sim/ for TB $tb; try looking for *.vcd in the sim folder."
        }
    }
