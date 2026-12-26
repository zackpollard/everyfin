#!/usr/bin/env bash
# Builds the app for the Apple TV, on a Mac with Xcode, after tool/setup.sh tvos there. It lands in apps/client/build/tvos
# as everyfin-<version>-tvos.ipa, without a signature: whoever puts it on a device signs it. Extra arguments go to the build.
# "simulator" as the first argument builds for a simulated one instead, which is what "tool/device/ios.sh tv install" puts there.
# MAC, MAC_FOLDER, DEV_BRIDGE and APP_SUFFIX are the same as for tool/build_ios.sh.
set -euo pipefail
source "$(dirname "$0")/env.sh"
folder=$root/apps/client/build/tvos

if [[ -n ${MAC:-} ]]; then
  there=${MAC_FOLDER:-everyfin-build}
  # shellcheck disable=SC2029
  ssh "$MAC" "mkdir -p $(printf %q "$there")/{tvos,home,tmp}"
  rsync -a --delete --exclude-from="$root/.gitignore" "$root"/{apps,packages,third_party,docs,tool,.gitignore} "$MAC:$there/tvos/"
  # Every tool writes into this folder only, and leaves the rest of the Mac to whoever uses it.
  ssh "$MAC" /bin/bash -s -- "$(printf '%q ' "$there" "${DEV_BRIDGE:-}" "${APP_SUFFIX:-}" "$@")" <<'THERE'
cd "$1" && there=$PWD
export HOME=$there/home CFFIXED_USER_HOME=$there/home TMPDIR=$there/tmp PUB_CACHE=$there/pub-cache
export OFFICIAL_FLUTTER_ROOT=$there/flutter FLUTTER_TVOS_ROOT=$there/flutter-tvos
export DEV_BRIDGE=$2 APP_SUFFIX=$3
shift 3
nice tvos/tool/setup.sh tvos && nice tvos/tool/build_tvos.sh "$@"
THERE
  rm -rf "$folder"
  mkdir -p "$folder"
  rsync -a "$MAC:$there/tvos/apps/client/build/tvos/" "$folder/"
  exit
fi

target=(--release --no-codesign)
products=Release-appletvos
if [[ ${1:-} == simulator ]]; then
  shift
  target=(--debug --simulator)
  products=Debug-appletvsimulator
fi
copy=$root/.toolchain/tvos
copy_code "$copy"
name=Everyfin
settings=$copy/apps/client/tvos/Development.xcconfig
rm -f "$settings"
if [[ -n ${DEV_BRIDGE:-} ]]; then
  suffix=${APP_SUFFIX:-dev}
  name="$name ($suffix)"
  cat >"$settings" <<END
PRODUCT_NAME = $name
PRODUCT_BUNDLE_IDENTIFIER = org.everyfin.$suffix
SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEVELOPMENT
END
  set -- "--dart-define=DEV_BRIDGE=$DEV_BRIDGE" "$@"
fi
# It would sign its engine with a certificate of whoever uses this Mac.
export TVOS_ENGINE_SKIP_SIGNING=1
flutter_tvos=("$flutter_tvos" --no-version-check)
built=$copy/apps/client/build/tvos
rm -rf "${built:?}/$products"
(
  cd "$copy/apps/client"
  "${flutter_tvos[@]}" pub get --enforce-lockfile
  "${flutter_tvos[@]}" build tvos --no-pub "${target[@]}" --target lib/main_tvos.dart "$@"
)

# What only a build for development has, `Silence.swift` among it, and nobody else may get.
is_silent=no
! grep -qF client/development "$built/$products/$name.app/$name"* || is_silent=yes
if [[ $is_silent != "$([[ -n ${DEV_BRIDGE:-} ]] && echo yes || echo no)" ]]; then
  echo "This would be a build for everybody with parts for development in it, or one for development that can be heard"
  exit 1
fi

rm -rf "$folder"
mkdir -p "$folder"
if [[ $products == *simulator ]]; then
  ditto "$built/$products/$name.app" "$folder/simulator/$name.app"
  exit
fi

mkdir "$folder/Payload"
app=$folder/Payload/$name.app
ditto "$built/$products/$name.app" "$app"
# For a file that it makes for plugins flutter-tvos leaves the place in the app. A package for others is built by GitHub.
made=$copy/apps/client/.dart_tool/flutter_build/dart_plugin_registrant.dart
if (($(grep -rhoaF "$root" "$app" | wc -l) != $(grep -rhoaF "$made" "$app" | wc -l))); then
  echo "Something in $app names the Mac that it was built on"
  exit 1
fi
# As with an iPhone, it has what it always had.
list_content() {
  (cd "$folder/Payload" && find . -type f | sed 's|^\./||')
  plutil -convert xml1 -o - "$app/Info.plist" | grep -oE 'NS[A-Za-z]+UsageDescription'
  echo "UIBackgroundModes $(plutil -extract UIBackgroundModes json -o - "$app/Info.plist")"
}
list=$root/tool/toolchain/package_tvos.txt
if [[ -z ${DEV_BRIDGE:-} ]] && ! diff "$list" <(list_content | LC_ALL=C sort); then
  echo "What is above is missing in the package (<) or new (>). $list says what belongs in there"
  exit 1
fi
version=$(plutil -extract CFBundleShortVersionString raw "$app/Info.plist")
package=$folder/everyfin-$version-tvos.ipa
[[ -z ${DEV_BRIDGE:-} ]] || package=$folder/everyfin-$suffix-tvos.ipa
(cd "$folder" && zip -qry "$package" Payload)
rm -r "$folder/Payload"
du -h "$package"
