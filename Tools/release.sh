#!/bin/bash
# Archives and uploads AMS Camera Companion (was Photo Companion) to TestFlight from this Mac.   Tools/release.sh <build number> [ios|mac|both]
# Uses Martin's ADMIN App Store Connect key; the issuer ID is read from his memory note by asc.py.
# App Store Connect app id: 6840654301. Afterwards check GET /v1/apps/6840654301/buildUploads for Apple's verdict.
set -e
cd "$(dirname "$0")/.."
BUILD="${1:?build number, e.g. 1}"
WHICH="${2:-both}"
KEY="/Users/martinschabbauer/Documents/01 Leisure/30 App Development/Apple Developer/AMS PARA/p8 file - Admin/AuthKey_63M2792NNV.p8"
ASC="${ASC_PY:-/Users/martinschabbauer/Documents/01 Leisure/30 App Development/AMS Packing App/private/release-tools/asc.py}"
ISSUER=$(python3 -c "import importlib.util,sys; s=importlib.util.spec_from_file_location('asc','$ASC'); m=importlib.util.module_from_spec(s); sys.argv=['x']; s.loader.exec_module(m); print(m.issuer())")
OUT="${TMPDIR:-/tmp}/AMSPhotoCompanion-release"; mkdir -p "$OUT"
xcodegen generate >/dev/null
one() {   # one <name> <destination>
  echo "== archive $1 build $BUILD"
  xcodebuild archive -project AMSPhotoCompanion.xcodeproj -scheme AMSPhotoCompanion -destination "$2" \
    -archivePath "$OUT/$1.xcarchive" -derivedDataPath "$OUT/dd-$1" CURRENT_PROJECT_VERSION="$BUILD" \
    -allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID 63M2792NNV -authenticationKeyIssuerID "$ISSUER" \
    2>&1 | grep -E "error:|warning: .*provision|ARCHIVE (SUCCEEDED|FAILED)" | sort -u
  echo "== upload $1"
  rm -rf "${OUT:?}/export-$1"
  xcodebuild -exportArchive -archivePath "$OUT/$1.xcarchive" -exportOptionsPlist Tools/ExportOptions.plist -exportPath "$OUT/export-$1" \
    -allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID 63M2792NNV -authenticationKeyIssuerID "$ISSUER" \
    2>&1 | grep -E "error:|EXPORT (SUCCEEDED|FAILED)|Upload" | sort -u
}
if [ "$WHICH" != "mac" ]; then one ios "generic/platform=iOS"; fi
if [ "$WHICH" != "ios" ]; then one mac "generic/platform=macOS"; fi
