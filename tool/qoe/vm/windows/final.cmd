@echo off
rem The test identity's app data, with cmd's rmdir. windows-round.sh deletes the fetched scripts after it, one each.
if exist "@HOME@\AppData\Roaming\@COMPANY@" rmdir /s /q "@HOME@\AppData\Roaming\@COMPANY@"
if exist "@HOME@\AppData\Local\@COMPANY@" rmdir /s /q "@HOME@\AppData\Local\@COMPANY@"
