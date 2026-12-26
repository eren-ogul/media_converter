@echo off
chcp 65001 >nul
:: ==================================================================
::  ORTAK GPU VIDEO DONUSTURME MOTORU
::  Kullanim : video_engine.bat <hedef_yukseklik> <h264|h265>
::  Ornek    : video_engine.bat 720 h265
::
::  - Kucultme (scale_cuda) ve kodlama (NVENC) her zaman GPU'da yapilir.
::  - Video GPU tarafindan donanimsal acilabiliyorsa acma da GPU'da yapilir.
::    Acilamiyorsa (orn. H.264 10-bit, 4:2:2) sadece acma islemi CPU'da yapilir.
::  - Kaynak, hedeften kucukse buyutulmez.
::  - Telefon videolarinin dondurme bilgisi ve HDR renk bilgisi korunur.
::  - %, !, &, (), bosluk ve Turkce karakterli dosya adlariyla guvenlidir.
:: ==================================================================
setlocal DisableDelayedExpansion
set "PATH=%~dp0;%PATH%"
set "HEDEF=%~1"
set "KODEK=%~2"
set "sayac=1"

if "%HEDEF%"=="" (
    echo Hata: Hedef cozunurluk belirtilmedi.
    exit /b 1
)

if not exist "input" mkdir "input"
if not exist "output" mkdir "output"
if not exist "input\input_old" mkdir "input\input_old"

:: --- Kodlayici ayarlari ---
if /i "%KODEK%"=="h265" goto :ayar_h265
set "ENC=h264_nvenc"
set "PIX=nv12"
set "CQ=21"
set "PROFIL=-profile:v high"
goto :ayar_bitti
:ayar_h265
set "ENC=hevc_nvenc"
set "PIX=p010le"
set "CQ=23"
set "PROFIL=-profile:v main10 -tag:v hvc1"
:ayar_bitti

set "GENEL=-hide_banner -y -nostdin"
set "HARITA=-map 0:v:0 -map 0:a? -map_metadata 0"
set "KALITE=-preset p7 -tune hq -rc vbr -cq %CQ% -b:v 0 -spatial-aq 1 -temporal-aq 1 -aq-strength 8 -rc-lookahead 32 -bf 3 -b_ref_mode middle -multipass qres %PROFIL%"
:: Kisa kenar hedefe indirilir (yatay videoda yukseklik, dikey videoda genislik). Asla buyutulmez.
set "OLCEK=scale_cuda=w='if(lt(iw,ih),min(%HEDEF%,trunc(iw/2)*2),-2)':h='if(lt(iw,ih),-2,min(%HEDEF%,trunc(ih/2)*2))':interp_algo=lanczos:format=%PIX%"

cls
echo ==================================================
echo     VIDEO COZUNURLUK DUSURUCU (%HEDEF%p - %ENC% - GPU)
echo ==================================================
echo.

:: Dosya adlari arguman yerine degiskenle aktarilir; boylece call %...% genisletmesi yapmaz.
for %%i in ("input\*.mp4" "input\*.mkv" "input\*.webm" "input\*.avi" "input\*.mov" "input\*.flv") do (
    set "GIRDI=%%~i"
    set "DOSYA_ADI=%%~nxi"
    set "DOSYA_KOKU=%%~ni"
    call :islem
)

echo.
echo ==================================================
echo Tum donusturme islemleri bitti.
echo Kucultulen videolar "output" klasorune kaydedildi.
echo ==================================================
exit /b 0


:: ==================================================================
::  Tek bir dosyayi isler.  GIRDI / DOSYA_ADI / DOSYA_KOKU kullanir.
:: ==================================================================
:islem
set "CIKTI=output\%DOSYA_KOKU%_%sayac%(%HEDEF%p).mp4"
set /a sayac+=1
echo --------------------------------------------------
echo Isleniyor: "%DOSYA_ADI%"

:: --- Videoyu tani (gecici dosya uzerinden: %...% iceren adlarda guvenli) ---
set "V_codec_name="
set "V_pix_fmt="
set "V_height="
set "V_width="
set "V_color_transfer="
set "DONDUR="
set "A_var=0"
set "A_kopya=1"

ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,pix_fmt,width,height,color_transfer -of default=nw=1 "%GIRDI%" > "output\_probe.tmp" 2>nul
for /f "usebackq tokens=1,2 delims==" %%a in ("output\_probe.tmp") do set "V_%%a=%%b"

ffprobe -v error -select_streams v:0 -show_entries stream_side_data=rotation -of default=nw=1:nk=1 "%GIRDI%" > "output\_probe.tmp" 2>nul
for /f "usebackq delims=" %%a in ("output\_probe.tmp") do set "DONDUR=%%a"

ffprobe -v error -select_streams a -show_entries stream=codec_name -of default=nw=1:nk=1 "%GIRDI%" > "output\_probe.tmp" 2>nul
for /f "usebackq delims=" %%a in ("output\_probe.tmp") do call :ses_kontrol %%a

if exist "output\_probe.tmp" del /q "output\_probe.tmp"

if "%V_codec_name%"=="" (
    echo Hata: "%DOSYA_ADI%" icinde video akisi bulunamadi.
    goto :tasi
)

:: --- Ses: AAC/MP3 ise oldugu gibi kopyala, degilse yuksek kaliteli AAC'ye cevir ---
set "SES=-c:a copy"
if "%A_kopya%"=="0" set "SES=-c:a aac -b:a 256k"

:: --- GPU (NVDEC) bu videoyu acabilir mi? ---
set "GPUDEC=0"
for %%c in (h264 hevc av1 vp9 vp8 mpeg1video mpeg2video mpeg4 vc1) do if /i "%V_codec_name%"=="%%c" set "GPUDEC=1"
set "UYGUN=0"
for %%p in (yuv420p yuvj420p nv12 yuv420p10le p010le) do if /i "%V_pix_fmt%"=="%%p" set "UYGUN=1"
if "%UYGUN%"=="0" set "GPUDEC=0"
:: NVIDIA kartlar H.264'te sadece 8-bit 4:2:0 acabilir
if /i "%V_codec_name%"=="h264" if /i not "%V_pix_fmt%"=="yuv420p" if /i not "%V_pix_fmt%"=="yuvj420p" set "GPUDEC=0"

:: --- Bilgilendirmeler ---
set "KISA=%V_height%"
if not "%V_width%"=="" if not "%V_height%"=="" if %V_width% LSS %V_height% set "KISA=%V_width%"
if not "%KISA%"=="" if %KISA% LEQ %HEDEF% echo Bilgi: Kaynak zaten %KISA%p, buyutme yapilmadi (sadece yeniden kodlanacak).
if /i "%KODEK%"=="h264" if /i "%V_color_transfer%"=="smpte2084" echo Bilgi: Bu video HDR. H.264 8-bit oldugu icin renkler soluk gorunebilir, HDR videolar icin H.265 secin.
if /i "%KODEK%"=="h264" if /i "%V_color_transfer%"=="arib-std-b67" echo Bilgi: Bu video HDR. H.264 8-bit oldugu icin renkler soluk gorunebilir, HDR videolar icin H.265 secin.

if "%GPUDEC%"=="0" goto :cpu_ac

:: --- 1. Yol: Acma + kucultme + kodlama tamamen GPU'da ---
ffmpeg %GENEL% -noautorotate -hwaccel cuda -hwaccel_output_format cuda -i "%GIRDI%" %HARITA% -vf "%OLCEK%" -c:v %ENC% %KALITE% %SES% -movflags +faststart "%CIKTI%"
if %errorlevel% equ 0 goto :dondur
echo Bilgi: GPU ile acilamadi, acma islemi CPU ile tekrar deneniyor...
goto :cpu_ac_dene

:cpu_ac
echo Bilgi: GPU bu videoyu donanimsal acamiyor (%V_codec_name% / %V_pix_fmt%). Acma CPU'da, kucultme ve kodlama GPU'da yapilacak.

:cpu_ac_dene
:: --- 2. Yol: Acma CPU'da, kucultme + kodlama GPU'da ---
ffmpeg %GENEL% -noautorotate -init_hw_device cuda=gpu -filter_hw_device gpu -i "%GIRDI%" %HARITA% -vf "format=%PIX%,hwupload_cuda,%OLCEK%" -c:v %ENC% %KALITE% %SES% -movflags +faststart "%CIKTI%"
if %errorlevel% equ 0 goto :dondur
echo Hata: "%DOSYA_ADI%" donusturulemedi.
if exist "%CIKTI%" del /q "%CIKTI%"
goto :tasi

:dondur
:: --- Telefon videolari: dondurme bilgisini kopyalama ile geri ekle (yeniden kodlama yok) ---
if "%DONDUR%"=="" goto :tasi
if "%DONDUR%"=="0" goto :tasi
ffmpeg -hide_banner -v error -nostats -y -nostdin -display_rotation %DONDUR% -i "%CIKTI%" -map 0 -c copy -movflags +faststart "output\_dondurme_gecici.mp4"
if %errorlevel% neq 0 (
    echo Bilgi: Dondurme bilgisi eklenemedi, video yan donuk gorunebilir.
    if exist "output\_dondurme_gecici.mp4" del /q "output\_dondurme_gecici.mp4"
    goto :tasi
)
move /y "output\_dondurme_gecici.mp4" "%CIKTI%" >nul

:tasi
move /y "%GIRDI%" "input\input_old\" >nul
echo Tasindi  : "%DOSYA_ADI%" -^> input_old klasorune
exit /b 0


:: ==================================================================
::  Ses akisi MP4'e kopyalanabilir mi?  %1 = ses codec adi
:: ==================================================================
:ses_kontrol
set "A_var=1"
if /i "%~1"=="aac" exit /b 0
if /i "%~1"=="mp3" exit /b 0
set "A_kopya=0"
exit /b 0
