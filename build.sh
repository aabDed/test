#!/bin/sh
# 不用 Xcode 工程：swiftc 直接编模拟器版宿主 App（和可选的键盘扩展 kb/），临时签名。
set -e
ARCH=$(uname -m)
T="$ARCH-apple-ios15.0-simulator"
SDK=$(xcrun -sdk iphonesimulator --show-sdk-path)
rm -rf build && mkdir -p build/Host.app
xcrun -sdk iphonesimulator swiftc -target "$T" -sdk "$SDK" -O host/main.swift -o build/Host.app/Host
cp host/Info.plist build/Host.app/
if [ -d kb ]; then
  E=build/Host.app/PlugIns/GeomKB.appex; mkdir -p "$E"
  xcrun -sdk iphonesimulator swiftc -target "$T" -sdk "$SDK" -O -application-extension -module-name GeomKB \
    -Xlinker -e -Xlinker _NSExtensionMain kb/*.swift -o "$E/GeomKB"
  cp kb/Info.plist "$E/"
  codesign -f -s - "$E"
fi
codesign -f -s - build/Host.app
echo "built $(ls build/Host.app)"
