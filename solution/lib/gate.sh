# The write gate: the only code in say-once that writes a file (docs/design.md, Scrubber).
# Every lesson, the index, the log, the health log and the session stash go through so_put:
#   scrub the text, check the file name, write a temp file next to the target, mv it in place.
# Fails closed: if the scrubber fails, the text is empty, the target is outside the project and the
# stash, or the file name holds a secret, nothing is written. A redaction or a refusal goes to
# .say-once/health.md, which names what was found, never the value.
# Needs scrub.sh, and $P (the project) and $STASH (the session stash) from the hook.

SO_TMP=""   # the temp file of a write in progress; the hook removes it if it is killed mid-write

# so_health TEXT: one dated line in .say-once/health.md, through the gate like everything else.
# The line is say-once's own words: what was written and what was found, never user text. When the
# scrubber itself is down, it is written unscrubbed, still through a temp file and mv.
so_health() {
  local f="$P/.say-once/health.md" text
  text=$({ [ -f "$f" ] || printf '# say-once health\n\nWrites the scrubber changed or refused, newest last. It names what it found, never the value.\n\n'
    printf -- '- %s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1"; })
  printf '%s\n' "$text" | so_put "" "$f" append && return 0
  printf '%s\n' "$text" | SO_RAW=1 so_put "" "$f" append
}

# so_clean WHAT < TEXT > TEXT: the text scrubbed. A hit is noted in the health log as WHAT
# (empty WHAT: no note). Fails, printing nothing, when the scrubber fails.
so_clean() {
  local res hits
  res=$(so_scrub_hits "$P") || { [ -n "$1" ] && so_health "$1: not written, the scrubber failed (is a .env file unreadable?)"; return 1; }
  hits=${res##*"$SO_FS"}
  [ -n "$hits" ] && [ -n "$1" ] && so_health "$1: written with $hits redacted"
  printf '%s' "${res%"$SO_FS"*}"
}

# so_put WHAT DEST [append] < TEXT: writes the scrubbed text to DEST (replacing it, or after what is
# there with append). WHAT names the write for the health log, like "lesson folder-examples".
so_put() {
  local what=$1 dest=$2 mode=${3:-replace} text rel dir
  case "$dest" in
    "$P"/*) rel=${dest#"$P"/} ;;
    "$STASH"/*) rel=${dest#"$STASH"/} ;;
    *) return 1 ;;
  esac
  case "/$rel/" in */../*) return 1 ;; esac
  if [ -n "${SO_RAW:-}" ]; then   # only so_health, for its own words, when the scrubber is down
    text=$(cat)
  else
    if [ "$(printf '%s\n' "$rel" | so_scrub "$P")" != "$rel" ]; then
      [ -n "$what" ] && so_health "$what: not written, the file name held a secret"
      return 1
    fi
    text=$(so_clean "$what") || return 1
  fi
  [ -n "$text" ] || return 1
  dir=${dest%/*}
  mkdir -p "$dir" || return 1
  SO_TMP="$dir/.say-once-$$.tmp"
  if ( if [ "$mode" = append ] && [ -f "$dest" ]; then cat "$dest" || exit 1; fi
       printf '%s\n' "$text" ) > "$SO_TMP" &&
     [ -s "$SO_TMP" ] && mv -f "$SO_TMP" "$dest"; then
    SO_TMP=""; return 0
  fi
  rm -f "$SO_TMP"; SO_TMP=""; return 1
}
