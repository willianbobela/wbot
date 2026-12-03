@echo off
rem WBOT: aplica o patch no client aberto (ou espera ele abrir). Os arquivos da janela sao lidos desta pasta.
rem Usa o Python portatil da pasta python\ (Windows 10 ou mais novo); sem ele, o Python instalado no PC.
cd /d "%~dp0"
ver | findstr /r /c:" 1[0-9]\.[0-9]" >nul
if errorlevel 1 goto sistema
if exist "%~dp0python\python.exe" (
    "%~dp0python\python.exe" "%~dp0wbot_client.py" --wait
    goto fim
)
:sistema
where python >nul 2>nul
if %errorlevel%==0 (
    python "%~dp0wbot_client.py" --wait
    goto fim
)
where py >nul 2>nul
if %errorlevel%==0 (
    py "%~dp0wbot_client.py" --wait
    goto fim
)
echo The portable Python in the "python" folder needs Windows 10 or newer.
echo On older Windows, install Python 3 (python.org) and run WBOT.bat again.
pause
exit /b 1
:fim
echo.
echo In game, type -wbot in chat (or -wbotr to reload after an update), -interface for the default settings.
pause
