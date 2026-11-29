@echo off
rem Flash a Droidian cancunf release.
rem
rem The moto bootloader refuses these images in bootloader mode ("Preflash
rem validation failed"), so everything happens in fastbootd, which also routes
rem logical partitions to the active slot. cancunf is virtual A/B, so the
rem inactive slot's super partitions are empty stubs: never flash them.
rem
rem Layout expected next to this script:
rem   platform-tools\fastboot.exe   (plus its two DLLs)
rem   images\boot.img               our kernel + Droidian initramfs   (required)
rem   images\rootfs.img             Droidian rootfs -> userdata      (required)
rem   images\vbmeta.img             verification disabled            (required)
rem   images\vendor.img             stock Android vendor HALs        (required)
rem   images\vendor_dlkm.img        stock vendor_dlkm                (required)
setlocal enabledelayedexpansion

set "here=%~dp0"
set "img=%here%images"
set "ft=%here%platform-tools\fastboot.exe"
if not exist "%ft%" set "ft=fastboot"

for %%f in (boot.img vbmeta.img rootfs.img vendor.img vendor_dlkm.img) do (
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
	echo This replaces boot, vbmeta, vendor, vendor_dlkm and userdata.
	set /p "answer=Continue? [y/N] "
	if /i not "!answer!"=="y" if /i not "!answer!"=="yes" (
		echo aborted
		exit /b 1
	)
)

rem fastbootd is mandatory: the bootloader refuses these images.
"%ft%" getvar is-userspace 2>&1 | findstr /i "is-userspace: yes" >nul
if errorlevel 1 (
	echo ^>^> switching to fastbootd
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

rem Plain names: fastbootd maps them onto the active slot, which is what a
rem virtual A/B device needs.
call :flash boot "%img%\boot.img"
call :flash vbmeta "%img%\vbmeta.img"
call :flash vendor "%img%\vendor.img"
call :flash vendor_dlkm "%img%\vendor_dlkm.img"

echo ^>^> flashing rootfs to userdata
"%ft%" flash userdata "%img%\rootfs.img"

echo ^>^> rebooting
"%ft%" reboot
echo ^>^> done
exit /b 0

:flash
echo ^>^> flashing %~1
"%ft%" flash %~1 %~2
exit /b 0
