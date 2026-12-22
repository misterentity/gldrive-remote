#!/bin/zsh
# Builds a throwaway copy with sample data and captures each named screen in the simulator.
# Usage: Checks/screens.sh OUTPUT_DIR DEVICE_NAME mode[:dark] ...
set -eu
root=${0:A:h:h}; out=${1:A}; device=$2; shift 2
work=$(mktemp -d); mkdir -p $out
cp -R $root/App $root/Shared $root/Widget $root/Watch $root/WatchShared $root/GlDriveRemote.xcodeproj $root/*.plist $root/*.entitlements $root/*.xcconfig $work
cp $root/Checks/WorkspacePreview.swift $root/Widget/CarDashboard.swift $work/App/
cd $work
sed -i '' 's/RootView()/PreviewHost()/' App/GlDriveRemote.swift
python3 - <<'PY'
import re
p='App/Remote.swift'; s=open(p).read()
s,n=re.subn(r'(func run\(_ name: String,_ args: \[String:J\] = \[:\], progress: \(String\)->Void = \{ _ in \}\) async throws -> J \{\r?\n)',
  r'\1        if let sample = WorkspacePreview.answer(name) { return sample }\n        throw Problem("No sample for "+name)\n',s)
assert n==1
open(p,'w').write(s)
PY
sdk=$(xcrun --sdk iphonesimulator --show-sdk-version)
xcodebuild -quiet -project GlDriveRemote.xcodeproj -scheme GlDriveRemote -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath $work/Build IPHONEOS_DEPLOYMENT_TARGET=$sdk APP_ID_BASE=org.gldrive.remote.workcheck CODE_SIGNING_ALLOWED=NO build
id=$(xcrun simctl create GlDriveScreens $device)
trap "xcrun simctl delete $id" EXIT
xcrun simctl bootstatus $id -b >/dev/null
xcrun simctl install $id $work/Build/Build/Products/Debug-iphonesimulator/GlDriveRemote.app
for item in $@; do
  mode=${item%%:*}; look=light; [[ $item == *:dark ]] && look=dark
  xcrun simctl launch --terminate-running-process $id org.gldrive.remote.workcheck -appearance $look $mode >/dev/null
  # A slow launch captures a blank screen, which compresses to a much smaller file.
  for attempt in 1 2 3 4 5; do
    sleep 4
    xcrun simctl io $id screenshot $out/$mode-$look.png >/dev/null 2>&1
    (( $(stat -f %z $out/$mode-$look.png) > 80000 )) && break
  done
  (( $(stat -f %z $out/$mode-$look.png) > 80000 )) || echo "BLANK $mode"
done
