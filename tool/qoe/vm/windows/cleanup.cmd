@echo off
rem Deletes the test copy with cmd's rmdir, which removes the plugin links instead of following them into the pub
rem cache: PowerShell's Remove-Item emptied 16 cached packages that way (2026-10-10). Says what it left.
set T=@T@
if exist %T% rmdir /s /q %T%
if exist %T% (echo still there > @HOME@\qoe-cleanup.txt) else (echo removed > @HOME@\qoe-cleanup.txt)
