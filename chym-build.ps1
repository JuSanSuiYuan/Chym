# chym-build.ps1
# Chym Compiler Build Script - Pure NASM Only
# Version: 2026.4.21
# Architecture: Frontend WASM + Backend NASM
# PROHIBITED: Python, C, Go, Rust, V, MoonBit

$ErrorActionPreference = "Stop"

Write-Host "================================================"
Write-Host " Chym Compiler Build Script"
Write-Host " Architecture: Pure NASM + WASM (No Other Langs)"
Write-Host "================================================"

$ProjectRoot = $PSScriptRoot
$SrcDir = Join-Path $ProjectRoot "compiler"
$BinDir = Join-Path $ProjectRoot "bin"
$AsmDir = Join-Path $BinDir "asm"
$WasmDir = Join-Path $BinDir "wasm"

# Create directories
New-Item -ItemType Directory -Force -Path $AsmDir | Out-Null
New-Item -ItemType Directory -Force -Path $WasmDir | Out-Null

Write-Host ""
Write-Host "[1/4] Cleaning old builds..."
Remove-Item "$AsmDir\*.obj" -Force -ErrorAction SilentlyContinue
Remove-Item "$BinDir\chymc.exe" -Force -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "[2/4] Assembling NASM modules..."

# Assemble chym-driver.nasm
$DriverSrc = Join-Path $SrcDir "chym-driver.nasm"
if (Test-Path $DriverSrc) {
    Write-Host "   Assembling: chym-driver.nasm"
    nasm -f win64 $DriverSrc -o "$AsmDir\chym-driver.obj" -Wno-all
    if ($LASTEXITCODE -ne 0) {
        Write-Host "   ERROR: Failed to assemble chym-driver.nasm" -ForegroundColor Red
        exit 1
    }
}

# Assemble chym-wasm-loader.nasm
$LoaderSrc = Join-Path $SrcDir "chym-wasm-loader.nasm"
if (Test-Path $LoaderSrc) {
    Write-Host "   Assembling: chym-wasm-loader.nasm"
    nasm -f win64 $LoaderSrc -o "$AsmDir\chym-wasm-loader.obj" -Wno-all
    if ($LASTEXITCODE -ne 0) {
        Write-Host "   ERROR: Failed to assemble chym-wasm-loader.nasm" -ForegroundColor Red
        exit 1
    }
}

# Assemble chym-codegen-x64.nasm
$CodegenSrc = Join-Path $SrcDir "backend\chym-codegen-x64.nasm"
if (Test-Path $CodegenSrc) {
    Write-Host "   Assembling: chym-codegen-x64.nasm"
    nasm -f win64 $CodegenSrc -o "$AsmDir\chym-codegen.obj" -Wno-all
    if ($LASTEXITCODE -ne 0) {
        Write-Host "   ERROR: Failed to assemble chym-codegen-x64.nasm" -ForegroundColor Red
        exit 1
    }
}

Write-Host ""
Write-Host "[3/4] Linking..."

# Check for available linkers
$LinkerFound = $false

# Try golink
$GolinkPath = Get-Command golink -ErrorAction SilentlyContinue
if ($GolinkPath) {
    Write-Host "   Using: golink"
    & golink /entry _start /console "$AsmDir\chym-driver.obj" kernel32.dll user32.dll msvcrt.dll -o "$BinDir\chymc.exe"
    if ($LASTEXITCODE -eq 0) { $LinkerFound = $true }
}

# Try lld-link (LLVM)
if (-not $LinkerFound) {
    $LldLinkPath = Get-Command lld-link -ErrorAction SilentlyContinue
    if ($LldLinkPath) {
        Write-Host "   Using: lld-link (LLVM)"
        & lld-link /ENTRY:_start /SUBSYSTEM:CONSOLE "$AsmDir\chym-driver.obj" /OUT:"$BinDir\chymc.exe"
        if ($LASTEXITCODE -eq 0) { $LinkerFound = $true }
    }
}

# Try link (MSVC) - CORRECTED with SDK path
if (-not $LinkerFound) {
    $LinkPath = Get-Command "D:\VS\抢先版\VC\Tools\MSVC\14.44.35207\bin\Hostx64\x64\link.exe" -ErrorAction SilentlyContinue
    if ($LinkPath) {
        $SdkKernel32 = "D:\VS\抢先版\SDK\ScopeCppSDK\vc15\SDK\lib\kernel32.lib"
        if (Test-Path $SdkKernel32) {
            Write-Host "   Using: link (MSVC) with SDK kernel32.lib"
            & $LinkPath.Source /ENTRY:_start /SUBSYSTEM:CONSOLE /LARGEADDRESSAWARE:NO "$AsmDir\chym-driver.obj" $SdkKernel32 /OUT:"$BinDir\chymc.exe" /MACHINE:X64
            if ($LASTEXITCODE -eq 0) { $LinkerFound = $true }
        }
    }
}

# Try ld (MinGW)
if (-not $LinkerFound) {
    $LdPath = Get-Command ld -ErrorAction SilentlyContinue
    if ($LdPath) {
        Write-Host "   Using: ld (MinGW)"
        & ld -o "$BinDir\chymc.exe" "$AsmDir\chym-driver.obj" -lkernel32 -luser32 -lmsvcrt
        if ($LASTEXITCODE -eq 0) { $LinkerFound = $true }
    }
}

if (-not $LinkerFound) {
    Write-Host ""
    Write-Host "   WARNING: No linker found!" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "   Please install one of the following linkers:"
    Write-Host "     1. golink    - Download from http://www.godevtool.com"
    Write-Host "     2. lld-link  - Install LLVM: winget install LLVM.LLVM"
    Write-Host "     3. link      - Install Visual Studio Build Tools"
    Write-Host "     4. ld        - Install MinGW-w64"
    Write-Host ""
    Write-Host "   Object files are ready at: $AsmDir"
    Write-Host "   You can link manually after installing a linker."
    exit 1
}

if (Test-Path "$BinDir\chymc.exe") {
    Write-Host ""
    Write-Host "[4/4] Verifying build..."
    Write-Host "   SUCCESS: $BinDir\chymc.exe created" -ForegroundColor Green
} else {
    Write-Host "   ERROR: Executable not found" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "================================================"
Write-Host " Build Complete!"
Write-Host "================================================"
Write-Host ""
Write-Host " To run: bin\chymc.exe -h"
Write-Host ""

exit 0
