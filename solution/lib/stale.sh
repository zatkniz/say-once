# Staleness (docs/design.md, Recall, Stale). Nobody set a condition, but the code moved: a path, a
# package.json script or a project command an active lesson names in `refs:` is gone. The lesson is
# flagged, never ended: in .say-once/stale.tsv, the index and the log, and to the model once, in the
# briefing of the session it is found. When the lesson is used later, its text carries a note.
# The replacement is suggested only when the project shows one: a rename git saw, a single file of the
# same name, or a single script that runs the same command.
# Needs gate.sh, lesson.sh, expire.sh, and $P, $STASH from the hook.

SO_STALE=.say-once/stale.tsv      # id, ref, suggestion, date
SO_REFCMD=.say-once/refs.tsv      # script name, its command when a lesson first named it

# so_text_refs TEXT: what the text names that exists in the project, one per line: paths and project
# commands as they are, scripts as script:<name>. Global tools (mocha, git) are not refs.
so_text_refs() {
  local t w s
  t=$(printf '%s' "$1" | tr '\n`"'"'"'(),;' '       ')
  for w in $t; do
    w=${w%.}; w=${w%:}; w=${w#./}; w=${w%/}
    case "$w" in ''|-*|*://*|/*|*..*|'~'*|*'*'*) continue ;; esac
    case "$w" in */*|*.[A-Za-z]*) [ -e "$P/$w" ] && printf '%s\n' "$w" ;; esac
  done
  printf '%s\n' "$t" | LC_ALL=C awk '{
      for (i = 1; i < NF; i++) if ($i ~ /^(npm|yarn|pnpm)$/) {
        s = $(i + 1); if (s == "run" || s == "run-script") s = $(i + 2)
        sub(/[.:]+$/, "", s); if (s != "") print s
      } }' | while IFS= read -r s; do so_has_script "$s" && printf 'script:%s\n' "$s"; done
}

# so_note_refcmds REFS: keeps the command of each script ref, the first time it is named.
so_note_refcmds() {
  local r n c f="$P/$SO_REFCMD"
  printf '%s\n' "$1" | tr ',' '\n' | sed 's/^ *//' | while IFS= read -r r; do
    case "$r" in script:?*) n=${r#script:} ;; *) continue ;; esac
    [ -f "$f" ] && LC_ALL=C awk -F '\t' -v n="$n" '$1 == n { f = 1 } END { exit !f }' "$f" && continue
    c=$(so_scripts | LC_ALL=C awk -F '\t' -v n="$n" '$1 == n { print $2; exit }')
    [ -n "$c" ] && printf '%s\t%s\n' "$n" "$c" | so_put "" "$f" append
  done
}

# so_ref_gone REF: true when the ref no longer exists. Bare words (a command's tool) aren't checked.
so_ref_gone() {
  case "$1" in
    script:?*) [ -f "$P/package.json" ] && ! so_has_script "${1#script:}" ;;
    */*|*.[A-Za-z]*) [ ! -e "$P/${1%/}" ] ;;
    *) return 1 ;;
  esac
}

# so_suggest REF: the obvious replacement, or nothing.
so_suggest() {
  local r=${1%/} c n
  case "$r" in
    script:*)
      c=$(LC_ALL=C awk -F '\t' -v n="${r#script:}" '$1 == n { print $2; exit }' "$P/$SO_REFCMD" 2>/dev/null)
      [ -n "$c" ] || return 0
      n=$(so_scripts | LC_ALL=C awk -F '\t' -v c="$c" '$2 == c { print $1 }')
      [ -n "$n" ] && [ "$(printf '%s\n' "$n" | wc -l | tr -d ' ')" = 1 ] && printf 'script:%s' "$n"
      return 0 ;;
  esac
  n=$(so_git status --porcelain -M 2>/dev/null | LC_ALL=C awk -v o="$r" '$1 ~ /^R/ && $2 == o && $3 == "->" { print $4; exit }')
  [ -n "$n" ] || n=$(so_git log -M --diff-filter=R --name-status --format= -n 200 2>/dev/null |
    LC_ALL=C awk -F '\t' -v o="$r" '$1 ~ /^R/ && $2 == o { print $3; exit }')
  if [ -z "$n" ]; then
    n=$(cd "$P" && find . -name "${r##*/}" -not -path './node_modules/*' -not -path './.git/*' -not -path './.say-once/*' 2>/dev/null)
    [ -n "$n" ] && [ "$(printf '%s\n' "$n" | wc -l | tr -d ' ')" = 1 ] && n=${n#./} || n=""
  fi
  [ -n "$n" ] && [ -e "$P/$n" ] && printf '%s' "$n"
  return 0
}

so_ref_words() { case "$1" in script:*) printf 'script %s' "${1#script:}" ;; *) printf '%s' "$1" ;; esac; }

# so_stale_all: the session-start check. Prints the briefing lines for lessons newly found stale.
so_stale_all() {
  local f id r sug now prev cur when
  prev=""; [ -f "$P/$SO_STALE" ] && prev=$(cat "$P/$SO_STALE")
  when=$(date +%Y-%m-%d)
  cur=$(so_all_lessons | while IFS= read -r f; do
    [ "$(so_fm "$f" status)" = active ] || continue
    id=$(basename "$f" .md)
    so_fm "$f" refs | tr ',' '\n' | sed -e 's/^ *//' -e 's/ *$//' | while IFS= read -r r; do
      [ -n "$r" ] && so_ref_gone "$r" || continue
      sug=$(so_suggest "$r")
      old=$(printf '%s\n' "$prev" | LC_ALL=C awk -F '\t' -v i="$id" -v r="$r" '$1 == i && $2 == r { print $4; exit }')
      printf '%s\t%s\t%s\t%s\n' "$id" "$r" "$sug" "${old:-$when}"
    done
  done)
  # new flags: logged and told; cleared ones: logged
  printf '%s\n' "$cur" | while IFS=$'\t' read -r id r sug now; do
    [ -n "$id" ] || continue
    printf '%s\n' "$prev" | LC_ALL=C awk -F '\t' -v i="$id" -v r="$r" '$1 == i && $2 == r { f = 1 } END { exit !f }' && continue
    so_log "- $when stale $id: $r no longer exists${sug:+; maybe $sug}" >/dev/null
    f=$(so_all_lessons | grep "/$id.md$" | head -n 1)
    printf -- '- "%s" names %s, which no longer exists.%s Its reason may be out of date: when it comes up, tell the person instead of repeating it as fact, and ask whether to update the lesson.\n' \
      "$(so_body "$f" | head -n 1)" "$(so_ref_words "$r")" "${sug:+ The project now has $(so_ref_words "$sug"), which looks like its replacement.}"
  done
  printf '%s\n' "$prev" | while IFS=$'\t' read -r id r sug now; do
    [ -n "$id" ] || continue
    printf '%s\n' "$cur" | LC_ALL=C awk -F '\t' -v i="$id" -v r="$r" '$1 == i && $2 == r { f = 1 } END { exit !f }' && continue
    so_log "- $when fresh $id: $r is back, or the lesson no longer names it" >/dev/null
  done
  if [ -n "$cur" ]; then printf '%s\n' "$cur" | so_put "" "$P/$SO_STALE"; else rm -f "$P/$SO_STALE"; fi
  so_write_index
}

# so_stale_words ID: "a gone, maybe b; c gone" for the index, or nothing.
so_stale_words() {
  [ -f "$P/$SO_STALE" ] || return 0
  LC_ALL=C awk -F '\t' -v i="$1" '$1 == i { w = $2; sub(/^script:/, "script ", w); s = $3; sub(/^script:/, "script ", s)
    o = o (o ? "; " : "") w " gone" (s != "" ? ", maybe " s : "") } END { printf "%s", o }' "$P/$SO_STALE"
}

# so_lesson_text FILE: the lesson's body, with a note when it is stale.
so_lesson_text() {
  local id w
  so_body "$1"
  id=$(basename "$1" .md)
  [ -f "$P/$SO_STALE" ] || return 0
  LC_ALL=C awk -F '\t' -v i="$id" '$1 == i { w = $2; sub(/^script:/, "script ", w); s = $3; sub(/^script:/, "script ", s)
    printf "Note: this lesson names %s, which no longer exists%s. Its reason may be out of date: tell the person, don'"'"'t repeat it as fact.\n", w, (s != "" ? " (the project now has " s ")" : "") }' "$P/$SO_STALE"
}
