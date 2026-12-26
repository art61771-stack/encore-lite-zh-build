#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
SDK="$(xcrun --show-sdk-path)"
SUPPORT="$SDK/System/iOSSupport"
OUT=build/localized-hooks
mkdir -p "$OUT"
for NAME in EncoreLaunch EncoreStore; do
  SRC="tweak/launch/$NAME.m"
  [ "$NAME" = EncoreStore ] && SRC="tweak/store/$NAME.m"
  for ARCH in arm64 arm64e; do
    PART="$OUT/$NAME.$ARCH.dylib"
    clang -target "$ARCH-apple-ios16.0-macabi" -isysroot "$SDK" -mcpu="$([ "$ARCH" = arm64 ] && echo apple-a9 || echo apple-a12)" \
      -fobjc-arc -O2 -Wall -dynamiclib -install_name "/Library/MobileSubstrate/DynamicLibraries/$NAME.dylib" \
      -iframework "$SUPPORT/System/Library/Frameworks" -isystem "$SUPPORT/usr/include" \
      -framework Foundation -framework UIKit $([ "$NAME" = EncoreStore ] && echo '-framework QuartzCore') \
      "$SRC" -o "$PART"
    python3 -I -c "import sys; from pathlib import Path; sys.path.insert(0,'scripts'); from apple_platform import target_platform; target_platform(Path('$PART'), device=True)"
    strip -x "$PART"
  done
  lipo -create "$OUT/$NAME.arm64.dylib" "$OUT/$NAME.arm64e.dylib" -output "$OUT/$NAME.dylib"
  ldid -S "$OUT/$NAME.dylib"
done
# Rex-only fallback: no shared-core changes, injected only into tv.rexnow.app.
for ARCH in arm64 arm64e; do
  PART="$OUT/EncoreRexFix.$ARCH.dylib"
  clang -target "$ARCH-apple-ios16.0-macabi" -isysroot "$SDK" -mcpu="$([ "$ARCH" = arm64 ] && echo apple-a9 || echo apple-a12)" \
    -fobjc-arc -O2 -Wall -dynamiclib -install_name "/Library/MobileSubstrate/DynamicLibraries/EncoreRexFix.dylib" \
    -iframework "$SUPPORT/System/Library/Frameworks" -isystem "$SUPPORT/usr/include" \
    -framework Foundation "$PWD/tweak/rexfix/EncoreRexFix.m" -o "$PART"
  python3 -I -c "import sys; from pathlib import Path; sys.path.insert(0,'scripts'); from apple_platform import target_platform; target_platform(Path('$PART'), device=True)"
  strip -x "$PART"
done
lipo -create "$OUT/EncoreRexFix.arm64.dylib" "$OUT/EncoreRexFix.arm64e.dylib" -output "$OUT/EncoreRexFix.dylib"
ldid -S "$OUT/EncoreRexFix.dylib"
file "$OUT/EncoreLaunch.dylib" "$OUT/EncoreStore.dylib" "$OUT/EncoreRexFix.dylib"
