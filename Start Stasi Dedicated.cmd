@echo off
call "%~dp0Start Stasi.cmd" --dedicated %*
exit /b %ERRORLEVEL%
