# -------------------------------------------------------------- commands --

cmd_apps() {
  local app bid n=0
  info "${C_BOLD}Apps on this Mac that aidentity can give extra accounts:${C_RESET}"
  info ""
  while IFS= read -r app; do
    [ -n "$app" ] || continue
    n=$((n+1))
    shown bid "$(bundle_id "$app")"
    printf '  %-28s %s\n' "$(bundle_name "$app")" "$(dim "$bid")"
  done <<EOF
$(list_compatible_apps)
EOF
  info ""
  if [ "$n" -eq 0 ]; then
    warn "No compatible apps found."
    dim "  aidentity works with Chromium- and Electron-based apps."
  else
    dim "  $n app(s). Add one with:  aidentity add \"<name>\" --profile Work"
  fi
}

# Whether a profile directory has been used. Chromium browsers keep their
# profile in Default/, but Electron apps (Claude, Slack, VS Code, Notion) write
# straight into the root — so testing only for Default/ showed every signed-in
# Electron profile as "signed out / new".
profile_has_data() {
  local f
  for f in Default "Local State" Preferences Cookies "Local Storage"; do
    [ -e "$1/$f" ] && return 0
  done
  return 1
}

# Whether a folder in the data root is a profile's, asked before one is moved to
# the Trash. aidentity's own folder holds nothing else. A folder that a person
# chose (AIDENTITY_DATA_ROOT) can hold anything, another app's data too, so
# there only the restore record tells. A profile from before 1.2.0 that never
# got one stays there.
is_profile_dir() { # folder
  [ -z "${AIDENTITY_DATA_ROOT:-}" ] || [ -f "$1/.aidentity-profile.plist" ]
}

# What a launcher is doing, in the words list --json prints: running, in use,
# signed out / new, app missing, or not running (a main launcher). One place,
# so `list`, `list --json` and the menu can never disagree. It asks under the
# caller's snapshot and sets STATUS, which the caller makes local: printed from
# a subshell, what the snapshot reads would be lost after each launcher.
launcher_status() { # app, data dir, main (1 or 0) -> STATUS
  if [ ! -d "$1" ]; then
    STATUS="app missing"
  elif [ "$3" = "1" ]; then
    STATUS="not running"
    main_running "$1" && STATUS="running"
  else
    STATUS="signed out / new"
    profile_has_data "$2" && STATUS="in use"
    running_in_snapshot "$2" && STATUS="running"
  fi
  return 0
}

# STATUS as people read it. "in use" is said of a profile that is not open,
# and it reads as the opposite. Scripts keep the old words: list --json.
status_for_people() {
  case "$STATUS" in
    "in use") STATUS="not running" ;;
    "signed out / new") STATUS="not opened yet" ;;
  esac
}

# How much of its plan a Claude account had used when Claude last wrote it
# down: a file of percentages in the profile's folder, or in Claude's own for a
# main launcher. It holds no sign-in, no reset times and no amounts, and nothing
# here asks a server for them. So a number is left out only once its limit must
# have been reset: after 5 hours, after 7 days, and for the credits after the
# month (UTC). Claude can change the file with any release; what is not
# understood is left out too. Sets USAGE, for people ("" for nothing to show),
# and USAGE_JSON; the caller makes both local.
plan_usage() { # app, data dir, main (1 or 0) -> USAGE, USAGE_JSON
  local f="$2" out at five week credits credits_at
  USAGE=""; USAGE_JSON=null
  [ "$3" != 1 ] || f="$HOME/Library/Application Support/Claude"
  f="$f/plan-usage-history.json"
  [ -f "$f" ] || return 0
  [ "$3" != 1 ] || [ "$(bundle_id "$1")" = "com.anthropic.claudefordesktop" ] || return 0
  # One sample to a record, the newest last. Most have no credits (xu): then the
  # last ones noted for the same organisation count. In the C locale, because a
  # decimal comma would cut 34.6 to 34. A number too large for a percentage, or
  # a time that is not in the last 31 days, is not one that Claude wrote.
  out=$(LC_ALL=C awk -v clock="$(/bin/date -u '+%s %d %H %M %S')" '
    function num(k) {
      return match($0, "\"" k "\":[0-9]+(\\.[0-9]+)?([eE][+-]?[0-9]+)?(,|$)") ? substr($0, RSTART + length(k) + 3, RLENGTH - length(k) - 3) + 0 : ""
    }
    function used(v, seen, since) { return v != "" && v < 1e6 && seen > since ? int(v + 0.5) : "null" }
    BEGIN {
      RS = "}"; split(clock, c, " "); now = c[1]
      month = now - (c[2] - 1) * 86400 - c[3] * 3600 - c[4] * 60 - c[5]
    }
    NR == 1 && !/"version":2,/ { exit }
    # A record counts once another one follows it: a file that was cut off can
    # end inside a number.
    { rest = $0; $0 = held; held = rest; at = num("t") / 1000 }
    at > now - 2678400 && at < now + 60 {
      org = match($0, /"org":[^,]*/) ? substr($0, RSTART, RLENGTH) : ""
      t = at; fh = num("fh"); sd = num("sd")
      if (num("xu") != "") { xu[org] = num("xu"); xt[org] = t }
    }
    END {
      x = used(xu[org], xt[org], month - 1)
      r = used(fh, t, now - 18000) " " used(sd, t, now - 604800) " " x
      if (r != "null null null") print int(t), r, (x == "null" ? x : int(xt[org]))
    }' "$f" 2>/dev/null)
  [ -n "$out" ] || return 0
  read -r at five week credits credits_at <<EOF
$out
EOF
  USAGE_JSON="{\"five_hour\":$five,\"weekly\":$week,\"credits\":$credits,\"as_of\":$at,\"credits_as_of\":$credits_at}"
  [ "$five" = null ] || USAGE="5-hour $five%"
  [ "$week" = null ] || USAGE="${USAGE:+$USAGE · }weekly $week%"
  if [ "$credits" != null ]; then
    USAGE="${USAGE:+$USAGE · }credits $credits%"
    # Claude notes them less often: much older ones have a time of their own.
    [ $((at - credits_at)) -le 7200 ] || USAGE="$USAGE ($(LC_ALL=C /bin/date -r "$credits_at" '+%d %b %H:%M'))"
  fi
  # The time is part of it, or an old number reads as today's. It comes first,
  # because the menu cuts a long line at its end.
  USAGE="as of $(LC_ALL=C /bin/date -r "$at" '+%d %b %H:%M'): $USAGE"
}

# Text from the disk or from a file as a person sees it, into the variable
# named $1: each control character becomes "?", so an escape sequence cannot
# reach the terminal. The text is read as UTF-8 whatever the locale: under C,
# [[:cntrl:]] misses the C1 controls (U+0080 to U+009F), and some terminals
# read U+009B as the start of an escape sequence. Read as UTF-8, some invisible
# characters count as controls too, such as the joiner inside some emoji. The
# caller's locale is back when this returns.
shown() { # variable, text
  local LC_ALL=en_US.UTF-8
  printf -v "$1" '%s' "${2//[[:cntrl:]]/?}"
}

# Every launcher, for list, list --json, the menu and completion: LR_N of them,
# launcher i at LR_PATH[i] named LR_NAME[i] (as on the disk), opening the app
# LR_TARGET[i] with LR_DATA[i], LR_PROFILE[i] and LR_MAIN[i] (1 or 0). A main
# launcher has no data folder of its own, whatever its Info.plist says. With
# "names", only paths and names are read: completion runs on every Tab.
launcher_rows() { # [names]
  local app label
  LR_N=0; LR_PATH=(); LR_NAME=(); LR_TARGET=(); LR_DATA=(); LR_PROFILE=(); LR_MAIN=()
  for app in "$APPS_DIR"/*.app; do
    [ -d "$app" ] || continue
    is_our_launcher "$app" || continue
    label=${app##*/}
    LR_PATH[LR_N]=$app; LR_NAME[LR_N]=${label%.app}
    if [ "${1:-}" != names ]; then
      LR_TARGET[LR_N]=$(plist_get "$app" AIdentityTargetApp)
      LR_DATA[LR_N]=$(plist_get "$app" AIdentityDataDir)
      LR_PROFILE[LR_N]=$(plist_get "$app" "$MARKER_KEY")
      LR_MAIN[LR_N]=0
      if is_main_launcher "$app"; then LR_MAIN[LR_N]=1; LR_DATA[LR_N]=""; fi
    fi
    LR_N=$((LR_N + 1))
  done
}

# For a name no launcher has: the launchers of the profile or the app with that
# name. `add --profile Work` makes "Claude Work", which is the name the commands
# take. Only suggested, never used.
did_you_mean() { # name -> words to put in the message, or nothing
  local i=0 name want hits=""
  want=$(lower "$1")
  launcher_rows
  while [ "$i" -lt "$LR_N" ]; do
    if [ "$(lower "${LR_PROFILE[$i]}")" = "$want" ] || [ "$(lower "$(bundle_name "${LR_TARGET[$i]}")")" = "$want" ]; then
      shown name "${LR_NAME[$i]}"
      hits="$hits${hits:+, }\"$name\""
    fi
    i=$((i + 1))
  done
  [ -z "$hits" ] || printf ' Did you mean %s?' "$hits"
}

cmd_list() {
  local json=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --json) json=1; shift ;;
      -*) die "Unknown option for list: $1" ;;
      *) die "Unexpected argument: $1" ;;
    esac
  done
  if [ "$json" -eq 1 ]; then list_json; return; fi

  # One look at the processes for all the rows. Disk text goes through shown.
  local i=0 label app profile data status ex sw envs USAGE USAGE_JSON STATUS PS_RC="" PS_LIST="" PS_IDS="" PS_ALL=""
  launcher_rows
  [ "$LR_N" -eq 0 ] || proc_snapshot
  while [ "$i" -lt "$LR_N" ]; do
    launcher_status "${LR_TARGET[$i]}" "${LR_DATA[$i]}" "${LR_MAIN[$i]}"
    status_for_people
    shown label "${LR_NAME[$i]}"
    shown app "$(bundle_name "${LR_TARGET[$i]}")"
    shown profile "${LR_PROFILE[$i]}"
    case "$STATUS" in
      running) status="${C_GREEN}running${C_RESET}" ;;
      "app missing") status="${C_YELLOW}app missing${C_RESET} — run: aidentity rebuild \"$label\"" ;;
      *) status=$STATUS ;;
    esac
    printf '%s%s%s\n' "$C_BOLD" "$label" "$C_RESET"
    printf '   app      %s\n' "$app"
    printf '   profile  %s\n' "$profile"
    printf '   status   %s\n' "$status"
    plan_usage "${LR_TARGET[$i]}" "${LR_DATA[$i]}" "${LR_MAIN[$i]}"
    [ -z "$USAGE" ] || printf '   usage    %s\n' "$USAGE"
    if [ "${LR_MAIN[$i]}" = "1" ]; then
      printf '   data     %s\n' "$(dim "the app's own — your original account, never changed")"
    else
      shown data "${LR_DATA[$i]}"
      printf '   data     %s\n' "$(dim "$data")"
    fi
    ex=$(extras_of "${LR_PATH[$i]}/Contents/Info.plist")
    shown sw "$(extras_lines arg "$ex" | tr '\n' ' ')"
    # Names only: a value may be a token or a password.
    shown envs "$(extras_lines env "$ex" | sed 's/=.*//' | tr '\n' ' ')"
    [ -n "$sw" ] && printf '   flags    %s\n' "${sw% }"
    [ -n "$envs" ] && printf '   env      %s\n' "$(dim "${envs% } (values hidden)")"
    [ -n "$(extras_lines ext "$ex")" ] && printf '   ext      %s\n' "$(dim "its own extensions folder, inside the profile folder")"
    info ""
    i=$((i + 1))
  done
  if [ "$LR_N" -eq 0 ]; then
    info "No profiles yet."
    dim "  Create one with:  aidentity add"
  fi
}

# `list --json`: one JSON array, one object per launcher, for scripts and other
# front ends. The plain list is for people and may change its wording; these
# keys stay. Every object has every key, in this order:
#   name            launcher name, as `open`, `set` and `rm` take it
#   app, app_path   the app it opens: name and path (null if not recorded)
#   profile         profile name
#   data_dir        profile folder; null for a main launcher
#   main            true for a launcher that opens the app's own account
#   status          running, in use, signed out / new, app missing, not running
#   badge           badge character; null for the app's own icon
#   color           badge colour, six hex digits
#   built_by        the aidentity version that built it (null if not recorded)
#   args            launch switches
#   env             names of launch variables, never their values: a value
#                   may be a token or a password
#   own_extensions  true when a VS Code-style app has its own extensions folder
#   usage           what a Claude account has used of its plan, in percent:
#                   five_hour, weekly and credits, and when Claude noted that,
#                   in seconds: as_of and, for the credits, credits_as_of. Each
#                   is null if not known; usage is null if nothing is
# Nothing else is written to stdout, so the output always parses: warnings go
# to stderr and there is no colour. No launchers prints [].
list_json() {
  local i=0 app target main ex obj USAGE USAGE_JSON STATUS PS_RC="" PS_LIST="" PS_IDS="" PS_ALL=""
  launcher_rows
  [ "$LR_N" -eq 0 ] || proc_snapshot
  while [ "$i" -lt "$LR_N" ]; do
    app=${LR_PATH[$i]}; target=${LR_TARGET[$i]}
    launcher_status "$target" "${LR_DATA[$i]}" "${LR_MAIN[$i]}"
    main=false
    [ "${LR_MAIN[$i]}" = "1" ] && main=true
    ex=$(extras_of "$app/Contents/Info.plist")
    obj="{\"name\":$(json_str "${LR_NAME[$i]}")"
    if [ -n "$target" ]; then
      obj="$obj,\"app\":$(json_str "$(bundle_name "$target")")"
    else
      obj="$obj,\"app\":null"
    fi
    obj="$obj,\"app_path\":$(json_str_or_null "$target")"
    obj="$obj,\"profile\":$(json_str "${LR_PROFILE[$i]}")"
    obj="$obj,\"data_dir\":$(json_str_or_null "${LR_DATA[$i]}")"
    obj="$obj,\"main\":$main"
    obj="$obj,\"status\":$(json_str "$STATUS")"
    obj="$obj,\"badge\":$(json_str_or_null "$(launcher_badge "$app" "$target" "${LR_PROFILE[$i]}")")"
    obj="$obj,\"color\":$(json_str "$(launcher_color "$app" "${LR_NAME[$i]}")")"
    obj="$obj,\"built_by\":$(json_str_or_null "$(plist_get "$app" CFBundleShortVersionString)")"
    obj="$obj,\"args\":$(json_lines "$(extras_lines arg "$ex")")"
    obj="$obj,\"env\":$(json_lines "$(extras_lines env "$ex" | sed 's/=.*//')")"
    if [ -n "$(extras_lines ext "$ex")" ]; then
      obj="$obj,\"own_extensions\":true"
    else
      obj="$obj,\"own_extensions\":false"
    fi
    plan_usage "$target" "${LR_DATA[$i]}" "${LR_MAIN[$i]}"
    obj="$obj,\"usage\":$USAGE_JSON}"
    if [ "$i" -eq 0 ]; then printf '[\n  %s' "$obj"; else printf ',\n  %s' "$obj"; fi
    i=$((i + 1))
  done
  if [ "$LR_N" -eq 0 ]; then printf '[]\n'; else printf '\n]\n'; fi
}

# Open one launcher. A failure ends the shell, so --all and the menu run this in
# a subshell. What it prints can come from the disk, so that goes through shown.
open_one() { # name
  local want app="$APPS_DIR/$1.app"
  shown want "$1"
  [ -d "$app" ] || die "No launcher named '$want'.$(did_you_mean "$want") Run 'aidentity list' to see what exists."
  assert_ours "$app"
  # `open` reports only that the launcher started, so this said "Opening" for
  # an app that had moved or was removed, and nothing appeared.
  local src; src=$(plist_get "$app" "AIdentityTargetApp")
  [ -d "$src" ] || { shown src "$src"; die "'$want' cannot open: its app is not here any more: ${src:-(none recorded)}
    If you moved the app, put it in an Applications folder, then run: aidentity rebuild \"$want\"
    If you removed it, install it again, then open '$want' again."; }
  open "$app" || die "Could not open '$want'."
  # Braces are required here, not cosmetic. Bash folds a following multi-byte
  # character into the parameter name, so an unbraced name directly before the
  # ellipsis is read as part of the name and dies under `set -u`. A CI guard
  # enforces this, which is why the bad form is described rather than written.
  ok "Opening ${want}…"
}

cmd_open() {
  local want="" all=0 i=0 rc=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --all|-a) all=1; shift ;;
      -*) die "Unknown option for open: $1" ;;
      *) [ -z "$want" ] && want="$1" || die "Unexpected argument: $1  (quote a name that has spaces)"; shift ;;
    esac
  done
  [ -n "$want" ] && [ "$all" -eq 1 ] && die "Give a name or --all, not both."
  if [ "$all" -eq 0 ]; then
    [ -n "$want" ] || die "Usage: aidentity open \"<profile>\"   or   aidentity open --all"
    open_one "$want"
    return
  fi

  launcher_rows
  [ "$LR_N" -gt 0 ] || info "No profiles to open."
  while [ "$i" -lt "$LR_N" ]; do
    # With other copies of its app open, a first sign-in can land in one of
    # those, so a new profile is left out. launcher_status is not asked: when
    # pgrep fails, it calls every profile running.
    if [ "${LR_MAIN[$i]}" = 0 ] && [ -d "${LR_TARGET[$i]}" ] && ! profile_has_data "${LR_DATA[$i]}"; then
      shown want "${LR_NAME[$i]}"
      warn "'$want' was left out: it was not opened yet, and a first sign-in can land in another window.
    Quit the other copies of its app, then run: aidentity open \"$want\""
      rc=1
    else
      ( open_one "${LR_NAME[$i]}" ) || rc=1
    fi
    i=$((i + 1))
  done
  return "$rc"
}

cmd_version() { printf 'aidentity %s\n' "$AIDENTITY_VERSION"; }
