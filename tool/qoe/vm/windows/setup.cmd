@echo off
rem Unpacks the round's test tree into @T@ as a test copy with an identity and an exe name of its own, and gets its
rem packages. windows-round.sh fetches it and runs it as the signed-in user; @T@\setup.txt says it finished.
set PATH=@FLUTTER@\bin;%PATH%
set JAVA_HOME=@JAVA@
set T=@T@
if exist %T% rmdir /s /q %T%
mkdir %T%
cd /d %T%
curl.exe -s -o qoe.tgz http://@FILES@/qoe.tgz
certutil -hashfile qoe.tgz SHA256 > %T%\hash.txt
tar -xzf qoe.tgz 2> %T%\tar.log
del qoe.tgz
cd /d %T%\skystream
powershell -NoProfile -Command "(Get-Content windows\runner\Runner.rc) -replace '\"CompanyName\", \"dev.akash.skystream\"', '\"CompanyName\", \"@COMPANY@\"' | Set-Content windows\runner\Runner.rc"
powershell -NoProfile -Command "(Get-Content windows\CMakeLists.txt) -replace 'set\(BINARY_NAME \"skystream\"\)', 'set(BINARY_NAME \"@EXE@\")' | Set-Content windows\CMakeLists.txt"
findstr /C:"set(BINARY_NAME" windows\CMakeLists.txt > %T%\ident.txt
findstr /C:"CompanyName" windows\runner\Runner.rc >> %T%\ident.txt
call flutter pub get > %T%\pubget.log 2>&1
echo setup EXIT %ERRORLEVEL% > %T%\setup.txt
