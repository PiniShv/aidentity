# ------------------------ commands: rename, set, restore, prune, rebuild --

# Resolve a profile label to the launcher bundle that carries it, or explain.
# The path comes back spelled as it is on disk: the disk ignores case, and
# `set "claude work"` used to rebuild the launcher under the typed spelling.
launcher_for() {
  local want="$1" a
  local app="$APPS_DIR/$want.app"
  [ -n "$want" ] || { warn "Which profile? Run 'aidentity list' to see them."; return 1; }
  if [ ! -d "$app" ]; then
    warn "No profile named '$want'.$(did_you_mean "$want") Run 'aidentity list' to see what exists."
    return 1
  fi
  if ! is_our_launcher "$app"; then
    warn "Refusing to touch '$want' — $(why_not_a_profile "$app")"
    return 1
  fi
  # The real bundle, by name, ignoring case. Not by -ef: a symlink pointing
  # at the launcher matched too, and an alias sorting first was renamed or
  # rebuilt instead of the launcher itself.
  local want_lc; want_lc=$(lower "$want.app")
  for a in "$APPS_DIR"/*.app; do
    [ -L "$a" ] && continue
    [ "$(lower "$(basename "$a")")" = "$want_lc" ] && { app="$a"; break; }
  done
  printf '%s' "$app"
}

# Run a command, but for about that many seconds at most: then it is stopped,
# and the status is 1, as it is for one that could not start or was killed. A
# status of its own does not count. Spotlight and Launch Services can leave a
# caller waiting for minutes while macOS is busy, and a command that asked one
# stood still with no word of why. Call it in a subshell: the trap is for that
# one, so that Ctrl-C stops the command too.
within() { # seconds, command...
  local end=$((SECONDS + $1 + 1))
  shift
  "$@" 2>/dev/null &
  trap 'kill "$!" 2>/dev/null; exit 130' INT TERM HUP
  while kill -0 "$!" 2>/dev/null; do
    [ "$SECONDS" -lt "$end" ] || { kill "$!" 2>/dev/null; return 1; }
    sleep 0.05
  done
  wait "$!" || [ $? -lt 126 ]
}

# What Spotlight finds for a query, or 1, after saying so, when it does not
# answer.
spotlight() { # query -> paths
  command -v mdfind >/dev/null 2>&1 || return 0
  within 5 mdfind "$1" && return 0
  warn "Spotlight did not answer within 5 seconds, so only the launcher folder and the app folders were searched."
  return 1
}

# What to do when all_launchers returns 1, whatever the reason was.
search_help() {
  printf 'Check that every folder in %s can be read and that the disk is not full, then try again. Restarting your Mac can help.' \
    "$(uiw_tilde "$APPS_DIR")"
}

# Every aidentity launcher that can be found, one path per line: the launcher
# directory and folders inside it, the app search path, and whatever Spotlight
# knows. `prune` moves data that no launcher claims to the Trash, so a launcher
# it cannot see is a signed-in session it would throw out. Looking only in the
# launcher directory deleted the data of any launcher moved somewhere else.
#
# find runs with -H so a symlinked launcher directory is followed, as the old
# "$APPS_DIR"/*.app glob was; without it a symlinked ~/Applications looked
# empty and prune deleted every profile behind it. Our own hidden .aidentity-*
# staging folders, and the Trash, hold launchers on their way out: they claim
# nothing, or a launcher deleted in Finder would keep its data from prune.
#
# After printing what it did find, returns 1 when part of the launcher
# directory could not be searched (a folder in it that cannot be read) or a
# step of the search failed, or else 2 when Spotlight did not answer: a
# launcher there would go unseen. rm --purge and prune keep the data for both.
# The rest go on after a 2, as on a Mac with Spotlight turned off. The app
# folders are searched as far as they can be.
all_launchers() {
  local dir app rc=0 filed="" elsewhere all
  if [ -d "$APPS_DIR" ]; then
    filed=$(find -H "$APPS_DIR" -maxdepth 3 -type d -name '.aidentity-*' -prune \
      -o -type d -name '*.app' -print -prune 2>/dev/null) || rc=1
  fi
  elsewhere=$(spotlight "kMDItemCFBundleIdentifier == 'com.aidentity.*'") || [ "$rc" -eq 1 ] || rc=2
  all=$({
    for app in "$APPS_DIR"/*.app; do [ -d "$app" ] && printf '%s\n' "$app"; done
    [ -z "$filed" ] || printf '%s\n' "$filed"
    while IFS= read -r dir; do
      [ -d "$dir" ] && find -H "$dir" -maxdepth 2 -type d -name '.aidentity-*' -prune \
        -o -type d -name '*.app' -print -prune 2>/dev/null || [ $? -eq 1 ] || exit 1
    done <<EOF || exit 1
$(app_search_dirs)
EOF
    [ -z "$elsewhere" ] || printf '%s\n' "$elsewhere"
  } | awk 'NF && !seen[$0]++') || rc=1
  # Each app is asked about on its own. A grep over all of them saved little time,
  # and what it did not show, for whatever reason, was a launcher unseen.
  printf '%s\n' "$all" | while IFS= read -r dir; do
    case "$dir" in ''|*/.aidentity-*|*/.Trash/*|*/.Trashes/*) continue ;; esac
    is_our_launcher "$dir" && printf '%s\n' "$dir" || [ $? -eq 1 ] || exit 1
  done || rc=1
  return "$rc"
}

# The identity of every data directory a launcher points at, space-separated.
# Fails as all_launchers does, after printing what it found, when that could
# not search everywhere: a launcher it missed leaves its data directory
# looking unclaimed.
claimed_dir_ids() { # [launcher list]
  local app d id ids=" " list rc=0
  if [ $# -gt 0 ]; then list=$1; else list=$(all_launchers) || rc=$?; fi
  while IFS= read -r app; do
    [ -n "$app" ] || continue
    d=$(plist_get "$app" "AIdentityDataDir") || rc=1
    [ -n "$d" ] || continue
    id=$(dir_id "$d") && ids="$ids$id " || [ ! -d "$d" ] || rc=1
  done <<EOF || rc=1
$list
EOF
  printf '%s' "$ids"
  return "$rc"
}

human_bytes() {
  [ -d "$1" ] || { printf '0B'; return 0; }
  du -sh "$1" 2>/dev/null | awk '{print $1}' || printf '?'
}

cmd_rename() {
  local from="" to=""
  while [ $# -gt 0 ]; do
    case "$1" in
      -*) die "Unknown option for rename: $1" ;;
      *) if [ -z "$from" ]; then from="$1"; elif [ -z "$to" ]; then to="$1";
         else die "Usage: aidentity rename \"<profile>\" \"<new name>\""; fi; shift ;;
    esac
  done
  [ -n "$from" ] && [ -n "$to" ] || die "Usage: aidentity rename \"<profile>\" \"<new name>\""

  local app; app=$(launcher_for "$from") || exit 1
  validate_profile_name "$to" || exit 1
  from=$(bundle_name "$app")
  # Only the symlink would go, and the launcher behind it would open signed out.
  [ ! -L "$app" ] || die "'$from' is a symlink, not a launcher. Rename the launcher it leads to, or
    move that launcher back here in its place, then re-run."

  local src_app old_data profile badge hex kind=""
  src_app=$(plist_get "$app" "AIdentityTargetApp")
  old_data=$(plist_get "$app" "AIdentityDataDir")
  profile=$(plist_get "$app" "$MARKER_KEY")
  is_main_launcher "$app" && kind="main"
  # The new launcher would open an empty folder.
  [ -n "$kind$old_data" ] \
    || die "Could not read which profile folder '$from' uses, so nothing was renamed. Run this again.
    If it says the same, repair the launcher first: aidentity add \"$(app_ref "$src_app")\" --profile \"$profile\""
  badge=$(launcher_badge "$app" "$src_app" "$profile")
  hex=$(launcher_color "$app" "$from")

  [ -d "$src_app" ] || die "'$from' points at an app that is no longer there:
    $src_app
    Run 'aidentity rebuild' after reinstalling it, or remove the profile."

  # A badge that was only the old name's first letter follows the new name;
  # "Client" kept the "W" of "Work". A badge chosen by hand stays.
  if [ -n "$badge" ] && [ "$badge" = "$(first_upper "$profile")" ]; then
    badge=$(first_upper "$to")
  fi

  local new_label; new_label="$(bundle_name "$src_app") $to"
  local new_slug;  new_slug="$(slugify "$new_label")"
  local new_app="$APPS_DIR/$new_label.app"

  [ "$new_label" = "$from" ] && die "'$from' already has that name."

  # On a disk that ignores case, "Work" -> "work" names this very bundle. That
  # is a rename of this launcher, not a collision with another one.
  if [ -e "$new_app" ] && ! [ "$new_app" -ef "$app" ]; then
    die "There is already something at $new_app. Pick another name."
  fi

  local new_data="" moved=0 others="" rc=0 renaming=1   # build_launcher reads renaming
  if [ "$kind" != "main" ]; then
    [ -n "$new_slug" ] || die "Cannot derive a profile directory from '$new_label'."
    new_data="$DATA_ROOT/$new_slug"

    # A copy of the launcher, made in Finder say, opens this folder too. This
    # search can take seconds, so it comes before the checks: what they find
    # must still be true when the data is moved.
    others=$(launchers_sharing "$old_data" "$app") || rc=$?

    # Renaming while the app is open would move the directory out from under a
    # live Chromium instance.
    if running_on_profile "$old_data"; then
      die "'$from' is running right now. Quit it (aidentity quit \"$from\"), then rename."
    fi

    # Names that differ only in case, or in spaces against hyphens, keep the
    # same directory. Nothing needs to move, and the old -e test refused them.
    if [ "$new_data" = "$old_data" ] || { [ -n "$(dir_id "$old_data")" ] &&
         [ "$(dir_id "$old_data")" = "$(dir_id "$new_data")" ]; }; then
      new_data="$old_data"
    elif [ -e "$new_data" ]; then
      die "A profile directory already exists at:
      $new_data
    Pick a name that does not collide with an existing profile."
    fi

    socket_path_ok "$src_app" "$new_data" "$new_label" new || exit 1

    # Move the data FIRST. If the rebuild then fails, it is moved back and
    # the old launcher, untouched, still points at it.
    if [ "$new_data" != "$old_data" ] && [ -d "$old_data" ]; then
      data_is_ours "$old_data" || die "'$from' records a profile directory outside the aidentity
    data root, so renaming it is not safe:
      $old_data"
      [ "$rc" -ne 1 ] || die "Could not look through every launcher for one that uses the same profile
    directory, so nothing was renamed. $(search_help)"
      [ -z "$others" ] || die "Another launcher uses the same profile directory, and would open signed out: $others
    Remove that launcher first (without --purge, so the data stays), then rename."
      # Set first: an interrupt can come right after the move.
      RENAME_FROM="$old_data"; RENAME_TO="$new_data"
      mv "$old_data" "$new_data" || { RENAME_TO=""; die "Could not move the profile directory to $new_data"; }
      moved=1
    fi
  fi

  if ! build_launcher "$src_app" "$to" "$new_data" "$new_label" "$badge" "$hex" "$kind" \
       "$(filter_extras "$(extras_of "$app/Contents/Info.plist")" "$src_app" "$kind")"; then
    # The old folder is there again when its launcher was opened meanwhile: mv
    # would put the data inside it.
    if [ "$moved" -eq 1 ] && { [ -e "$old_data" ] || ! mv "$new_data" "$old_data" 2>/dev/null; }; then
      RENAME_TO=""
      die "Could not build the renamed launcher, and could not move the profile back.
    The signed-in data is at: $new_data
    Move it back to $old_data by hand; '$from' still points there."
    fi
    die "Could not build the renamed launcher. Nothing was changed."
  fi

  # The new launcher is in place and points at the moved data: an interrupt
  # from here on must not move it back.
  RENAME_TO=""

  # After a case-only rename the old path IS the new launcher. Deleting it
  # would delete the launcher just built.
  # Move it aside first, delete it second, as rm does: rm -rf in place left a
  # locked file's bundle hollow, without its Info.plist, so it was no longer
  # recognised as ours and rm refused it. A bundle that cannot be moved stays
  # whole and recognisable.
  if ! [ "$app" -ef "$new_app" ] && is_our_launcher "$app"; then
    BUILD_STAGE=$(mktemp -d "$APPS_DIR/.aidentity-rename.XXXXXX" 2>/dev/null) || BUILD_STAGE=""
    if [ -z "$BUILD_STAGE" ] || ! mv "$app" "$BUILD_STAGE/" 2>/dev/null; then
      _cleanup_stage
      warn "Could not remove the old launcher; delete it by hand: $app"
    else
      local leftover="$BUILD_STAGE"
      _cleanup_stage || warn "Part of the old launcher could not be deleted (a locked file?).
    It is out of the way, in: $leftover"
    fi
  fi
  ok "Renamed ${C_BOLD}$from${C_RESET} to ${C_BOLD}$new_label${C_RESET}"
  if [ "$kind" = "main" ]; then
    dim "  It still opens your original account."
  elif [ "$moved" -eq 1 ]; then
    printf '   profile   %s\n' "$(dim "$new_data")"
    dim "  The account stays signed in — only the name and directory moved."
  else
    printf '   profile   %s\n' "$(dim "$new_data")"
    dim "  The account stays signed in — only the name changed."
  fi
}

cmd_set() {
  local want="" badge="" color="" no_badge=0 changed=0 add_extras="" clear_args=0 clear_env=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --badge|-b) need_value "$1" "${2:-}"; badge="$2"; shift 2 ;;
      --color|--colour|-c) need_value "$1" "${2:-}"; color="$2"; shift 2 ;;
      --no-badge) no_badge=1; shift ;;
      --arg) [ -n "${2:-}" ] || die "--arg needs a switch, e.g.  --arg --lang=de"
             validate_switch "$2" || exit 1
             add_extras="${add_extras:+$add_extras
}arg$TAB$2"; shift 2 ;;
      --env) [ -n "${2:-}" ] || die "--env needs NAME=value"
             validate_env "$2" || exit 1
             add_extras="${add_extras:+$add_extras
}env$TAB$2"; shift 2 ;;
      --clear-args) clear_args=1; shift ;;
      --clear-env)  clear_env=1; shift ;;
      --own-extensions)    add_extras="${add_extras:+$add_extras
}ext${TAB}1"; shift ;;
      --shared-extensions) add_extras="${add_extras:+$add_extras
}noext"; shift ;;
      -*) die "Unknown option for set: $1" ;;
      *) [ -z "$want" ] && want="$1" || die "Unexpected argument: $1  (quote a name that has spaces)"; shift ;;
    esac
  done
  [ -n "$want" ] || die "Usage: aidentity set \"<profile>\" [--color NAME] [--badge X] [--no-badge]
    [--arg SWITCH] [--env NAME=value] [--clear-args] [--clear-env]
    [--own-extensions | --shared-extensions]"
  [ -n "$badge" ] || [ -n "$color" ] || [ "$no_badge" -eq 1 ] || [ -n "$add_extras" ] \
    || [ "$clear_args" -eq 1 ] || [ "$clear_env" -eq 1 ] \
    || die "Nothing to change. Pass --color, --badge, --no-badge, --arg, --env,
    --clear-args, --clear-env, --own-extensions or --shared-extensions."

  local app; app=$(launcher_for "$want") || exit 1
  want=$(bundle_name "$app")

  local src_app profile data_dir cur_badge cur_hex kind=""
  src_app=$(plist_get "$app" "AIdentityTargetApp")
  profile=$(plist_get "$app" "$MARKER_KEY")
  data_dir=$(plist_get "$app" "AIdentityDataDir")
  is_main_launcher "$app" && kind="main"
  cur_badge=$(launcher_badge "$app" "$src_app" "$profile")
  cur_hex=$(launcher_color "$app" "$want")

  [ -d "$src_app" ] || die "'$want' points at an app that is no longer there:
    $src_app"

  local new_badge="$cur_badge" new_hex="$cur_hex"
  if [ "$no_badge" -eq 1 ]; then
    new_badge=""; changed=1
  elif [ -n "$badge" ]; then
    new_badge=$(first_char "$badge"); changed=1
    [ -n "$new_badge" ] || die "'$badge' is not a character that can be drawn as a badge."
  fi
  if [ -n "$color" ]; then
    new_hex=$(color_hex "$color") \
      || die "Unknown colour '$color'. Try one of: $COLOR_NAMES, or a hex value like 2E7DF6."
    changed=1
    # Asking for a colour with no badge showing is almost certainly a mistake.
    [ -z "$new_badge" ] && [ "$no_badge" -eq 0 ] && {
      new_badge=$(first_upper "$profile")
      dim "  No badge was set, so --color added one: $new_badge"
    }
  fi
  local extras settings_changed=0
  extras=$(filter_extras "$(extras_of "$app/Contents/Info.plist")" "$src_app" "$kind")
  if [ "$clear_args" -eq 1 ]; then extras=$(printf '%s\n' "$extras" | /usr/bin/grep -v "^arg$TAB" || true); changed=1; settings_changed=1; fi
  if [ "$clear_env" -eq 1 ];  then extras=$(printf '%s\n' "$extras" | /usr/bin/grep -v "^env$TAB" || true); changed=1; settings_changed=1; fi
  if [ -n "$add_extras" ]; then extras=$(extras_merge "$extras" "$add_extras"); changed=1; settings_changed=1; fi
  [ "$changed" -eq 1 ] || die "Nothing to change."

  # Only the launcher bundle is rewritten; the profile directory is untouched,
  # so the account stays signed in even if the app is open right now.
  build_launcher "$src_app" "$profile" "$data_dir" "$want" "$new_badge" "$new_hex" "$kind" "$extras" || exit 1
  ok "Updated ${C_BOLD}$want${C_RESET}"
  if [ "$settings_changed" -eq 1 ]; then
    dim "  The signed-in account is untouched. New launch settings apply the next time"
    dim "  this profile opens; quit it first if it is open now."
  else
    dim "  The signed-in account is untouched — only the icon changed."
  fi
}

# Profile directories in the data root that no launcher points at, one per
# line. A folder that is not a profile is not listed. Compared by directory
# identity, not by spelling: a string match made a live profile look orphaned
# whenever its launcher recorded the root differently — a symlinked root, a
# trailing slash, /tmp against /private/tmp.
# Fails, after printing every directory, when the launcher search was
# incomplete (see claimed_dir_ids): one of them may still have a launcher.
orphan_dirs() {
  local claimed d id rc=0
  [ -d "$DATA_ROOT" ] || return 0
  claimed=$(claimed_dir_ids "$@") || rc=$?
  for d in "$DATA_ROOT"/*; do
    [ -d "$d" ] || continue
    id=$(dir_id "$d") || continue
    case "$claimed" in *" $id "*) continue ;; esac
    is_profile_dir "$d" && printf '%s\n' "$d"
  done
  return "$rc"
}

# The launcher name a profile directory's restore record would rebuild, e.g.
# "Claude Work". Fails when the directory has no readable record.
restore_label() {
  local profile src
  [ -f "$1/$RESTORE_RECORD" ] || return 1
  profile=$(record_get "$1" "$MARKER_KEY") || return 1
  src=$(record_get "$1" AIdentityTargetApp) || return 1
  [ -n "$profile" ] && [ -n "$src" ] || return 1
  # Printed to the terminal by restore and prune: a record carrying escape
  # sequences could rewrite what the prune prompt shows. Invalid records are
  # simply not offered.
  validate_profile_name "$profile" 2>/dev/null || return 1
  case "$src" in *[[:cntrl:]]*) return 1 ;; esac
  printf '%s %s' "$(bundle_name "$src")" "$profile"
}

# Rebuild the launcher for one orphaned profile directory from its restore
# record. Everything read from the record is checked as if typed on the
# command line: the profile name is validated, the app must be a real
# Chromium/Electron app and not one of our launchers, and the directory must
# sit inside the data root.
restore_one() {
  local dir="$1" profile src bid found label badge hex
  if ! data_is_ours "$dir"; then
    warn "Skipping $dir — it is outside the aidentity data folder."
    return 1
  fi
  profile=$(record_get "$dir" "$MARKER_KEY") || { warn "Cannot read the restore record in $dir"; return 1; }
  validate_profile_name "$profile" || return 1
  src=$(record_get "$dir" AIdentityTargetApp)
  bid=$(record_get "$dir" AIdentityTargetBundleID)
  is_bundle_id "$bid" || bid=""

  if [ ! -d "$src" ]; then
    # The app moved: look it up by name, then by bundle identifier — but only
    # inside the app folders. A Spotlight hit on a mounted installer or an
    # unpacked download would otherwise be handed this signed-in profile.
    found=$(refind_app "$src" || true)
    if [ -z "$found" ] && [ -n "$bid" ]; then
      # sdir, not dir: dir is the profile folder this function restores.
      local hit sdir
      while IFS= read -r hit; do
        [ -n "$hit" ] || continue
        while IFS= read -r sdir; do
          case "$hit" in "${sdir%/}"/*) found="$hit"; break ;; esac
        done <<EOF
$(app_search_dirs)
EOF
        [ -n "$found" ] && break
      done <<EOF
$(spotlight "kMDItemCFBundleIdentifier == '$bid'")
EOF
    fi
    if [ -z "$found" ]; then
      warn "$(bundle_name "$src") is not installed any more. Reinstall it, then run this again."
      return 1
    fi
    info "  The app moved; using $found"
    src="$found"
  fi
  src=$(resolve_target_app "$src") || return 1

  label="$(bundle_name "$src") $profile"
  if [ -e "$APPS_DIR/$label.app" ]; then
    warn "There is already something at $APPS_DIR/$label.app — remove or rename it first."
    return 1
  fi
  socket_path_ok "$src" "$dir" "$label" restore || return 1

  badge=$(first_char "$(record_get "$dir" AIdentityBadge)")
  hex=$(color_hex "$(record_get "$dir" AIdentityColor)" 2>/dev/null) \
    || hex=$(color_hex "$(auto_color "$label")")

  # The record's launch settings go through build_launcher's checks like any.
  build_launcher "$src" "$profile" "$dir" "$label" "$badge" "$hex" "" \
    "$(filter_extras "$(extras_of "$dir/$RESTORE_RECORD")" "$src" "")" || return 1
  ok "Restored ${C_BOLD}$label${C_RESET} — it opens the same profile folder as before."
}

cmd_restore() {
  local want="" all=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --all|-a) all=1; shift ;;
      -*) die "Unknown option for restore: $1" ;;
      *) [ -z "$want" ] && want="$1" || die "Unexpected argument: $1  (quote a name that has spaces)"; shift ;;
    esac
  done
  [ -n "$want" ] && [ "$all" -eq 1 ] && die "Give a name or --all, not both."

  local dirs=() labels=() d label list searched=1
  list=$(orphan_dirs) || [ $? -eq 2 ] || searched=0
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    label=$(restore_label "$d") || continue
    dirs+=("$d"); labels+=("$label")
  done <<EOF || die "Could not list the profile folders. $(search_help)"
$list
EOF

  if [ "${#dirs[@]}" -eq 0 ]; then
    info "Nothing to restore — every profile with a restore record has a launcher."
    [ -z "$want" ] && [ "$all" -eq 0 ] && return 0
    return 1
  fi
  # A launcher that the search missed would have its profile listed here as if it
  # had none. Rebuilding it would give that profile a second launcher, so only the
  # list goes on.
  if [ "$searched" -eq 0 ]; then
    [ -z "$want" ] && [ "$all" -eq 0 ] || die "Could not look through every launcher, so a profile may still have one. Nothing was restored.
    $(search_help)"
    warn "Could not look through every launcher, so a profile below may still have one."
  fi

  local i=0
  if [ -z "$want" ] && [ "$all" -eq 0 ]; then
    info "${C_BOLD}Profiles whose launcher is gone, and can be rebuilt:${C_RESET}"
    info ""
    while [ "$i" -lt "${#dirs[@]}" ]; do
      printf '  %-28s %s\n' "${labels[$i]}" "$(dim "${dirs[$i]}")"
      i=$((i+1))
    done
    info ""
    dim "  One:  aidentity restore \"${labels[0]}\"      All:  aidentity restore --all"
    return 0
  fi

  local matched=0 failed=0
  while [ "$i" -lt "${#dirs[@]}" ]; do
    if [ "$all" -eq 1 ] || [ "$(lower "${labels[$i]}")" = "$(lower "$want")" ]; then
      matched=$((matched+1))
      restore_one "${dirs[$i]}" || failed=$((failed+1))
    fi
    i=$((i+1))
  done
  [ "$matched" -gt 0 ] || die "No restorable profile named '$want'. Run 'aidentity restore' to see them."
  [ "$failed" -eq 0 ]
}

cmd_prune() {
  local yes=0
  while [ $# -gt 0 ]; do
    case "$1" in
      -y|--yes) yes=1; shift ;;
      -*) die "Unknown option for prune: $1" ;;
      *) die "Unexpected argument: $1" ;;
    esac
  done

  [ -d "$DATA_ROOT" ] || { info "No profile data directory yet — nothing to prune."; return 0; }

  local orphans=() d n=0 label list rc=0
  list=$(orphan_dirs) || rc=$?
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    orphans+=("$d"); n=$((n+1))
  done <<EOF || die "Could not list the profile folders. $(search_help)"
$list
EOF

  if [ "$n" -eq 0 ]; then
    ok "No orphaned profile data — every profile has a launcher."
    return 0
  fi
  # A launcher that the search missed would have its data listed here. Nobody is
  # asked about a list that may be wrong.
  [ "$rc" -ne 2 ] || die "A profile folder may still have a launcher in another place. Nothing was moved.
    Run this again when Spotlight answers. Restarting your Mac can help."
  [ "$rc" -eq 0 ] || die "Could not look through every launcher, so a profile folder may still have one. Nothing was moved.
    $(search_help)"

  info "${C_BOLD}Profile data with no launcher pointing at it:${C_RESET}"
  info ""
  # can[i] is 1 when orphans[i] has a restore record, so the undo hint after
  # the move only promises restore for those.
  local restorable=0 can=()
  for d in "${orphans[@]}"; do
    printf '  %-10s %s\n' "$(human_bytes "$d")" "$(basename "$d")"
    dim "             $d"
    if label=$(restore_label "$d"); then
      dim "             can be restored: aidentity restore \"$label\""
      restorable=$((restorable+1)); can+=(1)
    else
      can+=(0)
    fi
  done
  info ""
  if [ "$restorable" -gt 0 ]; then
    info "To keep an account, restore it first — then it is no longer listed here."
    info ""
  fi
  dim "  This is what is left when a launcher is deleted in Finder, or removed with"
  dim "  'aidentity rm' without --purge. Launchers were looked for in $APPS_DIR"
  dim "  (and folders inside it), in the app folders and through Spotlight. If you"
  dim "  keep a launcher anywhere else, its account is listed here: do not remove it."
  info ""

  if [ "$yes" -eq 0 ]; then
    local reply; reply=$(ask "Move $n orphaned profile(s) to the Trash? Type yes to confirm: ") \
      || die "Nothing to confirm with."
    [ "$reply" = "yes" ] || die "Cancelled. Nothing was moved."
  fi

  local moved=0 failed=0 by_restore=0 by_add=0 dest users i=-1
  for d in "${orphans[@]}"; do
    i=$((i+1))
    # Asked again, as the running check below is: the list above is as old as
    # the question, and a launcher may have been made for this folder since —
    # the list itself says to restore an account first.
    if ! users=$(launchers_sharing "$d"); then
      warn "Skipping $(basename "$d") — could not search everywhere for a launcher that uses it. Run this again."
      failed=$((failed+1))
      continue
    fi
    if [ -n "$users" ]; then
      warn "Skipping $(basename "$d") — a launcher uses it now: $users"
      continue
    fi
    if running_on_profile "$d"; then
      warn "Skipping $(basename "$d") — something is running on it."
      continue
    fi
    if ! data_is_ours "$d"; then
      warn "Skipping $(basename "$d") — outside the aidentity data root."
      continue
    fi
    # trash_path says why when it cannot; the folder then stays where it is.
    if dest=$(trash_path "$d"); then
      moved=$((moved+1))
      dim "  $(basename "$d") is now at: $dest"
      if [ "${can[$i]}" = 1 ]; then by_restore=$((by_restore+1)); else by_add=$((by_add+1)); fi
    else
      failed=$((failed+1))
    fi
  done
  # A failed move is not a success: no green tick, and a non-zero exit.
  if [ "$failed" -eq 0 ]; then
    ok "Moved $moved orphaned profile(s) to the Trash."
  else
    warn "Moved $moved orphaned profile(s) to the Trash. $failed could not be moved and stayed in $DATA_ROOT."
  fi
  if [ "$moved" -gt 0 ]; then
    dim "  To undo, move a folder back into $DATA_ROOT."
    [ "$by_restore" -eq 0 ] || dim "  Then, for one marked \"can be restored\" above, run: aidentity restore"
    if [ "$by_add" -gt 0 ]; then
      dim "  For one without that mark, add the profile again with the same app and"
      dim "  profile name, and it uses the folder:  aidentity add <app> --profile <name>"
    fi
  fi
  [ "$failed" -eq 0 ]
}

# Rebuild one launcher from what its Info.plist records. Profile data is never
# touched. Returns non-zero, after saying why, if it could not be rebuilt.
# Shared by `rebuild` and `doctor --fix`.
rebuild_one() {
  local app="$1" label src_app profile data_dir badge hex kind="" found
  label=$(bundle_name "$app")
  src_app=$(plist_get "$app" "AIdentityTargetApp")
  profile=$(plist_get "$app" "$MARKER_KEY")
  data_dir=$(plist_get "$app" "AIdentityDataDir")
  is_main_launcher "$app" && kind="main"
  hex=$(launcher_color "$app" "$label")

  if [ ! -d "$src_app" ]; then
    # The app moved or was uninstalled. Try to find it again by name before
    # giving up, which covers the common /Applications -> ~/Applications move.
    found=$(refind_app "$src_app" || true)
    if [ -n "$found" ]; then
      info "  $label: target moved, now $(uiw_tilde "$found")"
      src_app="$found"
    else
      warn "$label: target app is missing and could not be found again:"
      dim  "    $(uiw_tilde "$src_app")"
      return 1
    fi
  fi

  # Only now, with the app found: a 1.0.0 launcher's badge is worked out by
  # comparing its icon with the app's, which fails against a path that moved.
  badge=$(launcher_badge "$app" "$src_app" "$profile")
  if is_legacy_launcher "$app"; then
    info "  $label: built by aidentity 1.0.0 — badge and colour restored to its defaults."
    dim  "    A colour or letter you picked yourself back then: aidentity set \"$label\" --color …"
  fi

  if ! build_launcher "$src_app" "$profile" "$data_dir" "$label" "$badge" "$hex" "$kind" \
       "$(filter_extras "$(extras_of "$app/Contents/Info.plist")" "$src_app" "$kind")"; then
    warn "$label: rebuild failed."
    return 1
  fi
  return 0
}

cmd_rebuild() {
  local want="" all=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --all|-a) all=1; shift ;;
      -*) die "Unknown option for rebuild: $1" ;;
      *) [ -z "$want" ] && want="$1" || die "Unexpected argument: $1  (quote a name that has spaces)"; shift ;;
    esac
  done
  [ -n "$want" ] || [ "$all" -eq 1 ] \
    || die "Usage: aidentity rebuild \"<profile>\"   or   aidentity rebuild --all"

  local targets=() app
  if [ "$all" -eq 1 ]; then
    for app in "$APPS_DIR"/*.app; do
      [ -d "$app" ] || continue
      is_our_launcher "$app" && targets+=("$app")
    done
    [ "${#targets[@]}" -gt 0 ] || { info "No profiles to rebuild."; return 0; }
  else
    app=$(launcher_for "$want") || exit 1
    targets+=("$app")
  fi

  local done_n=0 failed=0
  for app in "${targets[@]}"; do
    if rebuild_one "$app"; then done_n=$((done_n+1)); else failed=$((failed+1)); fi
  done

  info ""
  [ "$done_n" -gt 0 ] && ok "Rebuilt $done_n launcher(s)."
  dim "  Profile data was not touched — every account stays signed in."
  # A failure is a failure: this printed a green tick and exited 0 even when
  # nothing could be rebuilt, so a script never noticed.
  if [ "$failed" -gt 0 ]; then
    warn "$failed launcher(s) could not be rebuilt."
    return 1
  fi
  return 0
}
