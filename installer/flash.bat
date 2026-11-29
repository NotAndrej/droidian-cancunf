@echo off
rem Flash a Droidian cancunf release into slot B.
rem
rem The moto bootloader refuses these images in bootloader mode ("Preflash
rem validation failed"), so flashing happens in fastbootd. fastbootd is
rem provided by the Android slot, so slot A keeps its Android boot + recovery
rem and must be active when entering fastbootd. Droidian goes to slot B, which
rem is then made active; booting slot A again is the way back to Android.
rem
rem Layout expected next to this script:
rem   platform-tools\fastboot.exe   (plus its two DLLs)
rem   images\boot.img               our kernel + Droidian initramfs   (required)
rem   images\userdata.img           Droidian LVM userdata             (required)
rem   images\vbmeta.img             verification disabled             (required)
rem   images\vendor.img             stock Android vendor HALs         (required)
rem   images\vendor_dlkm.img        stock vendor_dlkm                 (required)
setlocal enabledelayedexpansion

set "here=%~dp0"
set "img=%here%images"
set "ft=%here%platform-tools\fastboot.exe"
if not exist "%ft%" set "ft=fastboot"

for %%f in (boot.img vbmeta.img userdata.img vendor.img vendor_dlkm.img) do (
	if not exist "%img%\%%f" (
		echo missing %img%\%%f 1>&2
		exit /b 1
	)
)

echo ^>^> waiting for a fastboot device
:waitdev
set "dev="
for /f "tokens=1" %%d in ('"%ft%" devices') do if not defined dev set "dev=%%d"
if not defined dev (
	timeout /t 2 /nobreak >nul
	goto waitdev
)

set "product="
for /f "tokens=1,* delims=:" %%a in ('"%ft%" getvar product 2^>^&1') do (
	if /i "%%a"=="product" set "product=%%b"
)
set "product=!product: =!"
if not defined product (
	for /f "tokens=1,* delims=:" %%a in ('"%ft%" getvar all 2^>^&1') do (
		if /i "%%a"=="product" if not defined product set "product=%%b"
	)
	set "product=!product: =!"
)
echo !product! | findstr /i "cancunf" >nul
if errorlevel 1 (
	echo refusing to flash: device reports product='!product!', not cancunf 1>&2
	exit /b 1
)
echo ^>^> device: !product!

if /i not "%~1"=="-y" (
	echo This flashes slot B ^(boot, vbmeta, vendor, vendor_dlkm^) and userdata.
	echo Slot A keeps its Android boot and stays recoverable.
	set /p "answer=Continue? [y/N] "
	if /i not "!answer!"=="y" if /i not "!answer!"=="yes" (
		echo aborted
		exit /b 1
	)
)

rem fastbootd lives in the Android slot, so slot A has to be active to enter it.
"%ft%" getvar is-userspace 2>&1 | findstr /i "is-userspace: yes" >nul
if errorlevel 1 (
	echo ^>^> activating slot A
	"%ft%" --set-active=a >nul 2>&1 || "%ft%" set_active a
	echo ^>^> rebooting into fastbootd
	"%ft%" reboot fastboot
	:waituser
	set "ok="
	"%ft%" getvar is-userspace 2>&1 | findstr /i "is-userspace: yes" >nul && set "ok=1"
	if not defined ok (
		timeout /t 2 /nobreak >nul
		goto waituser
	)
)
echo ^>^> in fastbootd

rem Slot B explicitly; plain names would land on the active (Android) slot.
call :flash boot_b "%img%\boot.img"
call :flash vbmeta_b "%img%\vbmeta.img"
call :flash vendor_b "%img%\vendor.img"
call :flash vendor_dlkm_b "%img%\vendor_dlkm.img"

echo ^>^> flashing userdata
"%ft%" flash userdata "%img%\userdata.img"

echo ^>^> activating slot B
"%ft%" --set-active=b >nul 2>&1
if errorlevel 1 (
	"%ft%" reboot bootloader
	timeout /t 5 /nobreak >nul
	"%ft%" --set-active=b
)

echo ^>^> rebooting into slot B
"%ft%" reboot
echo ^>^> done
exit /b 0

:flash
echo ^>^> flashing %~1
"%ft%" flash %~1 %~2
exit /b 0