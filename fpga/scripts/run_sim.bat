@echo off
REM ============================================================
REM  LMS 自适应滤波器 Verilog 仿真脚本
REM  工具链: iverilog + vvp + GTKWave
REM ============================================================

setlocal enabledelayedexpansion

REM 设置路径
set SCRIPT_DIR=%~dp0
set PROJECT_DIR=%SCRIPT_DIR%..
set RTL_DIR=%PROJECT_DIR%\rtl
set TB_DIR=%PROJECT_DIR%\tb
set SIM_DIR=%PROJECT_DIR%\sim

REM 默认测试平台 (可通过命令行参数指定)
set TB_NAME=tb_complex_mult
if not "%1"=="" set TB_NAME=%1

echo.
echo ============================================================
echo   LMS Filter Verilog Simulation
echo   Testbench: %TB_NAME%
echo ============================================================
echo.

REM 检查 iverilog 是否可用
where iverilog >nul 2>nul
if errorlevel 1 (
    echo [ERROR] iverilog not found in PATH!
    echo Please install Icarus Verilog and add to PATH.
    pause
    exit /b 1
)

REM 创建仿真输出目录
if not exist "%SIM_DIR%" mkdir "%SIM_DIR%"

REM ============================================================
REM  Step 1: 编译
REM ============================================================
echo [1/3] Compiling Verilog sources...

iverilog -g2005-sv -o "%SIM_DIR%\%TB_NAME%.out" -I "%RTL_DIR%" "%RTL_DIR%\*.v" "%TB_DIR%\%TB_NAME%.v" 2>&1

if errorlevel 1 (
    echo.
    echo [ERROR] Compilation FAILED!
    pause
    exit /b 1
)
echo       Compilation successful.

REM ============================================================
REM  Step 2: 仿真
REM ============================================================
echo.
echo [2/3] Running simulation...

cd /d "%SIM_DIR%"
vvp "%TB_NAME%.out" 2>&1

if errorlevel 1 (
    echo.
    echo [ERROR] Simulation FAILED!
    pause
    exit /b 1
)
echo       Simulation completed.

REM ============================================================
REM  Step 3: 波形查看
REM ============================================================
echo.

REM 查找生成的 VCD 文件
set VCD_FILE=
for %%f in (*.vcd) do set VCD_FILE=%%f

if defined VCD_FILE (
    echo [3/3] Found waveform: %VCD_FILE%
    echo       Opening GTKWave...
    start "" gtkwave "%VCD_FILE%"
) else (
    echo [3/3] No VCD file generated.
)

echo.
echo ============================================================
echo   Simulation Done!
echo ============================================================

cd /d "%SCRIPT_DIR%"
pause
