@echo off
REM chym-build.bat
REM Chym 编译器构建脚本 - 仅使用 NASM
REM Version: 2026.4.21
REM 架构: 前端 WASM + 后端 NASM
REM 禁止使用 Python、C、Go、Rust、V、MoonBit

setlocal enabledelayedexpansion

echo ================================================
echo  Chym Compiler Build Script
echo  Architecture: Pure NASM + WASM
echo ================================================

REM 设置路径
set PROJECT_ROOT=%~dp0
set SRC_DIR=%PROJECT_ROOT%compiler
set BIN_DIR=%PROJECT_ROOT%bin
set ASM_DIR=%BIN_DIR%\asm
set WASM_DIR=%BIN_DIR%\wasm

REM 创建输出目录
if not exist "%ASM_DIR%" mkdir "%ASM_DIR%"
if not exist "%WASM_DIR%" mkdir "%WASM_DIR%"

echo.
echo [1/4] Cleaning old builds...
if exist "%ASM_DIR%\*.obj" del /Q "%ASM_DIR%\*.obj"
if exist "%BIN_DIR%\chymc.exe" del /Q "%BIN_DIR%\chymc.exe"

echo.
echo [2/4] Assembling NASM modules...
echo.

REM 汇编编译器驱动
if exist "%SRC_DIR%\chym-driver.nasm" (
    echo   Assembling: chym-driver.nasm
    nasm -f win64 "%SRC_DIR%\chym-driver.nasm" -o "%ASM_DIR%\chym-driver.obj"
    if errorlevel 1 (
        echo   ERROR: Failed to assemble chym-driver.nasm
        exit /b 1
    )
)

REM 汇编 WASM 加载器
if exist "%SRC_DIR%\chym-wasm-loader.nasm" (
    echo   Assembling: chym-wasm-loader.nasm
    nasm -f win64 "%SRC_DIR%\chym-wasm-loader.nasm" -o "%ASM_DIR%\chym-wasm-loader.obj"
    if errorlevel 1 (
        echo   ERROR: Failed to assemble chym-wasm-loader.nasm
        exit /b 1
    )
)

REM 汇编代码生成器
if exist "%SRC_DIR%\backend\chym-codegen-x64.nasm" (
    echo   Assembling: chym-codegen-x64.nasm
    nasm -f win64 "%SRC_DIR%\backend\chym-codegen-x64.nasm" -o "%ASM_DIR%\chym-codegen.obj"
    if errorlevel 1 (
        echo   ERROR: Failed to assemble chym-codegen-x64.nasm
        exit /b 1
    )
)

echo.
echo [3/4] Linking...
echo.

REM 查找链接器
set LINKER_FOUND=0

REM 尝试 golink
where golink >nul 2>&1
if %errorlevel% equ 0 (
    echo   Using: golink
    golink /entry _start /console "%ASM_DIR%\chym-driver.obj" kernel32.dll user32.dll msvcrt.dll -o "%BIN_DIR%\chymc.exe"
    set LINKER_FOUND=1
)

REM 尝试 lld-link (LLVM)
if %LINKER_FOUND% equ 0 (
    where lld-link >nul 2>&1
    if %errorlevel% equ 0 (
        echo   Using: lld-link
        lld-link /ENTRY:_start /SUBSYSTEM:CONSOLE "%ASM_DIR%\chym-driver.obj" /OUT:"%BIN_DIR%\chymc.exe" kernel32.lib user32.lib msvcrt.lib
        set LINKER_FOUND=1
    )
)

REM 尝试 Go 链接器
if %LINKER_FOUND% equ 0 (
    where link >nul 2>&1
    if %errorlevel% equ 0 (
        echo   Using: link (MSVC)
        link /ENTRY:_start /SUBSYSTEM:CONSOLE "%ASM_DIR%\chym-driver.obj" /OUT:"%BIN_DIR%\chymc.exe"
        set LINKER_FOUND=1
    )
)

REM 尝试 ld (MinGW)
if %LINKER_FOUND% equ 0 (
    where ld >nul 2>&1
    if %errorlevel% equ 0 (
        echo   Using: ld (MinGW)
        ld -o "%BIN_DIR%\chymc.exe" "%ASM_DIR%\chym-driver.obj" -lkernel32 -luser32 -lmsvcrt
        set LINKER_FOUND=1
    )
)

if %LINKER_FOUND% equ 0 (
    echo.
    echo   WARNING: No linker found!
    echo.
    echo   Please install one of the following linkers:
    echo     1. golink    - Download from http://www.godevtool.com/GolangTools.html
    echo     2. lld-link  - Part of LLVM (Install via: winget install LLVM)
    echo     3. link      - Part of Visual Studio Build Tools
    echo     4. ld        - Part of MinGW-w64
    echo.
    echo   Object files are ready at: %ASM_DIR%
    echo   You can link manually after installing a linker.
    exit /b 1
)

if errorlevel 1 (
    echo   ERROR: Linking failed
    exit /b 1
)

echo.
echo [4/4] Verifying build...
if exist "%BIN_DIR%\chymc.exe" (
    echo   SUCCESS: %BIN_DIR%\chymc.exe created
) else (
    echo   ERROR: Executable not found
    exit /b 1
)

echo.
echo ================================================
echo  Build Complete!
echo ================================================
echo.
echo  To run: bin\chymc.exe -h
echo.

endlocal
exit /b 0
