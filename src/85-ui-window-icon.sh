# ------------------------------------------------------------- ui: window icon --
#
# `aidentity ui --icon`: an app named aidentity in the launcher folder. A click
# on it opens the window, with no terminal.
#
# It is not a profile. It does not carry the launchers' marker, so list,
# export, prune and the window never count it. Its own marker, AIdentityWindow,
# holds the aidentity file it runs, and nothing without that key is replaced.
#
# Its script is the same in every icon, and reads what to run from the
# Info.plist beside it. It becomes that aidentity, which becomes osascript, all
# in one process. macOS started that process as the app aidentity, so the Dock
# and the app switcher show this name and picture, not osascript's.
WINDOW_ICON="$APPS_DIR/aidentity.app"

is_window_icon() {
  [ -d "$1" ] || return 1
  /usr/libexec/PlistBuddy -c "Print :AIdentityWindow" "$1/Contents/Info.plist" >/dev/null 2>&1
}

# The folders set in this shell, as launch settings (see 51). A click knows
# nothing of the shell the icon was made in, and would open the usual folders.
window_icon_settings() {
  [ -z "${AIDENTITY_APPS_DIR:-}" ] || printf 'env%sAIDENTITY_APPS_DIR=%s\n' "$TAB" "$APPS_DIR"
  [ -z "${AIDENTITY_DATA_ROOT:-}" ] || printf 'env%sAIDENTITY_DATA_ROOT=%s\n' "$TAB" "$DATA_ROOT"
  [ -z "${AIDENTITY_APP_DIRS:-}" ] || printf 'env%sAIDENTITY_APP_DIRS=%s\n' "$TAB" "$AIDENTITY_APP_DIRS"
}

window_icon_script() {
  cat <<'OPEN'
#!/bin/bash
# Made by aidentity. Safe to delete.
recorded() { /usr/libexec/PlistBuddy -c "Print :$1" "${0%/MacOS/*}/Info.plist" 2>/dev/null; }
# There is no terminal to write to: without this, a click that fails shows nothing.
tell() {
  /usr/bin/osascript - "$1" >/dev/null 2>&1 <<'OSA'
on run argv
	display dialog (item 1 of argv) buttons {"OK"} default button "OK" with title "aidentity" with icon caution
end run
OSA
  exit 1
}
failed="The window did not open, or it closed because of an error. You can use the menu in Terminal instead:
aidentity ui
"
i=0
while v=$(recorded "AIdentityEnv:$i"); do export "$v"; i=$((i + 1)); done
cli=$(recorded AIdentityWindow)
[ -f "$cli" ] || tell "The window cannot open: aidentity is not here any more.
$cli

If you moved it or installed it again, run this in Terminal, and this icon works again:
aidentity doctor --fix

If you removed aidentity, move this icon to the Trash."
why=$(/bin/bash "$cli" __window ready 2>&1) || tell "$failed
$why"
# The part in >( ) stays behind and speaks up if osascript ends with an error.
# shortcut: an osascript that is killed or crashes writes no error, so nothing is
# said. Without exec its exit status would tell, but then a second click does not
# find the open window.
exec /bin/bash "$cli" __window open \
  2> >(why=$(/usr/bin/sed -nE '/^([0-9]+:[0-9]+: )?[a-z]+ error: /p'); [ -z "$why" ] || tell "$failed
$why")
OPEN
}

# The picture: assets/icon.svg without its glow, which macOS cannot draw.
window_icon_picture() { # .icns file to write, a folder to work in
  mkdir "$2/picture.iconset" || return 1
  osascript -l JavaScript - "$2/picture.iconset/icon_256x256@2x.png" >/dev/null 2>&1 <<'JXA'
ObjC.import("AppKit");
var svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
<defs>
<linearGradient id="plate" x1="100" y1="100" x2="924" y2="924" gradientUnits="userSpaceOnUse">
<stop offset="0" stop-color="#1B2333"/><stop offset=".55" stop-color="#131A27"/><stop offset="1" stop-color="#0B111B"/>
</linearGradient>
<linearGradient id="sheen" x1="512" y1="100" x2="512" y2="560" gradientUnits="userSpaceOnUse">
<stop offset="0" stop-color="#FFF" stop-opacity=".1"/><stop offset="1" stop-color="#FFF" stop-opacity="0"/>
</linearGradient>
<linearGradient id="strand" x1="512" y1="836" x2="512" y2="236" gradientUnits="userSpaceOnUse">
<stop offset="0" stop-color="#1D4ED8"/><stop offset=".45" stop-color="#2E7DF6"/><stop offset="1" stop-color="#38BDF8"/>
</linearGradient>
<linearGradient id="node" x1="460" y1="430" x2="564" y2="534" gradientUnits="userSpaceOnUse">
<stop offset="0" stop-color="#67E8F9"/><stop offset="1" stop-color="#22D3EE"/>
</linearGradient>
</defs>
<rect x="100" y="100" width="824" height="824" rx="185" fill="url(#plate)"/>
<rect x="100" y="100" width="824" height="824" rx="185" fill="url(#sheen)"/>
<g transform="translate(512 512) scale(1.28) translate(-256 -256)" fill="none" stroke-linecap="round" stroke-linejoin="round">
<path stroke="url(#strand)" stroke-width="15" d="M166 64V278C166 350 196 372 232 398V468M198 64V278C198 340 226 358 256 382V468M314 64V278C314 340 286 358 256 382V468M346 64V278C346 350 316 372 280 398V468"/>
<path stroke="url(#node)" stroke-width="6" d="M256 268L285 285L285 319L256 336L227 319L227 285ZM256 268V336M285 285L227 319M285 319L227 285"/>
<path stroke="url(#node)" stroke-width="18" d="M256 268h0M285 285h0M285 319h0M256 336h0M227 319h0M227 285h0"/>
<circle cx="256" cy="302" r="11" fill="#A5F3FC"/>
</g>
</svg>`;
function run(argv) {
  var n = 512, picture = $.NSImage.alloc.initWithData($(svg).dataUsingEncoding(4));
  var rep = $.NSBitmapImageRep.alloc.initWithBitmapDataPlanesPixelsWidePixelsHighBitsPerSampleSamplesPerPixelHasAlphaIsPlanarColorSpaceNameBytesPerRowBitsPerPixel(
    $(), n, n, 8, 4, true, false, $.NSDeviceRGBColorSpace, 0, 0);
  $.NSGraphicsContext.setCurrentContext($.NSGraphicsContext.graphicsContextWithBitmapImageRep(rep));
  picture.drawInRect($.NSMakeRect(0, 0, n, n));
  rep.representationUsingTypeProperties(4, $.NSDictionary.dictionary).writeToFileAtomically(argv[0], true);
}
JXA
  iconutil -c icns "$2/picture.iconset" -o "$1" >/dev/null 2>&1
}

_write_window_icon() { # out, its settings
  local app="$1" picture=""
  { mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" \
      && window_icon_script > "$app/Contents/MacOS/launcher" \
      && chmod +x "$app/Contents/MacOS/launcher"; } 2>/dev/null \
    || { warn "Could not write the icon's files."; return 1; }
  # As for a launcher, a picture that cannot be made is never fatal.
  if window_icon_picture "$app/Contents/Resources/icon.icns" "${app%/*}"; then
    picture="<key>CFBundleIconFile</key><string>icon</string>"
  else
    warn "Could not draw the icon's picture; it has the plain one of macOS."
  fi
  # LSUIElement: the script's messages show at once. From an app that starts
  # with a Dock icon, they would wait until that app is in front. The window's
  # program asks for its Dock icon itself. On an older macOS than
  # LSMinimumSystemVersion, macOS says so instead of opening the app.
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key><string>aidentity</string>
	<key>CFBundleDisplayName</key><string>aidentity</string>
	<key>CFBundleIdentifier</key><string>com.aidentity.window</string>
	<key>CFBundleExecutable</key><string>launcher</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>$AIDENTITY_VERSION</string>
	<key>CFBundleVersion</key><string>$AIDENTITY_VERSION</string>
	<key>LSUIElement</key><true/>
	<key>LSMinimumSystemVersion</key><string>12.3</string>
	<key>NSHighResolutionCapable</key><true/>
	<key>AIdentityWindow</key><string>$(xmlescape "$SELF_PATH")</string>
	$(extras_plist_xml "$2")
	$picture
</dict>
</plist>
PLIST
}

# Build the icon, or build it again, for the aidentity that runs now. On failure
# it warns and returns non-zero, as build_launcher does, and an old icon stays.
build_window_icon() { # the settings it records
  uiw_ready || return 1
  if [ -L "$WINDOW_ICON" ] || { [ -e "$WINDOW_ICON" ] && ! is_window_icon "$WINDOW_ICON"; }; then
    warn "Refusing to replace '$(uiw_tilde "$WINDOW_ICON")' — it is not the icon of aidentity's window."
    return 1
  fi
  _put_app "$WINDOW_ICON" is_window_icon _write_window_icon "$1" || return 1
  _nudge_launch_services "$WINDOW_ICON"
}

# What is wrong with the icon, in the form of launcher_findings.
window_icon_findings() { # icon
  local cli script="$1/Contents/MacOS/launcher" level=fix
  # A symlink is never replaced, so --fix is not offered for one.
  [ ! -L "$1" ] || level=warn
  cli=$(plist_get "$1" AIdentityWindow)
  if [ ! -f "$cli" ]; then
    printf '%s%saidentity is not at %s any more\n' "$level" "$TAB" "$(uiw_tilde "$cli")"
  elif [ ! -x "$script" ] || [ "$(window_icon_script)" != "$(cat "$script")" ]; then
    printf '%s%sits script is missing or out of date\n' "$level" "$TAB"
  fi
}

# It keeps the folders it was made with, as a rebuilt launcher does. They need
# not be the ones set in the shell that repairs it.
fix_window_icon() { # icon
  build_window_icon "$(extras_of "$1/Contents/Info.plist")"
}

ui_icon() {
  local was="Created"
  ! is_window_icon "$WINDOW_ICON" || was="Updated"
  build_window_icon "$(window_icon_settings)" || exit 1
  ok "$was the icon that opens aidentity's window"
  printf '   icon      %s\n' "$WINDOW_ICON"
  info ""
  info "${C_BOLD}Next:${C_RESET}"
  printf '  Drag aidentity.app from Finder onto your Dock. A click opens the window, with no terminal.\n'
}

# Offered at the end of the walkthrough, on a Mac that can show the window and
# has no such icon yet.
offer_window_icon() {
  { [ ! -e "$WINDOW_ICON" ] && uiw_ready 2>/dev/null; } || return 0
  info ""
  dim "  You can also see and change your profiles in a window, with no terminal."
  if confirm "Add an 'aidentity' icon that opens it?" y; then
    build_window_icon "$(window_icon_settings)" && ok "Created the icon ${C_BOLD}aidentity${C_RESET}"
  else
    dim "  To add it later:  aidentity ui --icon"
  fi
  return 0
}
