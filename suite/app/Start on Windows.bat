@echo off
rem Starts Protopilot. It opens its own window; closing that one ends it.
title Protopilot
cd /d "%~dp0"
if not exist protopilot_app.py goto zipped
call :find
if defined PY goto run
echo.
echo  Protopilot runs on Python, which is free and not on this computer yet.
echo.
where winget >nul 2>nul
if errorlevel 1 goto byhand
choice /c YN /n /m " Shall Windows install it now, only for you, about 30 MB? [Y/N] "
if errorlevel 2 goto byhand
echo.
winget install --exact --id Python.Python.3.13 --source winget --scope user
call :find
if defined PY goto run
:byhand
echo.
echo  Get it here, install it, then start this file again:
echo.
echo     https://www.python.org/downloads/
echo.
pause
exit /b 1
:zipped
echo.
echo  This file is still inside the zip. Right-click the zip, choose "Extract all",
echo  and start it from the new folder.
echo.
pause
exit /b 1
:run
rem without this black window, if Python can do that. With words behind the name (--port 8000) it stays, to read what the program says
if not "%~1"=="" goto console
set PYW=%PY:python.exe=pythonw.exe%
set PYW=%PYW:py -3=pyw -3%
%PYW% -c "" >nul 2>nul
if errorlevel 1 goto console
start "" %PYW% protopilot_app.py
exit /b
:console
%PY% protopilot_app.py %*
if errorlevel 1 pause
exit /b
:find
set "PY="
call :try py -3
for %%V in (313 314 312 311 310) do if not defined PY if exist "%LOCALAPPDATA%\Programs\Python\Python%%V\python.exe" call :try "%LOCALAPPDATA%\Programs\Python\Python%%V\python.exe"
if not defined PY call :try python.exe
exit /b
:try
%* -c "import sys; sys.exit(sys.version_info < (3, 9))" >nul 2>nul
if not errorlevel 1 set PY=%*
exit /b
