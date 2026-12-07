# Expiry (docs/design.md, Recall, Expiry). A lesson's `ends:` is a condition say-once can check:
#   date D        today is D or later
#   tag T         the tag exists
#   merged B      branch B is merged into `ends_into:` (or the current branch)
#   exists P      the path exists          gone P          the path is gone
#   script S      package.json has script S                script-gone S   it no longer has it
# Checked at session start and before a lesson is used. A condition that can't be checked (no git,
# not a repository) is unknown, and the lesson stays active. An ended lesson stays on disk with
# `status: ended` and `ended: <date>, <cause>`; the model is told once.
# Needs gate.sh, lesson.sh, enforce.sh, and $P, $STASH from the hook.

SO_ENDNOTES=endnotes   # in the stash: lessons ended this session that the model hasn't been told about

so_git() { command -v git >/dev/null 2>&1 && git -C "$P" rev-parse --git-dir >/dev/null 2>&1 && git -C "$P" "$@"; }

# so_scripts: name<TAB>command for each script in the project's package.json.
so_scripts() {
  [ -f "$P/package.json" ] || return 0
  LC_ALL=C awk '
    !ins && /"scripts"[ \t]*:[ \t]*\{/ { ins = 1; sub(/.*"scripts"[ \t]*:[ \t]*\{/, "") }
    ins {
      line = $0
      while (match(line, /"([^"\\]|\\.)*"[ \t]*:[ \t]*"([^"\\]|\\.)*"/)) {
        kv = substr(line, RSTART, RLENGTH); line = substr(line, RSTART + RLENGTH)
        k = kv; sub(/"[ \t]*:.*/, "", k); sub(/^"/, "", k)
        v = kv; sub(/^"([^"\\]|\\.)*"[ \t]*:[ \t]*"/, "", v); sub(/"$/, "", v)
        print k "\t" v
      }
      if (line ~ /\}/) exit
    }' "$P/package.json"
}
so_has_script() { so_scripts | LC_ALL=C awk -F '\t' -v s="$1" '$1 == s { f = 1 } END { exit !f }'; }

# so_ends_text ENDS INTO: the condition in words, for the person and the log.
so_ends_text() {
  local v=${1#* }
  case "$1" in
    date\ *)        printf 'on %s' "$v" ;;
    tag\ *)         printf 'when the tag %s exists' "$v" ;;
    merged\ *)      printf 'when the branch %s is merged into %s' "$v" "${2:-the current branch}" ;;
    exists\ *)      printf 'when %s exists' "$v" ;;
    gone\ *)        printf 'when %s is gone' "$v" ;;
    script\ *)      printf 'when package.json has the script %s' "$v" ;;
    script-gone\ *) printf 'when package.json no longer has the script %s' "$v" ;;
    *)              printf 'never' ;;
  esac
}

# so_norm_ends ENDS: a valid ends value on line 1 and the merge target (or nothing) on line 2;
# never when the value isn't one say-once can check.
so_norm_ends() {
  local e k v into=""
  e=$(printf '%s' "$1" | sed -e 's/`//g' -e 's/^[[:space:]]*//' -e 's/[[:space:].]*$//')
  k=${e%% *}; v=${e#* }; [ "$v" = "$e" ] && v=""
  case "$k" in
    merged)
      case "$v" in *" into "*) into=${v#* into }; v=${v%% into *} ;; esac
      v=${v#branch }
      printf '%s' "$v$into" | LC_ALL=C grep -qE '^[A-Za-z0-9._/-]+$' || { printf 'never\n\n'; return; } ;;
    date) printf '%s' "$v" | LC_ALL=C grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' || { printf 'never\n\n'; return; } ;;
    tag|script|script-gone) printf '%s' "$v" | LC_ALL=C grep -qE '^[A-Za-z0-9._:/@-]+$' || { printf 'never\n\n'; return; } ;;
    exists|gone) v=${v#./}; case "$v" in ''|/*|*..*) printf 'never\n\n'; return ;; esac ;;
    *) printf 'never\n\n'; return ;;
  esac
  printf '%s %s\n%s\n' "$k" "$v" "$into"
}

# so_end_cause FILE: why the lesson's condition now holds, or nothing (not yet, or unknown).
so_end_cause() {
  local f=$1 e v into tip base
  e=$(so_fm "$f" ends); v=${e#* }
  case "$e" in
    date\ *) [ "$(date +%Y-%m-%d)" \< "$v" ] || printf 'the date %s came' "$v" ;;
    tag\ *) so_git rev-parse -q --verify "refs/tags/$v" >/dev/null && printf 'the tag %s exists' "$v" ;;
    merged\ *)
      into=$(so_fm "$f" ends_into); [ -n "$into" ] || into=HEAD
      tip=$(so_git rev-parse -q --verify "$v^{commit}") || return 0
      so_git rev-parse -q --verify "$into^{commit}" >/dev/null || return 0
      so_git merge-base --is-ancestor "$tip" "$into" || return 0
      # A branch with no work of its own sits on the main line and is trivially "merged": it ends
      # the lesson only once it has moved since the lesson was written, or was merged off the line.
      base=$(so_fm "$f" ends_base)
      if so_git rev-list --first-parent "$into" | grep -qx "$tip"; then
        [ -n "$base" ] && [ "$base" != "$tip" ] || return 0
      fi
      printf 'the branch %s was merged into %s' "$v" "$([ "$into" = HEAD ] && echo "the current branch" || echo "$into")" ;;
    exists\ *) [ -e "$P/$v" ] && printf '%s exists' "$v" ;;
    gone\ *) [ -e "$P/$v" ] || printf '%s is gone' "$v" ;;
    script\ *) so_has_script "$v" && printf 'package.json has the script %s' "$v" ;;
    script-gone\ *) so_has_script "$v" || printf 'package.json no longer has the script %s' "$v" ;;
  esac
  return 0
}

# so_end FILE CAUSE: marks the lesson ended, logs it, and notes it for the model. A lesson Claude Code
# loads natively moves to .say-once/lessons/: Claude Code ignores status: and would keep loading it.
so_end() {
  local f=$1 cause=$2 id when sc rule dest
  id=$(basename "$f" .md); when=$(date +%Y-%m-%d); sc=$(so_fm "$f" scope)
  rule=$(so_body "$f" | head -n 1)
  so_fm_set "$f" status ended ended "$when, $cause" || return 1
  case "$f" in "$P/$SO_RULES/"*)
    dest="$P/$SO_LESSONS/$id.md"
    [ -e "$dest" ] && dest="$P/$SO_LESSONS/$id.ended-$when.md"
    so_put "lesson $id" "$dest" < "$f" && rm -f "$f" && so_log "- $when move $id: out of the native rules, it no longer applies" ;;
  esac
  so_log "- $when end $id ($sc): $cause"
  printf '%s\037%s\n' "$rule" "$cause" | so_put "" "$STASH/$SO_ENDNOTES" append
  return 0
}

# so_live FILE: true when the lesson is active and its condition hasn't come; ends it if it has.
so_live() {
  local cause
  [ "$(so_fm "$1" status)" = active ] || return 1
  case "$(so_fm "$1" ends)" in ''|never) return 0 ;; esac
  cause=$(so_end_cause "$1")
  [ -n "$cause" ] || return 0
  so_end "$1" "$cause"; so_write_index
  return 1
}

# so_expire_all: checks every active lesson (session start).
so_expire_all() {
  local f
  so_all_lessons | while IFS= read -r f; do so_live "$f" >/dev/null; done
}

# so_endnotes: the ended lessons the model hasn't been told about, in words, once.
so_endnotes() {
  [ -s "$STASH/$SO_ENDNOTES" ] || return 0
  LC_ALL=C awk -F '\037' 'NF { printf "- No longer applies: \"%s\" (%s). Don'"'"'t follow it any more. Tell the person in one line that this rule no longer applies, and why, before or with what you do next.\n", $1, $2 }' "$STASH/$SO_ENDNOTES"
  rm -f "$STASH/$SO_ENDNOTES"
}
