#!/bin/bash
# Unpacks the round's test tree into @T@ under the test identity and gets its packages (run as @USER@);
# @T@/setup.txt says it finished.
set -u
T=@T@
rm -rf $T && mkdir -p $T && cd $T
curl -s -o qoe.tgz http://@FILES@/qoe.tgz && sha256sum qoe.tgz | cut -c1-16 > $T/hash.txt && tar -xzf qoe.tgz && rm -f qoe.tgz
cd skystream
# Both of the owner's ids become the test identity: the round builds the preview channel (plan 2A), whose own
# branch of linux/CMakeLists.txt would otherwise name the owner's preview app.
sed -i 's/set(APPLICATION_ID "dev.akash.skystream")/set(APPLICATION_ID "@APPID@")/' linux/CMakeLists.txt
sed -i 's/set(APPLICATION_ID "dev.akash.skystream.preview")/set(APPLICATION_ID "@APPID@")/' linux/CMakeLists.txt
grep -n 'set(APPLICATION_ID' linux/CMakeLists.txt > $T/appid.txt
export PATH=@FLUTTER@/bin:$PATH
unset JAVA_HOME
flutter pub get > $T/pubget.log 2>&1
echo "setup EXIT $?" > $T/setup.txt
