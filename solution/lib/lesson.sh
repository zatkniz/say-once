# Lessons on disk: reading frontmatter, writing a lesson from a <say-once> block, the index and the log.
# Needs json.sh, scrub.sh, gate.sh and scope.sh. $P is the project, $STASH the session stash.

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

# so_log TEXT: one entry at the end of .say-once/log.md, through the gate.
so_log() {
  local f="$P/.say-once/log.md"
  { [ -f "$f" ] || printf '# say-once log\n\nEvery add, replace and skip, newest last. Never loaded into context.\n\n'
    printf '%s\n' "$1"
  } | so_put log "$f" append
}
# so_write_index: .say-once/INDEX.md, rebuilt from the lesson files.
so_write_index() {
  local f
  local st
  { printf '# say-once lessons\n\nid | scope | level | status. Folder and command lessons load only where they apply.\n\n'
    so_all_lessons | while IFS= read -r f; do
      st=$(so_stale_words "$(basename "$f" .md)")
      printf -- '- %s | %s | %s | %s%s\n' "$(basename "$f" .md)" "$(so_fm "$f" scope)" "$(so_fm "$f" level)" "$(so_fm "$f" status)" "${st:+ | stale: $st}"
    done
  } | so_put index "$P/.say-once/INDEX.md"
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
# unless who is the person, that name too. "redacted" in the quote stands for one or more words of
# the prompt: Claude writes [redacted] where the person typed a secret, and the scrubber may have
# caught it in the prompt or not. The rest of the quote must be 8 characters or more of real words.
so_quote_ok() {
  [ -f "$STASH/prompts" ] || return 1
  LC_ALL=C awk -v q="$1" -v w="$2" '
    BEGIN {
      n = split(q, W, " "); re = ""; lit = 0
      for (i = 1; i <= n; i++) {
        if (W[i] == "redacted") t = "[^ ]+( [^ ]+)*"; else { t = W[i]; lit += length(W[i]) }
        re = re (re == "" ? "" : " ") t
      }
      if (lit < 8) exit 1
      re = "(^| )" re "( |$)"
    }
    $0 ~ re && (w == "" || index(" " $0 " ", " " w " ")) { found = 1 }
    END { exit !found }' "$STASH/prompts"
}

# so_capture MESSAGE: writes a lesson for each valid block, and prints what the person should hear,
# one line each, fields split by \037:
#   S <scope as words> <rule>   the scope was inferred from the turn's files
#   E <condition in words> <rule>   the rule ends on a condition say-once will check
#   W <> <rule>   the person said until or while, but no condition say-once can check came with it
so_capture() {
  local rule srule reason who quote scope ends level nq nw s inferred id dir file paths sline refs old when body into base ne src fx
  printf '%s\n' "$1" | so_blocks | while IFS=$'\037' read -r rule reason who quote scope ends level; do
    if [ -z "$rule" ] || [ -z "$quote" ]; then so_log "- $(date +%Y-%m-%d) skip: a block without rule or quote"; continue; fi
    # The quote is checked, and the id built, from scrubbed copies: a secret never reaches a file
    # name, and the gate scrubs and notes what the lesson itself held.
    nq=$(printf '%s' "$quote" | so_scrub "$P" | so_norm_text) || continue
    srule=$(printf '%s' "$rule" | so_scrub "$P") || continue
    case $(printf '%s' "$who" | so_norm_text) in ''|me|i|myself|'the person'|user) who=me; nw="" ;;
      *) nw=$(printf '%s' "$who" | so_norm_text) ;; esac
    if ! so_quote_ok "$nq" "$nw"; then so_log "- $(date +%Y-%m-%d) skip: quote or name not found in this session's prompts"; continue; fi
    if so_fail_request "$(so_norm_scope "$scope")" "$nq"; then
      so_log "- $(date +%Y-%m-%d) skip: a request, not a rule, for a command that failed; the failure lesson stands: $rule"; continue
    fi
    case "$level" in note|warn|block) ;; *) level=warn ;; esac
    ne=$(so_norm_ends "$ends"); ends=$(printf '%s\n' "$ne" | sed -n 1p); into=$(printf '%s\n' "$ne" | sed -n 2p)
    base=""; case "$ends" in merged\ *) base=$(so_git rev-parse -q --verify "${ends#merged }^{commit}" 2>/dev/null) ;; esac
    [ -n "$reason" ] || reason="not stated"

    s=$(so_norm_scope "$scope"); inferred=""
    if [ "$s" = unsaid ]; then
      s=always; [ -f "$STASH/touched" ] && s=$(so_infer_scope < "$STASH/touched")
      [ -n "$s" ] || s=always; inferred=1
    fi
    src=chat; fx=""
    fx=$(so_fail_explained "$s") && src=failure
    paths=""; refs=""
    case "$s" in
      always)     id="always-$(so_rule_id "$srule")"; dir=$SO_RULES; sline=always ;;
      folder\ *)  id="folder-$(so_slug "${s#folder }")"; dir=$SO_RULES; sline="folder ${s#folder }/"; paths="${s#folder }/**"; refs="${s#folder }/" ;;
      command\ *) id="command-$(so_slug "${s#command }")"; dir=$SO_LESSONS; sline=$s ;;
      path\ *)    id="path-$(so_slug "${s#path }")"; dir=$SO_LESSONS; sline=$s; refs=${s#path } ;;
    esac
    # refs: what the lesson names that exists now, so the stale check can tell when it moves
    refs=$( { [ -n "$refs" ] && printf '%s\n' "$refs"; so_text_refs "$rule $reason $quote $sline"; } | LC_ALL=C awk 'NF && !s[$0]++' | paste -sd ',' - | sed 's/,/, /g')
    so_note_refcmds "$refs"
    file="$P/$dir/$id.md"; when=$(date +%Y-%m-%d)
    # A block lesson, set or escalated after a breach, is not replaced from chat: a later block that
    # rephrases it can drop the level and the count, and the very next call goes through (6.1 trial).
    # It changes by editing the lesson file.
    if [ -f "$file" ] && [ "$(so_fm "$file" status)" = active ] && [ "$(so_fm "$file" level)" = block ]; then
      so_log "- $when kept $id ($sline): a block lesson is not replaced from chat; asked: $rule"
      continue
    fi
    # An ended lesson on the same subject is kept as it is, under a dated name: a new rule doesn't
    # overwrite the record of the old one.
    for old in "$P/$SO_RULES/$id.md" "$P/$SO_LESSONS/$id.md"; do
      [ -f "$old" ] && [ "$(so_fm "$old" status)" = ended ] || continue
      so_put "lesson $id" "$P/$SO_LESSONS/$id.ended-$when.md" < "$old" && rm -f "$old"
    done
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
      echo "source: $src"
      [ -n "$fx" ] && printf 'failed: %s\nerror: %s\n' "$(printf '%s\n' "$fx" | sed -n 1p)" "$(printf '%s\n' "$fx" | sed -n 2p)"
      echo "refs: $refs"
      echo "ends: $ends"
      [ -n "$into" ] && echo "ends_into: $into"
      [ -n "$base" ] && echo "ends_base: $base"
      echo "status: active"
      echo ---
      echo
      printf '%s\n' "$body"
    } | so_put "lesson $id" "$file" || continue
    if [ -n "$old" ]; then
      so_log "- $when replace $id ($sline): $rule
  was: $(printf '%s' "$old" | tr '\n' ' ')"
    else
      so_log "- $when add $id ($sline): $rule"
    fi
    so_write_index
    if [ -n "$inferred" ]; then
      case "$s" in always) echo "S"$'\037'"the whole project"$'\037'"$srule" ;; *) echo "S"$'\037'"$sline"$'\037'"$srule" ;; esac
    fi
    if [ "$ends" != never ]; then
      echo "E"$'\037'"$(so_ends_text "$ends" "$into")"$'\037'"$srule"
    elif printf '%s' "$nq" | LC_ALL=C grep -qE '(^| )(until|till|while|for now|as long as)( |$)'; then
      echo "W"$'\037\037'"$srule"
    fi
  done
}
