#!/bin/bash
# Lädt MediaInfoLib in fester Version, prüft sie und packt den arm64-Teil als
# Packages/RenameKit/Vendor/MediaInfo/MediaInfo.xcframework. Nur bei einem Versionswechsel nötig.
set -euo pipefail
cd "$(dirname "$0")/.."
version="26.12"
checksum="9fc43b0d9faa2556ecd67d2ec75fca67c29e884da82ea2a697974a9f17b078b1"
archive="MediaInfo_DLL_${version}_Mac_x86_64+arm64.tar.bz2"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
curl -sfL -o "$work/$archive" "https://mediaarea.net/download/binary/libmediainfo0/$version/$archive"
echo "$checksum  $work/$archive" | shasum -a 256 -c -
tar xjf "$work/$archive" -C "$work"
library="$work/MediaInfoLib/libmediainfo.0.dylib"
codesign --verify --strict -R='anchor apple generic and certificate leaf[subject.OU] = "C2SZ4M9843"' "$library"

framework="$work/MediaInfo.framework"
mkdir -p "$framework/Versions/A/"{Headers,Modules,Resources}
lipo -thin arm64 "$library" -output "$framework/Versions/A/MediaInfo"
install_name_tool -id @rpath/MediaInfo.framework/Versions/A/MediaInfo "$framework/Versions/A/MediaInfo" 2>/dev/null
cat > "$framework/Versions/A/Headers/MediaInfo.h" <<'H'
// Nur die benutzten Funktionen aus MediaInfoDLL.h.
#include <stddef.h>
#include <wchar.h>

typedef enum MediaInfo_stream_C {
    MediaInfo_Stream_General,
    MediaInfo_Stream_Video,
    MediaInfo_Stream_Audio
} MediaInfo_stream_C;

typedef enum MediaInfo_info_C {
    MediaInfo_Info_Name,
    MediaInfo_Info_Text
} MediaInfo_info_C;

void *MediaInfo_New(void);
void MediaInfo_Delete(void *handle);
size_t MediaInfo_Open(void *handle, const wchar_t *file);
void MediaInfo_Close(void *handle);
const wchar_t *MediaInfo_Option(void *handle, const wchar_t *option, const wchar_t *value);
const wchar_t *MediaInfo_Get(void *handle, MediaInfo_stream_C kind, size_t number, const wchar_t *parameter,
                             MediaInfo_info_C info, MediaInfo_info_C search);
size_t MediaInfo_Count_Get(void *handle, MediaInfo_stream_C kind, size_t number);
H
cat > "$framework/Versions/A/Modules/module.modulemap" <<'M'
framework module MediaInfo {
    header "MediaInfo.h"
    export *
}
M
plist="$framework/Versions/A/Resources/Info.plist"
plutil -create xml1 "$plist"
plutil -insert CFBundleIdentifier -string net.mediaarea.mediainfo "$plist"
plutil -insert CFBundleExecutable -string MediaInfo "$plist"
plutil -insert CFBundlePackageType -string FMWK "$plist"
plutil -insert CFBundleShortVersionString -string "$version" "$plist"
plutil -insert CFBundleVersion -string "$version" "$plist"
ln -s A "$framework/Versions/Current"
for item in MediaInfo Headers Modules Resources; do ln -s "Versions/Current/$item" "$framework/$item"; done
codesign --force --sign - "$framework"

rm -rf Packages/RenameKit/Vendor/MediaInfo
mkdir -p Packages/RenameKit/Vendor/MediaInfo
xcodebuild -create-xcframework -framework "$framework" -output Packages/RenameKit/Vendor/MediaInfo/MediaInfo.xcframework
cp "$work/MediaInfoLib/License.html" Packages/RenameKit/Vendor/MediaInfo/License.html
