@echo off
rem Builds the miniblink demo against an unpacked miniblink SDK package.
rem
rem   set MB_SDK=D:\path\to\miniblink-4975-win
rem   set MB_ARCH=x64            (x64 or x86, default x64)
rem   build.bat
rem
rem The SDK package is the one produced by .github/workflows/windows-build.yml:
rem   include\mb.h, include\wke.h, include\wkedefine.h
rem   x64\miniblink_4975_x64.dll, x86\miniblink_4975_x32.dll
setlocal

if "%MB_SDK%"=="" (
    echo [ERROR] MB_SDK is not set. Point it at an unpacked miniblink package.
    echo         Example: set MB_SDK=D:\Downloads\miniblink-4975-win
    exit /b 1
)
if "%MB_ARCH%"=="" set MB_ARCH=x64
if /i "%MB_ARCH%"=="x64" (
    set VCVARS=vcvars64.bat
    set MB_DLL=miniblink_4975_x64.dll
    set MB_DLL_DIR=x64
) else (
    set VCVARS=vcvars32.bat
    set MB_DLL=miniblink_4975_x32.dll
    set MB_DLL_DIR=x86
)

set VCVARS_PATH=C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\%VCVARS%
if not exist "%VCVARS_PATH%" (
    echo [ERROR] vcvars not found: %VCVARS_PATH%
    exit /b 1
)

call "%VCVARS_PATH%" >nul 2>&1
if errorlevel 1 (
    echo [ERROR] failed to initialize MSVC environment
    exit /b 1
)

cd /d "%~dp0"

echo [1/3] compiling demo.cpp (%MB_ARCH%) ...
cl /nologo /std:c++17 /EHsc /MT /O2 /W3 /I"%MB_SDK%\include" demo.cpp /Fe:demo.exe ^
   /link /SUBSYSTEM:CONSOLE user32.lib gdi32.lib kernel32.lib
if errorlevel 1 (
    echo [ERROR] compile failed
    exit /b 1
)

echo [2/3] copying runtime files ...
copy /y "%MB_SDK%\%MB_DLL_DIR%\%MB_DLL%" . >nul
if errorlevel 1 (
    echo [ERROR] failed to copy %MB_DLL%
    exit /b 1
)

echo [3/3] done.
echo.
echo   output : %~dp0demo.exe
echo   run    : demo.exe
echo   autoclose: demo.exe /autoclose
echo.
endlocal
