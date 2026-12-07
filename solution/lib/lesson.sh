# Lessons on disk: reading frontmatter, writing a lesson from a <say-once> block, the index and the log.
# Needs json.sh, scrub.sh and scope.sh. $P is the project, $STASH the session stash.

SO_RULES=.claude/rules/say-once      # always and folder lessons: Claude Code loads these natively
SO_LESSONS=.say-once/lessons          # command lessons: only the PreToolUse hook reads these

# so_fm FILE KEY: a frontmatter value.
so_fm() {
  LC_ALL=C awk -v k="$2" '
    NR == 1 && $0 == "---" { fm = 1; next }
    fm && $0 == "---" { exit }
    fm { i = index($0, ": "); if (i && substr($0, 1, i - 1) == k) { print substr($0, i + 2); exit } }' "$1"
}
# so_body FILE: everything after the frontmatter, blank lines at the top dropped.
so_body() {
  LC_ALL=C awk 'NR == 1 && $0 == "---" { fm = 1; next } fm == 1 && $0 == "---" { fm = 2; next } fm == 1 { next } started || NF { started = 1; print }' "$1"
}
# so_all_lessons: every lesson file, sorted, one per line.
so_all_lessons() {
  ls "$P/$SO_RULES"/*.md "$P/$SO_LESSONS"/*.md 2>/dev/null | LC_ALL=C sort
}

# so_norm_text: lowercase ASCII, punctuation and spaces squeezed to one space. Bytes above ASCII stay.
so_norm_text() {
  LC_ALL=C tr 'A-Z' 'a-z' | LC_ALL=C tr '[:punct:][:space:]' ' ' | LC_ALL=C tr -s ' ' |
    LC_ALL=C sed -e 's/^ //' -e 's/ $//'
}

# so_write_file PATH: writes stdin to PATH, scrubbed, through a temp file and mv. Fails closed.
so_write_file() {
  local dir tmp
  dir=$(dirname "$1"); mkdir -p "$dir" || return 1
  tmp="$dir/.say-once.$$.tmp"
  if so_scrub "$P" > "$tmp" && [ -s "$tmp" ]; then mv -f "$tmp" "$1"; else rm -f "$tmp"; return 1; fi
}
# so_log TEXT: one entry at the end of .say-once/log.md, scrubbed.
so_log() {
  local line
  line=$(printf '%s\n' "$1" | so_scrub "$P") || return 1
  mkdir -p "$P/.say-once" || return 1
  [ -f "$P/.say-once/log.md" ] || printf '# say-once log\n\nEvery add, replace and skip, newest last. Never loaded into context.\n\n' > "$P/.say-once/log.md"
  printf '%s\n' "$line" >> "$P/.say-once/log.md"
}
# so_write_index: .say-once/INDEX.md, rebuilt from the lesson files.
so_write_index() {
  local f
  { printf '# say-once lessons\n\nid | scope | level | status. Folder and command lessons load only where they apply.\n\n'
    so_all_lessons | while IFS= read -r f; do
      printf -- '- %s | %s | %s | %s\n' "$(basename "$f" .md)" "$(so_fm "$f" scope)" "$(so_fm "$f" level)" "$(so_fm "$f" status)"
    done
  } | so_write_file "$P/.say-once/INDEX.md"
}

# so_blocks < MESSAGE: one line per <say-once> block, fields separated by \037, in this order:
# rule reason who quote scope ends level.
so_blocks() {
  LC_ALL=C awk '
    /<say-once>/ { inb = 1; split("", f); next }
    /<\/say-once>/ {
      if (inb) printf "%s\037%s\037%s\037%s\037%s\037%s\037%s\n", f["rule"], f["reason"], f["who"], f["quote"], f["scope"], f["ends"], f["level"]
      inb = 0; next
    }
    inb {
      i = index($0, ":"); if (!i) next
      k = tolower(substr($0, 1, i - 1)); gsub(/^[ \t*-]+|[ \t*]+$/, "", k)
      v = substr($0, i + 1); gsub(/\t/, " ", v); gsub(/^ +| +$/, "", v)
      if (!(k in f)) f[k] = v
    }'
}

# so_quote_ok NORM_QUOTE NORM_WHO: true when one prompt stashed this session holds the quote and,
# unless who is the person, that name too.
so_quote_ok() {
  [ -f "$STASH/prompts" ] || return 1
  [ "${#1}" -ge 8 ] || return 1
  LC_ALL=C awk -v q="$1" -v w="$2" '
    { l = " " $0 " " }
    index(l, " " q " ") && (w == "" || index(l, " " w " ")) { found = 1 }
    END { exit !found }' "$STASH/prompts"
}

# so_capture MESSAGE: writes a lesson for each valid block. For each lesson whose scope was inferred,
# prints one line: <scope as words>\037<rule>.
so_capture() {
  local rule reason who quote scope ends level nq nw s inferred id dir file paths sline refs old when body
  printf '%s\n' "$1" | so_blocks | while IFS=$'\037' read -r rule reason who quote scope ends level; do
    if [ -z "$rule" ] || [ -z "$quote" ]; then so_log "- $(date +%Y-%m-%d) skip: a block without rule or quote"; continue; fi
    quote=$(printf '%s' "$quote" | so_scrub "$P") || continue
    nq=$(printf '%s' "$quote" | so_norm_text)
    case $(printf '%s' "$who" | so_norm_text) in ''|me|i|myself|'the person'|user) who=me; nw="" ;;
      *) nw=$(printf '%s' "$who" | so_norm_text) ;; esac
    if ! so_quote_ok "$nq" "$nw"; then so_log "- $(date +%Y-%m-%d) skip: quote or name not found in this session's prompts"; continue; fi
    case "$level" in note|warn|block) ;; *) level=warn ;; esac
    case "$ends" in never|date\ *|tag\ *|merged\ *|exists\ *|gone\ *|script\ *) ;; *) ends=never ;; esac
    [ -n "$reason" ] || reason="not stated"

    s=$(so_norm_scope "$scope"); inferred=""
    if [ "$s" = unsaid ]; then
      s=always; [ -f "$STASH/touched" ] && s=$(so_infer_scope < "$STASH/touched")
      [ -n "$s" ] || s=always; inferred=1
    fi
    paths=""; refs=""
    case "$s" in
      always)     id="always-$(so_slug "$rule")"; dir=$SO_RULES; sline=always ;;
      folder\ *)  id="folder-$(so_slug "${s#folder }")"; dir=$SO_RULES; sline="folder ${s#folder }/"; paths="${s#folder }/**"; refs="${s#folder }/" ;;
      command\ *) id="command-$(so_slug "${s#command }")"; dir=$SO_LESSONS; sline=$s; refs=${s#command }; refs=${refs%% *} ;;
    esac
    file="$P/$dir/$id.md"; when=$(date +%Y-%m-%d)
    old=""; [ -f "$file" ] && old=$(so_body "$file")
    body=$rule; [ "$reason" = "not stated" ] || body="$body
Why: $reason"
    {
      echo ---
      [ -n "$paths" ] && echo "paths: $paths"
      echo "id: $id"
      echo "scope: $sline"
      echo "level: $level"
      echo "who: $who"
      echo "when: $when"
      echo "quote: $quote"
      echo "reason: $reason"
      echo "source: chat"
      echo "refs: $refs"
      echo "ends: $ends"
      echo "status: active"
      echo ---
      echo
      printf '%s\n' "$body"
    } | so_write_file "$file" || continue
    if [ -n "$old" ]; then
      so_log "- $when replace $id ($sline): $rule
  was: $(printf '%s' "$old" | tr '\n' ' ')"
    else
      so_log "- $when add $id ($sline): $rule"
    fi
    so_write_index
    if [ -n "$inferred" ]; then
      case "$s" in always) echo "the whole project"$'\037'"$rule" ;; *) echo "$sline"$'\037'"$rule" ;; esac
    fi
  done
}
