# shellcheck shell=bash
# SC2016: single-quoted scripts are handed to "$BASH_BIN" -c, which expands
# them later, on purpose.
# shellcheck disable=SC2016
#
# Area "icon": aidentity ui --icon, the app icon that opens the window. What it
# makes, what leaves it alone, a click on it, and its repair by doctor.
# Sourced by test/run_tests.sh after test/lib.sh. Run it alone with:
#   bash test/run_tests.sh icon
#
# AIDENTITY_TEST_REQUIRE_WINDOW=1 adds a click by macOS itself, in the last
# group. CI sets it.

ICON="$APPS/aidentity.app"
ICON_PLIST="$ICON/Contents/Info.plist"
ai add "$ELECTRON_APP" --profile Alpha --badge A

group "icon: making it"

ai ui --icon extra
assert_rc_nonzero "ui --icon with an extra word fails" "$RUN_RC" "$RUN_OUT"
assert_contains "and names it" "$RUN_OUT" "extra"
ai ui --icon
assert_rc "ui --icon makes the icon" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "and says where" "$RUN_OUT" "$ICON"
assert_eq "it is an app called aidentity" "aidentity" "$(plist_key "$ICON" CFBundleName)"
assert_eq "it records the aidentity it runs" "$AIDENTITY" "$(plist_key "$ICON" AIdentityWindow)"
assert_eq "and the folders set when it was made" \
  "AIDENTITY_APPS_DIR=$APPS|AIDENTITY_DATA_ROOT=$DATA|AIDENTITY_APP_DIRS=$AIDENTITY_APP_DIRS" \
  "$(plist_key "$ICON" AIdentityEnv:0)|$(plist_key "$ICON" AIdentityEnv:1)|$(plist_key "$ICON" AIdentityEnv:2)"
assert_exec "it has a script to run" "$ICON/Contents/MacOS/launcher"
assert_file "and a picture" "$ICON/Contents/Resources/icon.icns"
assert_eq "its messages do not wait until it is in front" "true" "$(plist_key "$ICON" LSUIElement)"
assert_eq "nothing of the build is left" "" "$(find "$APPS" -maxdepth 1 -name '.aidentity-*')"
ai ui --icon
assert_rc "a second time makes it again" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "and says so" "$RUN_OUT" "Updated"
RUN_OUT=$(env -u AIDENTITY_APPS_DIR -u AIDENTITY_DATA_ROOT -u AIDENTITY_APP_DIRS "$BASH_BIN" -c \
  '. "$1" >/dev/null 2>&1 || exit 99; window_icon_settings' aidentity-lib "$LIB")
assert_eq "with no folder set, it records none" "" "$RUN_OUT"

group "icon: it is not a profile"

state launchers
assert_eq "the window does not list it" "Fake Alpha" "$(wj 'd.profiles.map(function (p) { return p.name; }).join()')"
ai list
assert_eq "nor does list" "0" "$(printf '%s\n' "$RUN_OUT" | grep -c '^aidentity')"
ai list --json
assert_eq "nor list --json" "Fake Alpha" "$(json_get "$RUN_OUT" 'd.map(function (p) { return p.name; }).join()')"
ai export
assert_eq "nor export" "0" "$(printf '%s\n' "$RUN_OUT" | grep -c 'AIdentityWindow\|"aidentity"')"
libcall all_launchers
assert_not_contains "nor the search behind prune and restore" "$RUN_OUT" "$ICON"
for words in "rm aidentity -y" "open aidentity" "quit aidentity" "rename aidentity Work" "set aidentity --color red" "rebuild aidentity"; do
  # shellcheck disable=SC2086  # words, split on purpose
  ai $words
  assert_rc_nonzero "$words is refused" "$RUN_RC" "$RUN_OUT"
  assert_contains "and says what it is" "$RUN_OUT" "it opens aidentity's window and is not a profile"
done
assert_dir "and it is still there" "$ICON"

group "icon: nothing else of that name is replaced"

ICON_KEPT="$SANDBOX/icon-kept.app"
mv "$ICON" "$ICON_KEPT"
make_decoy_app "$ICON"
ICON_BEFORE=$(fingerprint "$ICON")
ai ui --icon
assert_rc_nonzero "another app called aidentity is not replaced" "$RUN_RC" "$RUN_OUT"
assert_eq "and is as it was" "$ICON_BEFORE" "$(fingerprint "$ICON")"
rm -rf "$ICON"
ln -s "$ICON_KEPT" "$ICON"
ai ui --icon
assert_rc_nonzero "nor is a symlink, even to such an icon" "$RUN_RC" "$RUN_OUT"
rm -f "$ICON"
mv "$APPS/Fake Alpha.app" "$ICON"
ai ui --icon
assert_rc_nonzero "nor is a profile that someone renamed to aidentity" "$RUN_RC" "$RUN_OUT"
assert_eq "it is still that profile" "Alpha" "$(plist_key "$ICON" AIdentityProfile)"
mv "$ICON" "$APPS/Fake Alpha.app"
RUN_OUT=$(detached "$BASH_BIN" -c '. "$1" >/dev/null 2>&1 || exit 99
function /usr/bin/sw_vers { echo 12.2.1; }
ui_icon' aidentity-lib "$LIB" 2>&1 </dev/null); RUN_RC=$?
assert_rc "on a macOS that cannot show the window no icon is made" 1 "$RUN_RC" "$RUN_OUT"
assert_contains "and it says which one it needs" "$RUN_OUT" "needs macOS 12.3 or later (this is 12.2.1)"
assert_no_dir "none at all" "$ICON"
mv "$ICON_KEPT" "$ICON"

group "icon: a click"

# The icon's own script, run as a click runs it, for a stand-in aidentity. The
# osascript that would show a message is a function that writes the message
# down. The one that `exec` starts is real: exec does not see functions.
# Descriptor 8 is held by everything the script starts, so a click is over only
# when the part that stays behind is done too. GREP_OPTIONS changes what macOS's
# grep finds, so nothing in the script may depend on grep.
ICON_CLI_DIR="$SANDBOX/icon's folder"
ICON_CLI="$ICON_CLI_DIR/aidentity"
ICON_SAID="$SANDBOX/icon-said"
ICON_RAN="$SANDBOX/icon-ran"
mkdir -p "$ICON_CLI_DIR"
{ cat "$BASH_ENV"; printf 'function /usr/bin/osascript { cat >/dev/null; printf "%%s\\n" "$2" > "%s"; }\n' "$ICON_SAID"; } > "$SANDBOX/icon-env.sh"
plutil -replace AIdentityWindow -string "$ICON_CLI" "$ICON_PLIST"
click() { # what the stand-in does when asked if it is ready, then when asked to open; no words: leave it as it is
  rm -f "$ICON_SAID" "$ICON_RAN"
  [ $# -eq 0 ] || printf '%s\n' '#!/bin/bash' 'case "$*" in' "'__window ready') $1 ;;" "'__window open') $2 ;;" \
    '*) exit 9 ;;' 'esac' > "$ICON_CLI"
  RUN_OUT=$(unset AIDENTITY_APPS_DIR AIDENTITY_DATA_ROOT AIDENTITY_APP_DIRS
    GREP_OPTIONS=-v BASH_ENV="$SANDBOX/icon-env.sh" detached /bin/bash "$ICON/Contents/MacOS/launcher" 8>&1 2>&1 </dev/null)
  ICON_TOLD=$(cat "$ICON_SAID" 2>/dev/null)
}
click : "printf '%s|%s|%s' \"\$AIDENTITY_APPS_DIR\" \"\$AIDENTITY_DATA_ROOT\" \"\$AIDENTITY_APP_DIRS\" > '$ICON_RAN'
  exec /usr/bin/osascript -e 'log \"2026-01-01 08:00:00.000 osascript[1:2] error: only a note in a log\"'"
assert_eq "it runs the aidentity it records, with its folders" "$APPS|$DATA|$AIDENTITY_APP_DIRS" "$(cat "$ICON_RAN" 2>/dev/null)"
assert_eq "a window that ends well says nothing" "" "$ICON_TOLD"
click : "exec /usr/bin/osascript -e 'error \"it broke\"'"
assert_contains "a window that fails shows a message" "$ICON_TOLD" "did not open, or it closed because of an error"
assert_contains "with the reason" "$ICON_TOLD" "it broke"
assert_contains "and the menu to use instead" "$ICON_TOLD" "aidentity ui"
click : "exec /usr/bin/osascript -e 'this is( not a program'"
assert_contains "so does a program that macOS cannot read" "$ICON_TOLD" "syntax error"
click "echo 'this aidentity is too old' >&2; exit 1" ":"
assert_contains "so does an aidentity that cannot show it" "$ICON_TOLD" "did not open"
assert_contains "with what it said" "$ICON_TOLD" "this aidentity is too old"
rm -f "$ICON_CLI"
click
assert_contains "an aidentity that is gone shows a message" "$ICON_TOLD" "aidentity is not here any more"
assert_contains "that names it" "$ICON_TOLD" "$ICON_CLI"
assert_contains "and the command that repairs the icon" "$ICON_TOLD" "aidentity doctor --fix"
rm -rf "$ICON_CLI_DIR" "$ICON_SAID" "$ICON_RAN" "$SANDBOX/icon-env.sh"

# The two answers aidentity itself gives the icon.
ai __window ready
assert_rc "aidentity says it is ready" 0 "$RUN_RC" "$RUN_OUT"
assert_eq "and nothing more" "" "$RUN_OUT"
RUN_OUT=$(ICON_RAN="$ICON_RAN" detached "$BASH_BIN" -c '. "$1" >/dev/null 2>&1 || exit 99
function exec { printf "%s|" "$@" > "$ICON_RAN"; cat >> "$ICON_RAN"; }
cmd_window open' aidentity-lib "$LIB" 2>&1 </dev/null)
assert_eq "and becomes osascript, with the bash to use and itself" "/usr/bin/osascript|-|$BASH_BIN|$LIB|" \
  "$(head -n 1 "$ICON_RAN" | sed 's/use framework.*//')"
assert_contains "which gets the window's program" "$(cat "$ICON_RAN")" 'use framework "WebKit"'
rm -f "$ICON_RAN"

group "icon: doctor"

icon_row() { printf '%s\n' "$RUN_OUT" | awk '/^Window icon$/ { on = 1; next } on && /^$/ { exit } on'; }
fixable() { printf '%s\n' "$RUN_OUT" | sed -n 's/.*found\. \([0-9]*\) can be fixed.*/\1/p'; }
ai ui --icon
ai doctor
assert_eq "doctor checks the icon" "  ✓ aidentity" "$(icon_row)"
# Made by a copy of aidentity that is then moved away.
mkdir -p "$SANDBOX/icon-old"
cp "$AIDENTITY" "$SANDBOX/icon-old/aidentity"
detached "$BASH_BIN" "$SANDBOX/icon-old/aidentity" ui --icon >/dev/null 2>&1 </dev/null
assert_eq "(the icon runs the copy)" "$SANDBOX/icon-old/aidentity" "$(plist_key "$ICON" AIdentityWindow)"
ai doctor
assert_eq "an icon that runs another copy is fine" "  ✓ aidentity" "$(icon_row)"
rm -rf "$SANDBOX/icon-old"
ai doctor
assert_eq "doctor says when its aidentity is gone" \
  "  ! aidentity — aidentity is not at $SANDBOX/icon-old/aidentity any more" "$(icon_row)"
assert_eq "and offers --fix" "1" "$(fixable)"
act check
assert_rc "the window's Check sees it as a problem to fix" 11 "$RUN_RC" "$RUN_OUT"
# The icon keeps the folders it was made with, whatever is set where doctor runs.
RUN_OUT=$(unset AIDENTITY_DATA_ROOT; detached "$BASH_BIN" "$AIDENTITY" doctor --fix 2>&1 </dev/null)
assert_eq "--fix repairs it" "  ✓ aidentity — fixed" "$(icon_row)"
assert_eq "so that it runs this aidentity" "$AIDENTITY" "$(plist_key "$ICON" AIdentityWindow)"
assert_eq "and still opens its own folders" "AIDENTITY_DATA_ROOT=$DATA" "$(plist_key "$ICON" AIdentityEnv:1)"
RUN_OUT=$(unset AIDENTITY_DATA_ROOT; detached "$BASH_BIN" "$AIDENTITY" doctor 2>&1 </dev/null)
assert_eq "which are no problem in another shell" "  ✓ aidentity" "$(icon_row)"
printf '# from another release\n' >> "$ICON/Contents/MacOS/launcher"
ai doctor
assert_contains "doctor sees a script this version would not write" "$(icon_row)" "its script is missing or out of date"
rm -f "$ICON/Contents/MacOS/launcher"
ai doctor
assert_contains "and one that is gone" "$(icon_row)" "its script is missing or out of date"
if [ "$(id -u)" -eq 0 ]; then
  _skip "--fix fails when it could not repair the icon" "running as root, every directory is writable"
else
  chmod 555 "$APPS"
  ai doctor --fix
  chmod 755 "$APPS"
  assert_rc "--fix fails when it could not repair the icon" 1 "$RUN_RC" "$RUN_OUT"
  assert_contains "and still names the problem" "$(icon_row)" "its script"
fi
# A symlink is never replaced, so --fix is not offered for one.
mv "$ICON" "$ICON_KEPT"
ln -s "$ICON_KEPT" "$ICON"
ai doctor
assert_contains "doctor names the problem of a symlinked icon" "$(icon_row)" "its script"
assert_eq "and does not offer --fix for it" "" "$(fixable)"
ai doctor --fix
assert_rc "so --fix does not count it as a failure" 0 "$RUN_RC" "$RUN_OUT"
assert_no_file "and leaves what is behind it as it was" "$ICON_KEPT/Contents/MacOS/launcher"
rm -rf "$ICON" "$ICON_KEPT"
ai doctor
assert_eq "with no icon doctor says nothing about one" "" "$(icon_row)"

group "icon: a click by macOS itself"

# That macOS takes osascript for the app that was clicked, with its name and
# picture in the Dock, is not written down anywhere. So it is tested on every
# macOS that CI has. Elsewhere it is skipped: it shows a window for a moment.
icon_programs() { pgrep -f "osascript - /bin/bash $AIDENTITY\$"; }
# "name|identifier|in the Dock|windows" of a program, as macOS knows it.
icon_known_as() { # pid
  /usr/bin/osascript -l JavaScript - "$1" 2>&1 <<'JXA'
ObjC.import("AppKit");
function run(argv) {
  var app = $.NSRunningApplication.runningApplicationWithProcessIdentifier(Number(argv[0]));
  if (app.isNil()) return "no app";
  var all = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(0, 0)));
  var windows = all.filter(function (w) { return String(w.kCGWindowOwnerPID) === argv[0] && w.kCGWindowBounds.Width === 980; });
  return [ObjC.unwrap(app.localizedName), ObjC.unwrap(app.bundleIdentifier), Number(app.activationPolicy) === 0, windows.length].join("|");
}
JXA
}
if [ -z "${AIDENTITY_TEST_REQUIRE_WINDOW:-}" ]; then
  _skip "a click opens the window as the app aidentity" "it shows a window; set AIDENTITY_TEST_REQUIRE_WINDOW=1"
else
  ai ui --icon
  /usr/bin/open "$ICON"
  ICON_IS=""; n=0
  while [ "$ICON_IS" != "aidentity|com.aidentity.window|true|1" ] && [ "$n" -lt 120 ]; do
    sleep 0.5; n=$((n + 1)); ICON_PID=$(icon_programs | head -n 1)
    [ -z "$ICON_PID" ] || ICON_IS=$(icon_known_as "$ICON_PID")
  done
  assert_eq "a click opens the window as the app aidentity" "aidentity|com.aidentity.window|true|1" "$ICON_IS"
  /usr/bin/open "$ICON"; sleep 3
  assert_eq "a second click opens no second one" "$ICON_PID" "$(icon_programs)"
  [ -z "$ICON_PID" ] || /usr/bin/osascript -l JavaScript -e "ObjC.import('AppKit');
    \$.NSRunningApplication.runningApplicationWithProcessIdentifier($ICON_PID).terminate" >/dev/null 2>&1
  n=0; while [ -n "$(icon_programs)" ] && [ "$n" -lt 60 ]; do sleep 0.5; n=$((n + 1)); done
  assert_eq "and Quit ends it" "" "$(icon_programs)"
  "$LSREG" -u "$ICON" >/dev/null 2>&1
fi
rm -rf "$ICON"
ai rm "Fake Alpha" --purge -y
