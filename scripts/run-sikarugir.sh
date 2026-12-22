#!/bin/bash
#
# Builds the SDK, copies it to the game folder and starts Hitman: Absolution through the Windows
# version of Steam in a Sikarugir wrapper on macOS. Prints the SDK log until the game exits.
#
# Usage: run-sikarugir.sh [preset]
#
# The paths come from these variables in CMakePresets.json:
#   SIKARUGIR_APP  Wrapper with Steam in it.
#   HMA_DIR        Folder with HMA.exe. Found through the Steam library folders if empty.

set -euo pipefail

readonly APP_ID=203140
readonly PRESET="${1:-macos-x86-Release}"
readonly PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
readonly BUILD_DIR="$PROJECT_DIR/_build/$PRESET"

fail() {
	echo "error: $*" >&2
	exit 1
}

read_cache() {
	sed -nE "s/^$1:[A-Z]+=//p" "$BUILD_DIR/CMakeCache.txt"
}

is_running() {
	# Wine processes show up with their Windows path.
	pgrep -f "^[A-Za-z]:.*\\\\$1" > /dev/null
}

wait_for() {
	local seconds="$1"
	local process="$2"

	while ! is_running "$process"; do
		((seconds-- > 0)) || return 1
		sleep 1
	done
}

to_unix_path() {
	local path="${1//\\\\//}"
	local drive

	drive="$(tr '[:upper:]' '[:lower:]' <<< "${path:0:1}")"
	echo "$WINEPREFIX/dosdevices/$drive:${path:2}"
}

find_game() {
	local library

	while IFS= read -r library; do
		library="$(to_unix_path "$library")/steamapps/common/Hitman Absolution"

		if [[ -f "$library/HMA.exe" ]]; then
			# The z: drive is a link to /, which leaves two slashes at the start.
			(cd "$library" && pwd -P | sed 's|^//|/|')
			return
		fi
	done < <(sed -nE 's/^[[:space:]]*"path"[[:space:]]+"(.*)"[[:space:]]*$/\1/p' "$STEAM_DIR/steamapps/libraryfolders.vdf")
}

[[ -f "$BUILD_DIR/CMakeCache.txt" ]] || fail "$PRESET is not configured. Run: cmake --preset $PRESET"

WRAPPER="$(read_cache SIKARUGIR_APP)"
WINE="$WRAPPER/Contents/SharedSupport/wine/bin/wine"
STEAM_DIR="$WRAPPER/Contents/SharedSupport/prefix/drive_c/Program Files (x86)/Steam"
export WINEPREFIX="$WRAPPER/Contents/SharedSupport/prefix"

readonly CHANGE_PATH="in CMakePresets.json and run: cmake --preset $PRESET"
[[ -x "$WINE" ]] || fail "No Sikarugir wrapper at '$WRAPPER'. Set SIKARUGIR_APP $CHANGE_PATH"
[[ -f "$STEAM_DIR/Steam.exe" ]] || fail "Steam is not installed in $WRAPPER."

GAME_DIR="$(read_cache HMA_DIR)"
GAME_DIR="${GAME_DIR:-$(find_game)}"
[[ -f "$GAME_DIR/HMA.exe" ]] || fail "HMA.exe was not found in '$GAME_DIR'. Set HMA_DIR $CHANGE_PATH"

if is_running HMA.exe; then
	fail "Hitman: Absolution is already running. Close it first."
fi

if ! grep -qE '^"\*?dinput8"="native' "$WINEPREFIX/user.reg"; then
	echo "warning: No dinput8 override was found, so the SDK may not load. See README.md."
fi

# Use the CMake that configured the build, since an IDE may not have another one in its PATH.
CMAKE="$(read_cache CMAKE_COMMAND)"
"$CMAKE" --build "$BUILD_DIR"

echo "Copying the SDK to $GAME_DIR"
mkdir -p "$GAME_DIR/mods"
cp -X "$BUILD_DIR/DirectInputProxy/dinput8.dll" "$BUILD_DIR/HitmanAbsolutionSDK/HitmanAbsolutionSDK.dll" \
	"$PROJECT_DIR/HitmanAbsolutionSDK/Resources/HashMap.txt" "$GAME_DIR/"
cp -X "$BUILD_DIR"/Mods/*/*.dll "$GAME_DIR/mods/"

# Keep changes made to HMA.ini.
[[ -f "$GAME_DIR/HMA.ini" ]] || cp -X "$PROJECT_DIR/HMA.ini" "$GAME_DIR/"

# On drives without extended attributes macOS adds a ._ file for each file, which the SDK would
# try to load as a mod.
rm -f "$GAME_DIR"/mods/._*.dll

if ! is_running Steam.exe; then
	echo "Starting Steam"
	open "$WRAPPER"
	wait_for 90 Steam.exe || fail "Steam did not start."
	# Steam ignores launch requests until its interface is up.
	wait_for 90 steamwebhelper.exe || fail "Steam did not finish starting."
	sleep 10
fi

# These have to match the environment that the wrapper started Wine with.
WINE_VERSION="$("$WINE" --version | sed -E 's/^wine-([0-9]+).*/\1/')"
export "SikarugirAppWine$WINE_VERSION=1"
export WINEDEBUG=-all
export DYLD_FALLBACK_LIBRARY_PATH="$WRAPPER/Contents/Frameworks:/usr/lib"

for VARIABLE in WINEMSYNC WINEESYNC; do
	VALUE="$(/usr/libexec/PlistBuddy -c "Print :$VARIABLE" "$WRAPPER/Contents/Info.plist" 2> /dev/null || true)"

	if [[ "$VALUE" == 1 || "$VALUE" == true ]]; then
		export "$VARIABLE=1"
	fi
done

LOG="$GAME_DIR/HitmanAbsolutionSDK.log"
rm -f "$LOG"

echo "Starting Hitman: Absolution"
"$WINE" 'C:\Program Files (x86)\Steam\Steam.exe' -applaunch "$APP_ID"
wait_for 60 HMA.exe || fail "Hitman: Absolution did not start. Check Steam for a message."

tail -n +1 -F "$LOG" 2> /dev/null &
TAIL_PID=$!
trap 'kill "$TAIL_PID" 2> /dev/null || true' EXIT

while is_running HMA.exe; do
	sleep 1
done

echo "Hitman: Absolution has exited"
