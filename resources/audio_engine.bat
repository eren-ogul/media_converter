@echo off
chcp 65001 >nul
:: ==================================================================
::  ORTAK SES DONUSTURME MOTORU
::  Kullanim : audio_engine.bat <aac|m4a|mka|mp3|ogg|wav>
::  Ornek    : audio_engine.bat mp3
::
::  - -y -nostdin ile uzerine yazma sorularinda asla takilmaz.
::  - %, !, &, (), bosluk ve Turkce karakterli dosya adlariyla guvenlidir.
::  - Tum medya uzantilarini tarar ve hata durumunda yarim dosyayi siler.
:: ==================================================================
setlocal DisableDelayedExpansion
set "PATH=%~dp0;%PATH%"
set "FORMAT=%~1"
set "sayac=1"

if "%FORMAT%"=="" (
    echo Hata: Hedef ses formati belirtilmedi.
    exit /b 1
)

if not exist "input" mkdir "input"
if not exist "output" mkdir "output"
if not exist "input\input_old" mkdir "input\input_old"

:: --- Format ayarlari ---
if /i "%FORMAT%"=="aac" goto :fmt_aac
if /i "%FORMAT%"=="m4a" goto :fmt_m4a
if /i "%FORMAT%"=="mka" goto :fmt_mka
if /i "%FORMAT%"=="mp3" goto :fmt_mp3
if /i "%FORMAT%"=="ogg" goto :fmt_ogg
if /i "%FORMAT%"=="wav" goto :fmt_wav

echo Hata: Desteklenmeyen ses formati: %FORMAT%
exit /b 1

:fmt_aac
set "BASLIK=AAC (.aac)"
set "ETIKET=(audio)"
set "UZANTI=.aac"
set "SES_AYAR=-c:a aac -b:a 256k"
goto :ayar_bitti

:fmt_m4a
set "BASLIK=M4A (.m4a)"
set "ETIKET=(converted)"
set "UZANTI=.m4a"
set "SES_AYAR=-c:a aac -b:a 256k -movflags +faststart"
goto :ayar_bitti

:fmt_mka
set "BASLIK=MKA Orijinal Ses (.mka)"
set "ETIKET=(only audio)"
set "UZANTI=.mka"
set "SES_AYAR=-c:a copy"
goto :ayar_bitti

:fmt_mp3
set "BASLIK=MP3 (.mp3)"
set "ETIKET=(audio)"
set "UZANTI=.mp3"
set "SES_AYAR=-c:a libmp3lame -b:a 320k"
goto :ayar_bitti

:fmt_ogg
set "BASLIK=OGG Vorbis (.ogg)"
set "ETIKET=(audio)"
set "UZANTI=.ogg"
set "SES_AYAR=-c:a libvorbis -q:a 7"
goto :ayar_bitti

:fmt_wav
set "BASLIK=WAV PCM (.wav)"
set "ETIKET=(audio)"
set "UZANTI=.wav"
set "SES_AYAR=-c:a pcm_s16le -ac 2"
goto :ayar_bitti

:ayar_bitti
set "GENEL=-hide_banner -y -nostdin"

cls
echo ==================================================
echo       EVRENSEL SES DONUSTURME - %BASLIK%
echo ==================================================
echo.

:: Dosya adlari arguman yerine degiskenle aktarilir; boylece call %...% genisletmesi yapmaz.
for %%i in ("input\*.mp4" "input\*.mkv" "input\*.webm" "input\*.avi" "input\*.mov" "input\*.flv" "input\*.mka" "input\*.mp3" "input\*.wav" "input\*.flac" "input\*.ogg" "input\*.m4a") do (
    set "GIRDI=%%~i"
    set "DOSYA_ADI=%%~nxi"
    set "DOSYA_KOKU=%%~ni"
    call :islem
)

echo.
echo ==================================================
echo Tum ses donusturme islemleri bitti.
echo Ciktilar "output" klasorune kaydedildi.
echo ==================================================
exit /b 0


:: ==================================================================
::  Tek bir dosyayi isler.  GIRDI / DOSYA_ADI / DOSYA_KOKU kullanir.
:: ==================================================================
:islem
set "CIKTI=output\%DOSYA_KOKU%_%sayac%%ETIKET%%UZANTI%"
set /a sayac+=1
echo --------------------------------------------------
echo Isleniyor: "%DOSYA_ADI%"

:: --- Dosyada ses akisi var mi? (gecici dosya uzerinden: %...% guvenli) ---
set "A_codec="
ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of default=nw=1:nk=1 "%GIRDI%" > "output\_probe.tmp" 2>nul
for /f "usebackq delims=" %%a in ("output\_probe.tmp") do set "A_codec=%%a"
if exist "output\_probe.tmp" del /q "output\_probe.tmp"

if "%A_codec%"=="" (
    echo Hata: "%DOSYA_ADI%" icinde ses akisi bulunamadi.
    goto :tasi
)

ffmpeg %GENEL% -i "%GIRDI%" -vn %SES_AYAR% "%CIKTI%"
if %errorlevel% neq 0 (
    echo Hata: "%DOSYA_ADI%" donusturulemedi.
    if exist "%CIKTI%" del /q "%CIKTI%"
)

:tasi
move /y "%GIRDI%" "input\input_old\" >nul
echo Tasindi  : "%DOSYA_ADI%" -^> input_old klasorune
exit /b 0
