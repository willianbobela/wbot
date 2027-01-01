@echo off
rem WBOT: aplica o patch no client aberto (ou espera ele abrir). Os arquivos da janela sao lidos desta pasta.
rem Usa o Python portatil da pasta python\ (Windows 10 ou mais novo); sem ele, o Python instalado no PC.
cd /d "%~dp0"
if not exist "%~dp0wbot_app\wbot_client.py" (
    echo The folder "wbot_app" is missing: extract the full WBOT zip here.
    pause
    exit /b 1
)
rem v3.5: these 3 files moved to the wbot_app folder; the old copies next to this file are not used any more
for %%f in (wbot_client.py wbot_login.py wbot_barra.py) do if exist "%~dp0%%f" del "%~dp0%%f"
ver | findstr /r /c:" 1[0-9]\.[0-9]" >nul
if errorlevel 1 goto sistema
if exist "%~dp0python\python.exe" (
    "%~dp0python\python.exe" "%~dp0wbot_app\wbot_client.py" --wait
    goto fim
)
:sistema
where python >nul 2>nul
if %errorlevel%==0 (
    python "%~dp0wbot_app\wbot_client.py" --wait
    goto fim
)
where py >nul 2>nul
if %errorlevel%==0 (
    py "%~dp0wbot_app\wbot_client.py" --wait
    goto fim
)
echo The portable Python in the "python" folder needs Windows 10 or newer.
echo On older Windows, install Python 3 (python.org) and run WBOT.bat again.
pause
exit /b 1
:fim
rem v3.9: 77 = a newer WBOT.bat took over: this window closes by itself
if errorlevel 77 if not errorlevel 78 exit /b 0
echo.
echo In game, type -wbot in chat (or -wbotr to reload after an update), -interface for the default settings.
pause
