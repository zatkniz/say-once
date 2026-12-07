# The project's own instruction files (docs/design.md, Adoption). At session start say-once reads
# them and takes in the rules that clearly forbid a command or protect a path, as lessons in
# .say-once/lessons/ with "source: <file> line N". It never writes to those files: Claude Code still
# loads them as they are, and say-once only counts and enforces their clear rules.
# Clear means: a prohibition (never, don't, do not, must not), a verb (run/use/execute for a command;
# edit/modify/change/touch/delete for a path), a target (a command in backticks, or a short bare one
# starting with a known tool; a path that exists), and nothing after it but a reason set off by
# , ; : or a dash. "in a pull request", "unless asked", a vague line: left as it is.
# Needs gate.sh, scope.sh, lesson.sh and enforce.sh, and $P from the hook.

# so_instruction_files: the project's instruction files, relative to it, in a fixed order.
so_instruction_files() {
  local f
  for f in CLAUDE.md .claude/CLAUDE.md CLAUDE.local.md; do [ -f "$P/$f" ] && echo "$f"; done
  find "$P" -mindepth 2 -maxdepth 5 -name CLAUDE.md -not -path '*/node_modules/*' -not -path '*/.git/*' \
    -not -path "$P/.claude/*" 2>/dev/null | sed "s#^$P/##" | LC_ALL=C sort
  [ -d "$P/.claude/rules" ] && find "$P/.claude/rules" -name '*.md' -not -path "$P/$SO_RULES/*" 2>/dev/null |
    sed "s#^$P/##" | LC_ALL=C sort
}

# so_rule_lines < FILE: one record per clear rule: line \037 kind \037 target \037 level \037 reason \037 the line.
so_rule_lines() {
  LC_ALL=C awk '
    BEGIN {
      q = sprintf("%c%c%c", 226, 128, 153); FS = "\n"
      tools = " npm npx yarn pnpm bun deno node git make docker rm cargo go pip python composer php kubectl terraform gh glab "
      stop = " a an the this that these any anything from in on at to for with without when unless if before after while during except until or and "
      # where, not when: these restate the project and never make a line conditional
      place = "[ \t]+((from|in|inside|within) (this|the) (repo|repository|project|codebase)|here)"
    }
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    # cut the first n characters off both t (as written) and l (lowercase)
    function cut(n) { t = substr(t, n + 1); l = substr(l, n + 1) }
    {
      raw = $0; t = raw; gsub(q, "\047", t); gsub(/\r$/, "", t)
      sub(/^[ \t]*(>[ \t]*)?([-*+][ \t]+|[0-9]+[.)][ \t]+)?/, "", t)
      l = tolower(t)
      level = (l ~ /absolute|under no circumstances/) ? "block" : "warn"
      if (match(l, /^(\*\*)?(absolute rule|absolute|important|rule)(\*\*)?[ \t]*:[ \t]*/)) cut(RLENGTH)
      if (!match(l, /^(never|don\047t|do not|must not|you must not|you must never)[ \t]+/)) next
      cut(RLENGTH)
      if (match(l, /^(run|use|execute|call|invoke)[ \t]+/)) kind = "command"
      else if (match(l, /^(edit|modify|change|touch|delete|remove|overwrite|write to)[ \t]+/)) kind = "path"
      else next
      cut(RLENGTH)
      if (substr(t, 1, 1) == "`") {
        e = index(substr(t, 2), "`"); if (e < 2) next
        target = substr(t, 2, e - 1); rest = substr(t, e + 2)
      } else {
        e = match(t, /[,;:]|[ \t]+(-|--|\342\200\224|\342\200\223)[ \t]/)
        if (e) { target = substr(t, 1, e - 1); rest = substr(t, e) } else { target = t; rest = "" }
        target = trim(target); sub(/\.$/, "", target)
        if (match(tolower(target), place "$")) target = substr(target, 1, RSTART - 1)
        n = split(tolower(target), W, /[ \t]+/)
        if (kind == "command") {
          if (n > 4 || index(tools, " " W[1] " ") == 0) next
          for (i = 1; i <= n; i++) if (index(stop, " " W[i] " ") || W[i] !~ /^[a-z0-9.\/@=:-]+$/) next
        } else if (n != 1 || target !~ /[.\/]/) next
      }
      target = trim(target); if (target == "" || target ~ /\t/) next
      # a place phrase right after a backticked command: dropped when a separator or the end follows
      if (match(tolower(rest), "^" place) && substr(rest, RLENGTH + 1) ~ /^([ \t]*[.,;:]|[ \t]+-|[ \t]*$)/) rest = substr(rest, RLENGTH + 1)
      rest = trim(rest); sub(/\.$/, "", rest)
      reason = ""
      if (rest != "") {
        if (!match(rest, /^([,;:]|-|--|\342\200\224|\342\200\223)[ \t]*/)) next
        reason = trim(substr(rest, RLENGTH + 1))
        w = tolower(reason); sub(/[ \t].*/, "", w)
        if (reason == "" || index(stop, " " w " ") && w !~ /^(the|this|it|a|an)$/) next
        if (w ~ /^(when|unless|if|before|after|while|during|except|until|in|on|only)$/) next
      }
      printf "%d\037%s\037%s\037%s\037%s\037%s\n", NR, kind, target, level, reason, raw
    }'
}

# so_adopt: takes the clear rules in, when the instruction files changed since the last run. Prints
# one line for the briefing when it did.
so_adopt() {
  local files hash old seen n f rec line kind target level reason raw base s id lf src now
  files=$(so_instruction_files)
  hash=h$(for f in $files; do printf '%s\n' "$f"; cat "$P/$f"; done | cksum | tr ' ' '-')
  old=$(LC_ALL=C awk -F '\t' '$1 == "#instructions" { print $2; exit }' "$P/$SO_STATE" 2>/dev/null)
  [ "$hash" = "$old" ] && return 0
  [ -z "$files" ] && [ -z "$old" ] && return 0
  seen=" "; n=0; now=$(date +%Y-%m-%d)
  for f in $files; do
    base=""; case "$f" in */CLAUDE.md) case "$f" in .claude/*) ;; *) base="${f%/CLAUDE.md}/" ;; esac ;; esac
    while IFS=$'\037' read -r line kind target level reason raw; do
      [ -n "$kind" ] || continue
      if [ "$kind" = path ]; then
        s=$(so_norm_scope "path $base${target#./}")
        [ "$s" != unsaid ] && [ -e "$P/${s#path }" ] || continue
        id="path-$(so_slug "${s#path }")"
      else
        s=$(so_norm_scope "command $target"); [ "$s" != unsaid ] || continue
        id="command-$(so_slug "${s#command }")"
      fi
      case "$seen" in *" $id "*) continue ;; esac
      seen="$seen$id "
      lf="$P/$SO_LESSONS/$id.md"; src="$f line $line"
      # a line the person corrected stays in the file until they accept the edit: not taken in again
      grep -qx "supersedes: $src" "$P/$SO_RULES"/*.md "$P/$SO_LESSONS"/*.md 2>/dev/null && continue
      if [ -f "$lf" ]; then
        [ "$(so_fm "$lf" source)" = chat ] && continue
        n=$((n + 1))
        [ "$(so_fm "$lf" status)" = active ] || so_log "- $now adopt $id ($s) from $src, again: $raw"
        so_fm_set "$lf" source "$src" quote "$raw" reason "${reason:-not stated}" status active
        continue
      fi
      n=$((n + 1))
      { echo ---
        echo "id: $id"; echo "scope: $s"; echo "level: $level"; echo "who: pre-existing"; echo "when: $now"
        echo "quote: $raw"; echo "reason: ${reason:-not stated}"; echo "source: $src"
        echo "refs: ${s#* }"; echo "ends: never"; echo "status: active"
        echo ---; echo
        printf '%s\n' "$(printf '%s' "$raw" | sed -E 's/^[[:space:]]*(>[[:space:]]*)?([-*+][[:space:]]+|[0-9]+[.)][[:space:]]+)?//')"
      } | so_put "lesson $id" "$lf" || continue
      so_log "- $now adopt $id ($s) from $src: $raw"
    done <<EOF
$(so_rule_lines < "$P/$f")
EOF
  done
  # a rule whose line is gone ends; its lesson and count stay for the record
  for lf in "$P/$SO_LESSONS"/*.md; do
    [ -f "$lf" ] && [ "$(so_fm "$lf" who)" = pre-existing ] && [ "$(so_fm "$lf" status)" = active ] || continue
    id=$(basename "$lf" .md)
    case "$seen" in *" $id "*) continue ;; esac
    so_fm_set "$lf" status ended
    so_log "- $now end $id: its line is gone from $(so_fm "$lf" source | sed 's/ line [0-9]*$//')"
  done
  so_state_set "#instructions" "$hash"
  so_write_index
  [ "$n" -gt 0 ] && echo "say-once took in $n rules from this project's instruction files: the ones that clearly forbid a command or protect a path. Those files stay as they are; say-once counts and enforces those rules."
  return 0
}
