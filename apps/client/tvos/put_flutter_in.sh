#!/bin/sh
# Xcode runs this at the end of a build: it puts what flutter-tvos has left in the folder Flutter into the app.
set -e
cd "$SRCROOT/Flutter"
frameworks=$CODESIGNING_FOLDER_PATH/Frameworks
mkdir -p "$frameworks"
rsync -a --delete --exclude=/Flutter.framework/Headers --exclude=/Flutter.framework/Modules Flutter.framework "$frameworks/"
# The code in Dart. In a build for debugging it lies among the assets, and what is here is left from another one.
if [ "$CONFIGURATION" = Debug ]; then
  rm -rf "$frameworks/App.framework"
else
  rsync -a --delete App.framework "$frameworks/"
  # What only a debugger reads, the place of a file on this Mac among it.
  xcrun strip -x -S "$frameworks/App.framework/App"
fi
rsync -a --delete --delete-excluded --exclude=.last_build_id flutter_assets "$CODESIGNING_FOLDER_PATH/"
if [ "$CODE_SIGNING_ALLOWED" != NO ] && [ -n "$EXPANDED_CODE_SIGN_IDENTITY" ]; then
  codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" --timestamp=none "$frameworks"/*.framework
fi
