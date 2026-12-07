# The instruction-file audit (docs/design.md, Instruction file audit). At session start say-once reads
# every CLAUDE.md and .claude/rules file of the project and proposes edits: a repeated line, two rule
# lines that may contradict, a command whose script is gone, a path that doesn't exist, a rule in a
# subfolder's CLAUDE.md about files outside it, a file grown long, and once say-once holds lessons, one
# pointer line in CLAUDE.md. It never edits on its own. Each finding is said once; nothing new, nothing
# said. The person accepts or rejects by number, in chat or with /say-once:tidy.
# Needs gate.sh, lesson.sh, expire.sh (so_scripts), adopt.sh (so_instruction_files), and $P from the hook.

SO_LONG_LINES=200
SO_LONG_RULES=25
SO_POINTER='Project memory: the say-once plugin keeps lessons in `.say-once/` and `.claude/rules/say-once/` (index: `.say-once/INDEX.md`). Nothing from there is copied here.'

# so_script_names: the package.json script names, space-separated, or "-" without a package.json.
so_script_names() {
  [ -f "$P/package.json" ] || { echo -; return; }
  printf ' %s \n' "$(so_scripts | cut -f1 | tr '\n' ' ')"
}

# so_audit_find FILES...: findings, one per line: file \t kind \t line \t old \t new \t note.
so_audit_find() {
  ( cd "$P" && LC_ALL=C awk -v scripts="$(so_script_names)" -v longl="$SO_LONG_LINES" -v longr="$SO_LONG_RULES" '
    function strip(s) { sub(/^[ \t]*(>[ \t]*)?([-*+][ \t]+|[0-9]+[.)][ \t]+)?/, "", s); return s }
    function norm(s) { s = tolower(strip(s)); gsub(/`/, "", s); gsub(/[^a-z0-9]+/, " ", s); gsub(/^ +| +$/, "", s); return s }
    function isrule(n) { return n ~ /^(always|never|don t|dont|do not|only|must|run|use|prefer|avoid|keep|make sure|no|please)( |$)/ }
    function neg(n) { return (" " n " ") ~ / (only|never|don t|dont|not|no|avoid|skip|too slow|too long) / }
    function content(n,   W, k, i, o, w) {
      k = split(n, W, " "); o = " "
      for (i = 1; i <= k; i++) { w = W[i]; if (length(w) > 3) sub(/s$/, "", w)
        if (length(w) < 2 || index(stop, " " w " ")) continue
        if (!index(o, " " w " ")) o = o w " " }
      return o
    }
    function shared(a, b,   W, k, i, c) { k = split(a, W, " "); c = 0; for (i = 1; i <= k; i++) if (W[i] != "" && index(b, " " W[i] " ")) c++; return c }
    function exists(p) { return system("test -e \"" p "\"") == 0 }
    function out(kind, line, old, new, note) { printf "%s\t%s\t%s\t%s\t%s\t%s\n", FILENAME, kind, line, old, new, note }
    BEGIN { stop = " the a an to in of for with before after when is are be it you your this that and or on from by at as each every all always never only run use don do not must dont no too here there we our file " }
    FNR == 1 {
      if (prev != "") endfile()
      prev = FILENAME; base = ""; fence = 0; rules = 0
      if (FILENAME ~ /\/CLAUDE\.md$/ && FILENAME !~ /^\.claude\//) { base = FILENAME; sub(/CLAUDE\.md$/, "", base) }
    }
    function endfile() { if (lines[prev] > longl || nrules[prev] > longr) printf "%s\tlong\t\t\t\t%s has %d lines and %d rule lines; long files bury rules. Consider moving rules for one folder into that folder (a CLAUDE.md there, or .claude/rules with paths:).\n", prev, prev, lines[prev], nrules[prev] }
    {
      lines[FILENAME] = FNR; raw = $0; gsub(/\t/, " ", raw); gsub(/\r$/, "", raw)
      if (raw ~ /^[ \t]*```/) { fence = !fence; next }
      if (fence || raw ~ /^[ \t]*#/ || raw ~ /^[ \t]*$/) next
      n = norm(raw); if (n == "") next
      r = isrule(n); if (r) nrules[FILENAME]++
      # repeated line
      if (split(n, T, " ") >= 4) {
        if (n in seen) { out("duplicate", FNR, raw, "", "repeats " seen[n]); next }
        seen[n] = FILENAME " line " FNR
      }
      # two rule lines that may contradict: same subject, opposite direction
      if (r) {
        c = content(n)
        # one proposal for the pair: the person keeps one line, only the other goes
        for (j = 1; j <= nr; j++) if (CF[j] == FILENAME && shared(c, CW[j]) >= 2 && neg(n) != neg(CN[j]))
          out("contradict", CL[j], CT[j], raw, "may contradict line " FNR)
        nr++; CW[nr] = c; CN[nr] = n; CL[nr] = FNR; CT[nr] = raw; CF[nr] = FILENAME
      }
      # a script that package.json does not have
      if (scripts != "-") {
        s = raw
        while (match(s, /(npm|pnpm|yarn) run(-script)? [A-Za-z0-9:_.-]+|npm (test|start)/)) {
          m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
          k = split(m, W, " "); sc = (W[2] == "test" || W[2] == "start") ? W[2] : W[k]
          if (index(scripts, " " sc " ")) continue
          sug = ""; a = sc; gsub(/[-:_.]/, "", a); ns = split(scripts, S, " ")
          for (i = 1; i <= ns; i++) { b = S[i]; gsub(/[-:_.]/, "", b); if (S[i] != "" && b == a) sug = S[i] }
          new = ""; if (sug != "") { new = raw; sub(sc, sug, new) }
          out("dead", FNR, raw, new, "`" m "`: package.json has no script " sc (sug != "" ? ", but has " sug : ""))
        }
      }
      # paths in backticks that do not exist, and rules about files outside their folder
      s = raw
      while (match(s, /`[^`]+`/)) {
        t = substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, RSTART + RLENGTH)
        if (t !~ /^[A-Za-z0-9._\/-]+$/ || t ~ /^(-|https?)/ || t ~ /\.\./) continue
        if (t !~ /\// && t !~ /\.[A-Za-z]{1,5}$/) continue
        sub(/^\.\//, "", t)
        inb = exists(base t); inr = exists(t)
        if (!inb && !inr) { out("deadpath", FNR, raw, "", "`" t "` does not exist"); continue }
        if (base != "" && !inb && inr && index(t, base) != 1) out("misplaced", FNR, raw, "CLAUDE.md", "in " FILENAME " but names `" t "`, outside " base "; move it to CLAUDE.md")
      }
    }
    END { if (prev != "") endfile() }' "$@" )
}

# so_audit: proposes what it finds, and prints one briefing line for each proposal new this session.
so_audit() {
  local files f kind line old new note n pf="$P/.say-once/proposals.tsv"
  files=$(so_instruction_files)
  {
    [ -n "$files" ] && so_audit_find $files
    # the pointer line: once say-once holds something to point at, and CLAUDE.md doesn't point there yet
    if [ -n "$(so_all_lessons)" ] && ! grep -qF '.say-once/' "$P/CLAUDE.md" 2>/dev/null; then
      printf 'CLAUDE.md\tpointer\t\t\t%s\tone line in CLAUDE.md that says where the memory lives; nothing copied in\n' "$SO_POINTER"
    fi
  } | tr '\t' '\037' | while IFS=$'\037' read -r f kind line old new note; do
    [ -n "$kind" ] || continue
    so_propose "$f" "$line" "$kind" "$old" "$new" "$note" || continue
    n=$(LC_ALL=C awk -F '\t' 'END { print $1 }' "$pf")
    so_log "- $(date +%Y-%m-%d) propose #$n $kind $f${line:+ line $line}: $note"
    so_proposal_words "$n"
  done
}

# so_proposal_words N: the proposal in one line, for the briefing and the list.
so_proposal_words() {
  LC_ALL=C awk -F '\t' -v n="$1" '$1 == n {
    w = $2 ($3 != "" ? " line " $3 : "")
    if ($4 == "duplicate")  a = "remove " w ": \"" $5 "\" (" $9 ")"
    else if ($4 == "contradict") { m = $9; sub(/.*line /, "", m); a = $2 " lines " $3 " and " m " may contradict: \"" $5 "\" vs \"" $6 "\". Both stay until the person says which one to keep; only the other is removed" }
    else if ($4 == "dead")  a = ($6 != "" ? "change " w " to \"" $6 "\"" : "remove " w ": \"" $5 "\"") " (" $9 ")"
    else if ($4 == "deadpath") a = "remove " w ": \"" $5 "\" (" $9 ")"
    else if ($4 == "misplaced") a = "move " w " to " $6 ": \"" $5 "\" (" $9 ")"
    else if ($4 == "replace") a = "change " w " from \"" $5 "\" to \"" $6 "\" (the person corrected it)"
    else if ($4 == "pointer") a = "add to " $2 ": \"" $6 "\""
    else if ($4 == "long")  a = "note only: " $9
    else if ($4 == "retire") a = "retire the lesson in " $2 ": \"" $5 "\" (" $9 ")"
    else a = $4 " " w
    printf "- #%s %s\n", $1, a }' "$P/.say-once/proposals.tsv"
}

# so_tidy_list: the open proposals.
so_tidy_list() {
  local n
  [ -f "$P/.say-once/proposals.tsv" ] || { echo "say-once has no proposals."; return 0; }
  n=$(LC_ALL=C awk -F '\t' '$7 == "new" { print $1 }' "$P/.say-once/proposals.tsv")
  [ -n "$n" ] || { echo "say-once has no open proposals."; return 0; }
  echo "Open say-once proposals (apply or reject by number):"
  for n in $n; do so_proposal_words "$n"; done
}

# so_proposal_set N STATUS: the row's status.
so_proposal_set() {
  local f="$P/.say-once/proposals.tsv" text
  text=$(LC_ALL=C awk -F '\t' -v OFS='\t' -v n="$1" -v s="$2" '$1 == n { $7 = s } { print }' "$f")
  printf '%s\n' "$text" | so_put proposals "$f"
}

# so_file_write REL < TEXT: an instruction file the person asked to change. Refused, untouched, when
# the scrubber would change the text: the gate never writes a person's file other than as they had it.
so_file_write() {
  local text
  text=$(cat)
  if [ "$(printf '%s\n' "$text" | so_scrub "$P")" != "$text" ]; then
    so_health "$1: not changed, the file holds something that looks like a secret"; return 1
  fi
  printf '%s\n' "$text" | so_put "instruction file $1" "$P/$1"
}

# so_tidy_do apply|reject N [KEEP]: does it, and prints what happened in one line. KEEP is the line
# number of a contradiction to keep; the other line is removed.
so_tidy_do() {
  local act=$1 n=$2 keep=${3:-} row f line kind old new note status at id dest text other
  local pf="$P/.say-once/proposals.tsv"
  case "$n" in ''|*[!0-9]*) echo "say-once: no proposal number given."; return 1 ;; esac
  row=$(LC_ALL=C awk -F '\t' -v n="$n" '$1 == n' "$pf" 2>/dev/null)
  [ -n "$row" ] || { echo "say-once: there is no proposal #$n."; return 1; }
  IFS=$'\037' read -r _ f line kind old new status _ note <<< "$(printf '%s' "$row" | tr '\t' '\037')"
  [ "$status" = new ] || { echo "say-once: #$n is already $status."; return 1; }
  if [ "$act" = reject ]; then
    so_proposal_set "$n" rejected && so_log "- $(date +%Y-%m-%d) reject #$n $kind $f${line:+ line $line}"
    echo "say-once: #$n rejected; it won't be proposed again."; return 0
  fi
  case "$kind" in
    long) so_proposal_set "$n" applied; echo "say-once: #$n noted."; return 0 ;;
    retire)
      [ -f "$P/$f" ] || { so_proposal_set "$n" stale; echo "say-once: #$n: the lesson is no longer there."; return 1; }
      id=$(basename "$f" .md); dest="$P/.say-once/retired/$id.md"
      so_put "lesson $id" "$dest" < "$P/$f" && so_fm_set "$dest" status retired retired "$(date +%Y-%m-%d), accepted by the person" && rm -f "$P/$f" || return 1
      so_write_index
      so_proposal_set "$n" applied; so_log "- $(date +%Y-%m-%d) apply #$n retire $id: kept as retired/$id.md"
      echo "say-once: #$n done, retired $id; its file and history stay in .say-once/retired/."; return 0 ;;
    pointer)
      text=$( { [ -f "$P/$f" ] && cat "$P/$f" && echo; printf '%s\n' "$new"; } )
      printf '%s\n' "$text" | so_file_write "$f" || { echo "say-once: #$n not applied (see .say-once/health.md)."; return 1; }
      so_proposal_set "$n" applied; so_log "- $(date +%Y-%m-%d) apply #$n pointer $f"
      echo "say-once: #$n done, added one pointer line to $f."; return 0 ;;
  esac
  if [ "$kind" = contradict ]; then
    other=${note##*line }
    case "$keep" in
      "$line") line=$other; old=$new ;;
      "$other") ;;
      *) echo "say-once: #$n needs which line to keep: $f line $line (\"$old\") or line $other (\"$new\"). Nothing was removed."; return 1 ;;
    esac
    new=""
  fi
  # the line, found where it was or, after other edits, by its text when that is unique
  at=$(LC_ALL=C awk -v l="$line" -v o="$old" '{ gsub(/\r$/, ""); t = $0; gsub(/\t/, " ", t) } NR == l + 0 && t == o { print NR; f = 1; exit } t == o { c++; m = NR } END { if (!f && c == 1) print m }' "$P/$f" 2>/dev/null)
  if [ -z "$at" ]; then so_proposal_set "$n" stale; echo "say-once: #$n not applied: that line changed or moved since; nothing was edited."; return 1; fi
  text=$(LC_ALL=C awk -v a="$at" -v nw="$new" -v k="$kind" 'NR == a { if (k == "misplaced" || nw == "") next; print nw; next } { print }' "$P/$f")
  printf '%s\n' "$text" | so_file_write "$f" || { echo "say-once: #$n not applied (see .say-once/health.md)."; return 1; }
  if [ "$kind" = misplaced ]; then
    text=$( { [ -f "$P/$new" ] && cat "$P/$new"; printf '%s\n' "$old"; } )
    printf '%s\n' "$text" | so_file_write "$new" || return 1
    so_proposal_set "$n" applied; so_log "- $(date +%Y-%m-%d) apply #$n misplaced $f line $at to $new: $old"
    echo "say-once: #$n done, moved \"$old\" from $f to $new."; return 0
  fi
  so_proposal_set "$n" applied
  so_log "- $(date +%Y-%m-%d) apply #$n $kind $f line $at: $old${new:+ -> $new}"
  if [ -n "$new" ]; then echo "say-once: #$n done, changed $f line $at to \"$new\"."
  else echo "say-once: #$n done, removed $f line $at: \"$old\"."; fi
}

# so_tidy_chat MESSAGE: <say-once-tidy>apply|reject N [keep L] ...</say-once-tidy> in the model's reply,
# done only when the person's last message says so: it names the number, or it is a plain yes or no
# ("yes", "apply all"), which covers every number the model lists. A contradiction also needs the
# person's choice of the line to keep: a plain yes is not one. Prints what to tell the person.
so_tidy_chat() {
  local req act w n k last assent yes no choice kind items
  last=" $(tail -n 1 "$STASH/prompts" 2>/dev/null) "
  yes=""; printf '%s' "$last" | grep -qE ' (yes|yeah|yep|ok|okay|sure|accept|apply|do it|go ahead|all|both|fine) ' && yes=1
  no=""; printf '%s' "$last" | grep -qE ' (no|nope|reject|skip|none|leave it|keep them) ' && no=1
  choice=""; printf '%s' "$last" | grep -qE ' (keep|first|second|former|latter|one|line|[0-9]+) ' && choice=1
  printf '%s\n' "$1" | LC_ALL=C sed -n 's/.*<say-once-tidy>\(.*\)<\/say-once-tidy>.*/\1/p' | while IFS= read -r req; do
    act=$(printf '%s' "$req" | awk '{ print tolower($1) }')
    case "$act" in apply) assent=$yes ;; reject) assent=$no ;; *) continue ;; esac
    [ "$act" = apply ] && [ -n "$no" ] && assent=""
    # N, or N:L for "N keep L"
    items=$(printf '%s' "$req" | tr 'A-Z,#' 'a-z  ' | awk '{ for (i = 2; i <= NF; i++) { if ($i == "keep" && i < NF) { o = o ":" $(i + 1); i++ } else if ($i ~ /^[0-9]+$/) o = o " " $i } print o }')
    for w in $items; do
      n=${w%%:*}; k=""; case "$w" in *:*) k=${w#*:} ;; esac
      kind=$(LC_ALL=C awk -F '\t' -v n="$n" '$1 == n { print $4 }' "$P/.say-once/proposals.tsv" 2>/dev/null)
      # naming which line to keep is itself the answer to a contradiction
      if ! printf '%s' "$last" | grep -qE " $n " && [ -z "$assent" ] && ! { [ "$kind" = contradict ] && [ -n "$choice" ]; }; then
        echo "say-once did not $act #$n: the person's last message doesn't say so. Ask them."; continue
      fi
      if [ "$act" = apply ] && [ "$kind" = contradict ] && [ -z "$choice" ]; then
        echo "say-once did not apply #$n: it is a contradiction, and the person hasn't said which line to keep. Ask them which one."; continue
      fi
      so_tidy_do "$act" "$n" "$k"
    done
  done
}
