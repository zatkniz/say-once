# Lessons on disk: reading frontmatter, writing a lesson from a <say-once> block, the index and the log.
# Needs json.sh, scrub.sh, gate.sh and scope.sh. $P is the project, $STASH the session stash.

SO_RULES=.claude/rules/say-once      # always and folder lessons: Claude Code loads these natively
SO_LESSONS=.say-once/lessons          # command lessons: only the PreToolUse hook reads these
SO_SUP=.say-once/superseded           # replaced lessons, kept for the record: nothing ever loads these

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
    { so_all_lessons; ls "$P/$SO_SUP"/*.md 2>/dev/null | LC_ALL=C sort; } | while IFS= read -r f; do
      st=$(so_stale_words "$(basename "$f" .md)")
      printf -- '- %s | %s | %s | %s%s\n' "$(basename "$f" .md)" "$(so_fm "$f" scope)" "$(so_fm "$f" level)" "$(so_fm "$f" status)" "${st:+ | stale: $st}"
    done
  } | so_put index "$P/.say-once/INDEX.md"
}

# so_blocks < MESSAGE: one line per <say-once> block, fields separated by \037, in this order:
# rule reason who quote scope ends level replaces.
so_blocks() {
  LC_ALL=C awk '
    /<say-once>/ { inb = 1; split("", f); next }
    /<\/say-once>/ {
      if (inb) printf "%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\n", f["rule"], f["reason"], f["who"], f["quote"], f["scope"], f["ends"], f["level"], f["replaces"]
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

# so_rule_line FILE: the lesson's rule as written, the first body line that isn't a "Replaces" note.
so_rule_line() { so_body "$1" | LC_ALL=C grep -v '^Replaces ' | head -n 1; }

# so_key SCOPE RULE: the words that name the subject, one per line: a command's tool and subcommand,
# a protected path, and for a rule about the whole project or a folder, the commands it names.
so_key() {
  { case "$1" in
    command\ *) printf '%s\n' "${1#command }" | awk '{ print ($2 != "" && $2 !~ /^-/) ? $1 " " $2 : $1 }' ;;
    path\ *) printf '%s\n' "${1#path }" ;;
    *) printf '%s\n' "$2" | tr -d '`' | LC_ALL=C awk '
         { n = split($0, W, /[ \t]+/)
           for (i = 1; i < n; i++) if (W[i] ~ /^(npm|npx|yarn|pnpm|bun|node|git|make|docker|cargo|go|pip|composer|php)$/ && W[i+1] ~ /^[a-z][a-z0-9:_-]*$/) print W[i] " " W[i+1] }' ;;
  esac
  # flags and paths the rule names tie it to a lesson that names them, whatever its scope
  printf '%s\n' "$2" | tr -d '`' | tr ' \t' '\n\n' | sed -E 's/[.,;:)]+$//; s/^[(<"]+//' |
    LC_ALL=C grep -E '^(--[a-z][a-z0-9-]{2,}|[A-Za-z0-9._-]+/[A-Za-z0-9._/-]+)$'
  } | LC_ALL=C awk 'NF && !s[$0]++'
}
# so_mentions TEXT KEY: true when KEY appears in TEXT as whole words.
so_mentions() {
  printf '%s\n' "$1" | tr -d '`' | LC_ALL=C awk -v k="$2" '{ t = " " $0 " "; gsub(/[^A-Za-z0-9._\/:@-]+/, " ", t); if (index(t, " " k " ")) f = 1 } END { exit !f }'
}
# so_overlap ID SCOPE RULE: what else is about the same subject, one per line, "id<TAB>text" for an
# active lesson with another id, "<file> line N<TAB>text" for an instruction-file line no lesson
# replaces yet.
so_overlap() {
  local keys k f fid sc txt line n src
  keys=$(so_key "$2" "$3"); [ -n "$keys" ] || return 0
  for f in $(so_all_lessons); do
    fid=$(basename "$f" .md); [ "$fid" = "$1" ] && continue
    [ "$(so_fm "$f" status)" = active ] || continue
    sc=$(so_fm "$f" scope); txt=$(so_rule_line "$f")
    while IFS= read -r k; do
      if so_mentions "$sc $txt" "$k"; then printf '%s\t%s\n' "$fid" "$txt"; break; fi
    done <<EOF
$keys
EOF
  done
  for src in $(so_instruction_files 2>/dev/null); do
    n=0
    while IFS= read -r line || [ -n "$line" ]; do
      n=$((n + 1))
      case "$line" in ''|'#'*) continue ;; esac
      grep -qx "supersedes: $src line $n" "$P/$SO_RULES"/*.md "$P/$SO_LESSONS"/*.md 2>/dev/null && continue
      while IFS= read -r k; do
        if so_mentions "$line" "$k"; then printf '%s line %s\t%s\n' "$src" "$n" "$line"; break; fi
      done <<EOF
$keys
EOF
    done < "$P/$src"
  done
}
# so_supersede FILE NEWID: keeps the lesson FILE under .say-once/superseded/, marked superseded and
# pointing at NEWID, and removes it from where it loads. Prints the record's path under .say-once/.
so_supersede() {
  local f=$1 id when dest i=1
  id=$(basename "$f" .md); when=$(date +%Y-%m-%d)
  dest="$P/$SO_SUP/$id-$when.md"
  while [ -e "$dest" ]; do i=$((i + 1)); dest="$P/$SO_SUP/$id-$when-$i.md"; done
  so_put "lesson $id" "$dest" < "$f" || return 1
  so_fm_set "$dest" status superseded superseded "$when" superseded_by "$2" || return 1
  [ "$f" = "$P/$SO_RULES/$2.md" ] || [ "$f" = "$P/$SO_LESSONS/$2.md" ] || rm -f "$f"
  printf '%s' "${dest#"$P/.say-once/"}"
}
# so_propose FILE LINE KIND OLD NEW [NOTE]: an edit the person can accept, one row in
# .say-once/proposals.tsv: n, file, line, kind, old text, new text, status, date, note. The same file,
# kind and old text is never proposed twice, whatever the person answered: returns 3 then.
so_propose() {
  local f="$P/.say-once/proposals.tsv" n old
  old=$(printf '%s' "$4" | tr '\t\n' '  ')
  [ -f "$f" ] && LC_ALL=C awk -F '\t' -v a="$1" -v c="$3" -v o="$old" '$2 == a && $4 == c && $5 == o { x = 1 } END { exit !x }' "$f" && return 3
  n=$(( $( [ -f "$f" ] && LC_ALL=C awk -F '\t' '$1 + 0 > m { m = $1 + 0 } END { print m + 0 }' "$f" || echo 0) + 1 ))
  printf '%s\t%s\t%s\t%s\t%s\t%s\tnew\t%s\t%s\n' "$n" "$1" "$2" "$3" "$old" "$(printf '%s' "$5" | tr '\t\n' '  ')" "$(date +%Y-%m-%d)" "$(printf '%s' "${6:-}" | tr '\t\n' '  ')" |
    so_put proposals "$f" append || return 1
  printf '%s' "$n" > /dev/null
}

# so_quote_message NORM_QUOTE: the person's message, as typed, that holds the quote (the latest one),
# or nothing. The prompt stash and its raw copy have one line per message.
so_quote_message() {
  local n
  [ -f "$STASH/prompts" ] && [ -f "$STASH/prompts.raw" ] || return 0
  n=$(LC_ALL=C awk -v q="$1" '
    BEGIN { k = split(q, W, " "); re = ""
            for (i = 1; i <= k; i++) re = re (re == "" ? "" : " ") (W[i] == "redacted" ? "[^ ]+( [^ ]+)*" : W[i])
            re = "(^| )" re "( |$)" }
    $0 ~ re { m = NR } END { if (m) print m }' "$STASH/prompts")
  [ -n "$n" ] && sed -n "${n}p" "$STASH/prompts.raw"
}

# so_named_folder TEXT: "folder <d>" when TEXT names exactly one top-level folder of the project as a
# place: "in d", "under d", "new d", "every d", "d/". Nothing otherwise.
so_named_folder() {
  local d hits=""
  for d in "$P"/*/; do
    d=${d%/}; d=${d##*/}
    case "$d" in node_modules|'*') continue ;; esac
    printf ' %s ' "$1" | tr 'A-Z' 'a-z' | LC_ALL=C grep -qE "( (in|under|inside|into|new|every|each|all) $d([ .,;:/]|$))|( \.?/?$d/)" && hits="$hits$d
"
  done
  [ "$(printf '%s' "$hits" | grep -c .)" -eq 1 ] && printf 'folder %s' "$(printf '%s' "$hits" | grep .)"
}

# so_capture MESSAGE [active]: writes a lesson for each valid block, and prints what the person should hear,
# one line each, fields split by \037:
#   S <scope as words> <rule>   the scope was inferred from the turn's files
#   E <condition in words> <rule>   the rule ends on a condition say-once will check
#   W <> <rule>   the person said until or while, but no condition say-once can check came with it
#   O <what overlaps> <rule>   not written: other lessons or instruction lines are on the same subject
# With active (the Stop hook's own follow-up turn) only blocks that carry replaces: are handled.
so_capture() {
  local rule srule reason who quote scope ends level nq nw s inferred id dir file paths sline refs old when body into base ne src fx
  local replaces ov rf sup ext extline extfile extn oldrule nm pn sn msgtxt nmsg
  printf '%s\n' "$1" | so_blocks | while IFS=$'\037' read -r rule reason who quote scope ends level replaces; do
    [ -n "${2:-}" ] && [ -z "$replaces" ] && continue
    if [ -z "$rule" ] || [ -z "$quote" ]; then so_log "- $(date +%Y-%m-%d) skip: a block without rule or quote"; continue; fi
    # The quote is checked, and the id built, from scrubbed copies: a secret never reaches a file
    # name, and the gate scrubs and notes what the lesson itself held.
    nq=$(printf '%s' "$quote" | so_scrub "$P" | so_norm_text) || continue
    srule=$(printf '%s' "$rule" | so_scrub "$P") || continue
    # who: me, a name, or "me and <name>". Only the name part has to be in the person's prompt.
    nw=$(printf '%s' "$who" | so_norm_text | sed -E 's/^(me|i) and //; s/ and (me|i)$//; s/^(me|i|myself|the person|user)$//')
    # From the message: "X and I", "I and X", "me and X" or "with X" is "me and X" (1.2: "Maria and I
    # agreed"); otherwise "we" with exactly one person named is that person (1.1: "we leave
    # History.md alone ..., Maria writes it"). A capital word before a number is a product (Express 5).
    # Otherwise, or when the model named someone else, its answer stands.
    # read from the whole message the quote came from: the quote may leave out "Maria and I agreed"
    msgtxt=$(so_quote_message "$nq"); [ -n "$msgtxt" ] || msgtxt=$quote
    nmsg=$(printf '%s' "$msgtxt" | so_norm_text)
    nm=$(printf '%s\n%s\n' "$msgtxt" "$quote" | LC_ALL=C awk '
      function nameok(w) { return w ~ /^[A-Z][a-z]+$/ && w !~ /file$/ && !index(" I We Our The This That Now Then Never Always Don Do Please Quick Correction Monday Tuesday Wednesday Thursday Friday Saturday Sunday ", " " w " ") }
      { split("", C); split("", L); n = split($0, W, /[ \t]+/)
        for (i = 1; i <= n; i++) { C[i] = W[i]; gsub(/[,;:.!?)"]+$/, "", C[i]); L[i] = tolower(C[i]) }
        for (i = 1; i <= n; i++) {
          if (!nameok(C[i])) continue
          if ((L[i + 1] == "and" && (L[i + 2] == "i" || L[i + 2] == "me")) || (i > 2 && L[i - 1] == "and" && (L[i - 2] == "i" || L[i - 2] == "me")) || (i > 1 && L[i - 1] == "with")) { if (!p[C[i]]++) print "P " C[i]; continue }
          if (i == 1 || W[i - 1] ~ /[.:!?]$/ || C[i + 1] ~ /^[0-9]/) continue
          if (!s[C[i]]++ && !p[C[i]]) print "N " C[i]
        } }')
    pn=$(printf '%s\n' "$nm" | sed -n 's/^P //p' | LC_ALL=C awk '!s[$0]++')
    sn=$(printf '%s\n' "$nm" | sed -n 's/^N //p' | LC_ALL=C grep -vxF -e "${pn:-#}")
    if [ -n "$pn" ] && [ -z "$sn" ] && [ "$(printf '%s\n' "$pn" | grep -c .)" -eq 1 ] && { [ -z "$nw" ] || [ "$nw" = "$(printf '%s' "$pn" | so_norm_text)" ]; }; then
      nw=$(printf '%s' "$pn" | so_norm_text); who="me and $pn"
    elif [ -z "$pn" ] && [ -n "$sn" ] && [ "$(printf '%s\n' "$sn" | grep -c .)" -eq 1 ] && printf ' %s ' "$nmsg" | grep -q ' we ' &&
         { [ -z "$nw" ] || [ "$nw" = "$(printf '%s' "$sn" | so_norm_text)" ]; }; then
      nw=$(printf '%s' "$sn" | so_norm_text); who=$sn
    fi
    [ -n "$nw" ] || who=me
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
      # no file touched: a folder of the project the person named as a place ("new examples",
      # "in test/", "examples/"), when there is exactly one (1.2 trial, try 1)
      [ "$s" = always ] && [ ! -s "$STASH/touched" ] && s=$(so_named_folder "$quote $rule")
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
    # The same rule again is a duplicate: nothing changes.
    oldrule=""; [ -f "$file" ] && [ "$(so_fm "$file" status)" = active ] && oldrule=$(so_rule_line "$file")
    if [ -n "$oldrule" ] && [ "$(printf '%s' "$oldrule" | so_norm_text)" = "$(printf '%s' "$srule" | so_norm_text)" ]; then
      so_log "- $when duplicate $id ($sline): the same rule again, nothing changed: $rule"; continue
    fi
    # Another lesson or an instruction line on the same subject: the model says whether this replaces it.
    ext=""; extline=""
    case "$replaces" in
      '') ov=$(so_overlap "$id" "$s" "$srule")
          if [ -n "$ov" ]; then
            so_log "- $when held ($sline): asked whether it replaces $(printf '%s\n' "$ov" | cut -f1 | paste -sd ',' - | sed 's/,/, /g'): $rule"
            echo "O"$'\037'"$(printf '%s\n' "$ov" | LC_ALL=C awk -F '\t' '{ printf "%s%s (\"%s\")", (NR > 1 ? "; " : ""), $1, $2 }')"$'\037'"$srule"
            continue
          fi ;;
      none|None|NONE|-) ;;
      *" line "[0-9]*)
          extfile=${replaces% line *}; extn=${replaces##* line }
          case "$extn" in *[!0-9]*) extn="" ;; esac
          if [ -n "$extn" ] && so_instruction_files | grep -qxF "$extfile"; then
            extline=$(sed -n "${extn}p" "$P/$extfile"); ext="$extfile line $extn"
          fi ;;
      *)  rf=""; for f in "$P/$SO_RULES/$replaces.md" "$P/$SO_LESSONS/$replaces.md"; do [ -f "$f" ] && rf=$f; done
          if [ -n "$rf" ] && [ "$(so_fm "$rf" status)" = active ] && [ "$rf" != "$file" ]; then
            # same kind of place: the new rule takes over the old file, so the subject keeps its lesson
            # same kind of place, or the person didn't say where: the new rule takes over the old
            # lesson, its file and its scope, so the subject keeps one lesson
            if [ -n "$inferred" ]; then
              file=$rf; id=$replaces; sline=$(so_fm "$rf" scope); paths=$(so_fm "$rf" paths); inferred=""
              case "$sline" in "folder "*) s="folder ${sline#folder }"; s=${s%/} ;; *) s=$sline ;; esac
            elif [ "${rf%/*}" = "$P/$dir" ]; then file=$rf; id=$replaces
            else sup=$(so_supersede "$rf" "$id") && so_log "- $when supersede $replaces by $id: kept as $sup"
            fi
          fi ;;
    esac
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
    old=""; sup=""
    if [ -f "$file" ] && [ "$(so_fm "$file" status)" = active ]; then
      old=$(so_body "$file"); sup=$(so_supersede "$file" "$id") || continue
    fi
    body=$rule; [ "$reason" = "not stated" ] || body="$body
Why: $reason"
    [ -n "$ext" ] && body="Replaces $ext: \"$(printf '%s' "$extline" | sed -E 's/^[[:space:]]*([-*+][[:space:]]+)?//')\"
$body"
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
      [ -n "$sup" ] && echo "supersedes: $sup"
      [ -n "$ext" ] && echo "supersedes: $ext"
      [ -n "$into" ] && echo "ends_into: $into"
      [ -n "$base" ] && echo "ends_base: $base"
      echo "status: active"
      echo ---
      echo
      printf '%s\n' "$body"
    } | so_put "lesson $id" "$file" || continue
    if [ -n "$ext" ]; then
      so_propose "$extfile" "$extn" replace "$extline" "$(printf '%s' "$extline" | sed -E 's/^([[:space:]]*([-*+][[:space:]]+)?).*/\1/')$srule"
      echo "P"$'\037'"$(LC_ALL=C awk -F '\t' -v f="$extfile" -v o="$(printf '%s' "$extline" | tr '\t' ' ')" '$2 == f && $4 == "replace" && $5 == o && $7 == "new" { n = $1 } END { print n }' "$P/.say-once/proposals.tsv")"$'\037'"$ext"$'\037'"$extline"
      so_log "- $when supersede $ext by $id: the line stays until the person accepts the proposed edit"
    fi
    if [ -n "$old" ]; then
      so_log "- $when supersede $id ($sline): $rule, old version kept as $sup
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
