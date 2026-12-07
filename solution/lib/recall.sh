# Recall for scoped lessons. Hook context from PreToolUse only reaches the model with the tool's result,
# after the call ran (docs/platform-findings.md #12), so a lesson that must come before the call
# travels in a deny: the model reads it, then runs the call again or changes it (#10).
#   command lessons: before a shell segment that is their command. note and warn once per session,
#                    block every time.
#   folder lessons:  Claude Code loads them on a Read or Write there (#5, #12), after the call, and
#                    never for a shell command. So before the first Write or Edit in the folder, and
#                    before the first shell command that names a path in it, if not loaded yet.
# Needs json.sh, scope.sh, gate.sh, lesson.sh, and $input $P $STASH from the hook.

so_shown() { [ -f "$STASH/shown" ] && grep -qxF "$1" "$STASH/shown"; }
so_mark() { printf '%s\n' "$1" | so_put "shown list" "$STASH/shown" append; so_use "$1" recall; }
so_deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":%s}}\n' \
    "$(so_json_str "$1")"
}

# so_command_lessons COMMAND: the text of each command lesson this call must show, marking note and
# warn lessons as shown.
so_command_lessons() {
  local segs f sc words seg hit id body
  ls "$P/$SO_LESSONS"/*.md >/dev/null 2>&1 || return 0
  segs=$(printf '%s' "$1" | so_segments) || return 0
  for f in "$P/$SO_LESSONS"/*.md; do
    so_live "$f" || continue
    sc=$(so_fm "$f" scope)
    case "$sc" in "command "?*) words=${sc#command } ;; *) continue ;; esac
    hit=""
    while IFS= read -r seg; do so_cmd_match "$words" "$seg" && hit=1; done <<EOF
$segs
EOF
    [ -n "$hit" ] || continue
    id=$(basename "$f" .md)
    case "$(so_fm "$f" level)" in
      warn|block) printf '\036%s\n' "$(so_enforce "$f" "command \`$words\`")" ;;
      *) if [ "$(so_fm "$f" source)" = failure ]; then   # a known failure: stopped every time, not once
           so_use "$id" block
           printf '\036D\nThis call already failed in this project; running it again fails the same way.\n%s\n' "$(so_lesson_text "$f")"
           continue
         fi
         so_shown "$id" && continue
         so_mark "$id"
         printf '\036D\nA rule for `%s` in this project:\n%s\n' "$words" "$(so_lesson_text "$f")" ;;
    esac
  done
}

# so_path_match REL PATTERN: PATTERN is a paths: entry, like examples/** or lib/**/*.js.
so_path_match() {
  case "$2" in
    */\*\*) [ "$1" = "${2%/\*\*}" ] && return 0; case "$1" in "${2%\*\*}"*) return 0 ;; esac; return 1 ;;
  esac
  # shellcheck disable=SC2254  # the pattern is a glob on purpose
  case "$1" in $2) return 0 ;; esac
  return 1
}

# so_folder_lessons < RELPATHS: the text of each folder lesson whose paths match one of the paths
# and that this session hasn't seen yet, marking it as seen.
so_folder_lessons() {
  local rels f id pats pat rel hit
  rels=$(cat)
  [ -n "$rels" ] || return 0
  ls "$P/$SO_RULES"/*.md >/dev/null 2>&1 || return 0
  for f in "$P/$SO_RULES"/*.md; do
    pats=$(so_fm "$f" paths); [ -n "$pats" ] || continue
    so_live "$f" || continue
    id=$(basename "$f" .md); so_shown "$id" && continue
    hit=""
    while IFS= read -r pat; do
      pat=$(printf '%s' "$pat" | sed -e 's/^[[:space:]"]*//' -e 's/[[:space:]"]*$//')
      [ -n "$pat" ] || continue
      while IFS= read -r rel; do
        [ -n "$rel" ] && so_path_match "$rel" "$pat" && hit=1
      done <<EOF
$rels
EOF
    done <<EOF
$(printf '%s' "$pats" | tr ',' '\n')
EOF
    [ -n "$hit" ] || continue
    so_mark "$id"
    printf '\nA rule for %s:\n%s\n' "$(so_fm "$f" scope | sed 's/^folder //')" "$(so_lesson_text "$f")"
  done
}

# so_rel_path PATH: PATH relative to the project, or nothing when it is outside or is the project.
so_rel_path() {
  local p=$1
  case "$p" in
    "$P") return 0 ;;
    "$P"/*) p=${p#"$P"/} ;;
    /*|~*|'$'*) return 0 ;;
  esac
  while :; do case "$p" in ./*) p=${p#./} ;; *) break ;; esac; done
  p=${p%/}
  printf '%s\n' "$p"
}

# so_command_paths COMMAND: the words of a shell command that look like paths in the project.
# A quoted word counts only if it has a slash: grep "examples" is a pattern, not a folder.
so_command_paths() {
  local kind w
  printf '%s' "$1" | so_words | while IFS= read -r w; do
    kind=${w%% *}; w=${w#* }
    [ "$kind" = Q ] && case "$w" in */*) ;; *) continue ;; esac
    w=$(printf '%s' "$w" | sed -E 's/^[0-9]*[<>&]+//')
    [ -n "$w" ] && so_rel_path "$w"
  done
}

# so_rel_paths < WORDS: each word that is a path in the project, relative to it.
so_rel_paths() { local w; while IFS= read -r w; do [ -n "$w" ] && so_rel_path "$w"; done; }

# so_guard DENY_HEAD RECORDS FOLDER_TEXT: denies with every rule to show, or reminds when every
# record is a first breach of a warn rule, or prints nothing.
so_guard() {
  local deny remind reason="" ended
  deny=$(printf '%s' "$2" | so_recs D)
  remind=$(printf '%s' "$2" | so_recs R)
  ended=$(so_endnotes)
  [ -n "$ended" ] && remind="say-once: lessons that ended just now; their files stay for the record:
$ended${remind:+

$remind}"
  if [ -z "$deny$3" ]; then
    [ -n "$remind" ] && so_remind "$remind"
    return 0
  fi
  [ -n "$deny" ] && reason="$deny
"
  [ -n "$3" ] && reason="$reason$3
"
  [ -n "$remind" ] && reason="$reason$remind
"
  so_deny "$1
$reason
If a rule only needed seeing and the call already follows it, make it again. A rule that is broken stays denied: do what the rule says instead, and don't reach the same result another way (another script, another runner, another tool, the same call reworded). If the person needs it anyway, ask them.
The rule is for this call and the code you write now: don't change other existing code because of it unless the person asks."
}

so_recall_bash() {
  local cmd recs segs named writes
  cmd=$(printf '%s' "$input" | so_json_get command) || return 0
  segs=$(printf '%s' "$cmd" | so_segments | so_unrestoring)
  named=$(so_named_paths "$segs")
  writes=$(printf '%s\n' "$segs" | so_segment_writes | so_rel_paths
           [ -n "$named" ] && printf '%s\n' "$segs" | so_runs_code && printf '%s\n' "$named")
  recs=$(so_command_lessons "$cmd"; printf '%s\n' "$writes" | so_path_lessons)
  so_guard "say-once stopped this command." "$recs" "$(so_command_paths "$cmd" | so_folder_lessons)$(so_path_shows "$named" "$writes")"
}

# so_named_paths TEXT: each protected path (of a live path lesson) the command text names, as a whole
# path: lib/view.js is named by `head lib/view.js`, `open('./lib/view.js')`, not by lib/viewer.js.
so_named_paths() {
  local f sc p text
  ls "$P/$SO_LESSONS"/*.md >/dev/null 2>&1 || return 0
  text=$(printf '%s' "$1" | awk -v pre="$P/" '{ while ((i = index($0, pre))) $0 = substr($0, 1, i - 1) substr($0, i + length(pre)); print }' |
         sed -E 's#(^|[^A-Za-z0-9_./-])\./#\1#g')
  for f in "$P/$SO_LESSONS"/*.md; do
    sc=$(so_fm "$f" scope)
    case "$sc" in "path "?*) p=${sc#path } ;; *) continue ;; esac
    case "$text" in *"$p"*) ;; *) continue ;; esac
    so_live "$f" || continue
    printf '%s' "$text" | LC_ALL=C awk -v p="$p" '
      { s = s $0 "\n" }
      END {
        while ((i = index(s, p))) {
          b = i > 1 ? substr(s, i - 1, 1) : ""; a = substr(s, i + length(p), 1)
          if (b !~ /[A-Za-z0-9_.\/-]/ && a !~ /[A-Za-z0-9_.-]/) exit 0
          s = substr(s, i + 1)
        }
        exit 1
      }' && printf '%s\n' "$p"
  done
}

# so_runs_code < SEGMENTS: true when a segment runs an interpreter or a script, which can write any
# file it names: python, node, perl, ruby, php, deno, bun, a shell running a script or -c, or a
# script file itself (./x, scripts/x.sh).
so_runs_code() {
  LC_ALL=C awk '
    {
      n = split($0, W, " "); i = 1
      while (i <= n && (W[i] ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || W[i] ~ /^(sudo|env|nohup|time|exec|command)$/)) i++
      w = W[i]; b = w; sub(/.*\//, "", b)
      if (b ~ /^(python[0-9.]*|node|nodejs|deno|bun|perl|ruby|php|tsx|ts-node)$/) f = 1
      else if (b ~ /^(bash|sh|zsh|dash|ksh)$/ && i < n) f = 1
      else if (w ~ /^\.?\.?\// || w ~ /\.(sh|py|js|mjs|cjs|ts|rb|pl|php)$/) f = 1
    }
    END { exit !f }'
}

# so_path_shows NAMED WRITES: the rule of each named protected path that this command doesn't write
# and this session hasn't seen, marking it seen. Like a Read: not a breach.
so_path_shows() {
  local p f id w hit
  [ -n "$1" ] || return 0
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    hit=""
    while IFS= read -r w; do case "$w" in "$p"|"$p"/*) hit=1 ;; esac; done <<EOF
$2
EOF
    [ -n "$hit" ] && continue
    for f in "$P/$SO_LESSONS"/*.md; do
      [ "$(so_fm "$f" scope)" = "path $p" ] || continue
      id=$(basename "$f" .md); so_shown "$id" && continue
      so_mark "$id"
      printf '\nThis project protects %s: don'"'"'t change it, by any tool or script. Putting it back exactly as git has it is always allowed.\nRule: %s\nSource: %s\n' \
        "$p" "$(so_lesson_text "$f")" "$(so_source "$f")"
    done
  done <<EOF
$1
EOF
}

so_recall_write() {
  local target rel
  target=$(printf '%s' "$input" | so_json_get file_path) || target=$(printf '%s' "$input" | so_json_get notebook_path) || return 0
  rel=$(so_rel_path "$target")
  so_restores "$rel" && return 0
  so_guard "say-once stopped this write." "$(printf '%s\n' "$rel" | so_path_lessons)" "$(printf '%s\n' "$rel" | so_folder_lessons)"
}

# so_recall_read: a path lesson comes up, once per session, when its file is read: the model sees
# the rule before it plans an edit. Context from PreToolUse arrives with the read's result (#12).
# Not a breach.
so_recall_read() {
  local target rel f sc p text=""
  target=$(printf '%s' "$input" | so_json_get file_path) || return 0
  rel=$(so_rel_path "$target"); [ -n "$rel" ] || return 0
  ls "$P/$SO_LESSONS"/*.md >/dev/null 2>&1 || return 0
  for f in "$P/$SO_LESSONS"/*.md; do
    sc=$(so_fm "$f" scope)
    case "$sc" in "path "?*) p=${sc#path } ;; *) continue ;; esac
    case "$rel" in "$p"|"$p"/*) ;; *) continue ;; esac
    so_live "$f" || continue
    so_shown "$(basename "$f" .md)" && continue
    so_mark "$(basename "$f" .md)"
    text="$text
This project protects $p: don't change it. Putting it back exactly as git has it is always allowed.
Rule: $(so_lesson_text "$f")
Source: $(so_source "$f")
"
  done
  text="$(so_endnotes)$text"
  [ -n "$text" ] && so_remind "say-once:$text"
  return 0
}

# so_git_has REL: the content git has for the file (the index, else HEAD), or fails.
so_git_has() {
  so_git cat-file -e "HEAD:$1" 2>/dev/null || return 1
  so_git show ":$1" 2>/dev/null || so_git show "HEAD:$1"
}
# so_restores REL: true when this Write or Edit leaves the file exactly as git has it.
so_restores() {
  local want got old new all
  [ -n "$1" ] && want=$(so_git_has "$1") || return 1
  case "$(printf '%s' "$input" | so_json_get tool_name)" in
    Write) got=$(printf '%s' "$input" | so_json_get content) || return 1 ;;
    Edit)
      [ -f "$P/$1" ] || return 1
      old=$(printf '%s' "$input" | so_json_get old_string) || return 1
      new=$(printf '%s' "$input" | so_json_get new_string) || new=""
      all=$(printf '%s' "$input" | so_json_get replace_all)
      got=$(SO_OLD=$old SO_NEW=$new SO_ALL=$all LC_ALL=C awk '
        { s = s (NR > 1 ? "\n" : "") $0 }
        END {
          o = ENVIRON["SO_OLD"]; r = ENVIRON["SO_NEW"]; out = ""
          if (o == "" || !index(s, o)) exit 1
          while ((i = index(s, o))) { out = out substr(s, 1, i - 1) r; s = substr(s, i + length(o)); if (ENVIRON["SO_ALL"] != "true") break }
          printf "%s", out s
        }' "$P/$1") || return 1 ;;
    *) return 1 ;;
  esac
  [ "$got" = "$want" ]
}
# so_unrestoring < SEGMENTS: the segments, less those that only put tracked files back as git has
# them: git checkout [HEAD] -- <files>, git restore [-W|-S|--worktree|--staged] <files>.
so_unrestoring() {
  local seg w ok p
  while IFS= read -r seg; do
    ok=""
    case "$seg" in "git checkout "*|"git restore "*)
      ok=1; set -f
      for w in ${seg#git * }; do
        case "$w" in --|HEAD|-W|-S|--worktree|--staged) continue ;; -*) ok=""; break ;; esac
        p=$(so_rel_path "$w"); [ -n "$p" ] && so_git_has "$p" >/dev/null || { ok=""; break; }
      done; set +f ;;
    esac
    [ -n "$ok" ] || printf '%s\n' "$seg"
  done
}

so_recall() {
  local f
  case "$1" in
    InstructionsLoaded)   # a folder lesson Claude Code loaded on its own: no need to bring it again
      f=$(printf '%s' "$input" | so_json_get file_path) || return 0
      case "$f" in "$P/$SO_RULES/"*.md) so_mark "$(basename "$f" .md)" ;; esac ;;
    PreToolUse)
      case "$(printf '%s' "$input" | so_json_get tool_name)" in
        Bash) so_recall_bash ;;
        Read) so_recall_read ;;
        Write|Edit|MultiEdit|NotebookEdit) so_recall_write ;;
      esac ;;
  esac
}

# so_recs KIND < RECORDS: the texts of the D (deny) or R (remind) records from so_command_lessons.
so_recs() {
  LC_ALL=C awk -v k="$1" 'BEGIN { RS = "\036" } NR > 1 { sub(/\n+$/, ""); if (substr($0, 1, 1) == k) print substr($0, 3) }'
}
# so_remind TEXT: lets the call run and adds TEXT as context; it reaches the model with the result (#12).
so_remind() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":%s}}\n' "$(so_json_str "$1")"
}

# so_segment_writes < SEGMENTS: the words a shell segment writes, changes or removes, one per line:
# redirect targets, and the file arguments of commands that change files (rm, mv, sed -i, tee...).
# cp, install and ln change only their last argument. Reads (cat, grep, git diff) give nothing.
so_segment_writes() {
  LC_ALL=C awk '
    function arg(w) { return w != "" && w !~ /^-/ }
    {
      n = split($0, W, " "); cmd = W[1]; start = 2
      if (cmd == "sudo" && n > 1) { cmd = W[2]; start = 3 }
      for (i = 1; i <= n; i++) {
        if (W[i] ~ /^[0-9&]*>>?$/ && i < n) { print W[i + 1]; W[i + 1] = ""; W[i] = ""; continue }
        if (W[i] ~ /^[0-9&]*>>?./) { w = W[i]; sub(/^[0-9&]*>>?/, "", w); if (w !~ /^&/) print w; W[i] = ""; continue }
        if (W[i] ~ /^</) { if (W[i] ~ /^<+$/) W[i + 1] = ""; W[i] = "" }
      }
      inplace = 0
      for (i = start; i <= n; i++) if (W[i] ~ /^--in-place/ || W[i] ~ /^-[a-zA-Z]*i/) inplace = 1
      all = (cmd ~ /^(rm|rmdir|unlink|touch|truncate|shred|chmod|chown|mv|tee|mkdir)$/) ||
            ((cmd == "sed" || cmd == "perl" || cmd == "ruby") && inplace)
      if (cmd == "git" && W[start] ~ /^(checkout|restore|rm|mv|apply|clean)$/) { all = 1; start++ }
      if (cmd == "dd") for (i = start; i <= n; i++) if (W[i] ~ /^of=/) print substr(W[i], 4)
      if (all) { for (i = start; i <= n; i++) if (arg(W[i])) print W[i] }
      else if (cmd ~ /^(cp|install|ln)$/) { last = ""; for (i = start; i <= n; i++) if (arg(W[i])) last = W[i]; if (last != "") print last }
    }'
}

# so_path_lessons < RELPATHS: a D or R record (see so_command_lessons) for each path lesson whose
# file or folder one of the paths is, or is inside.
so_path_lessons() {
  local rels f sc p rel hit
  rels=$(cat)
  [ -n "$rels" ] || return 0
  ls "$P/$SO_LESSONS"/*.md >/dev/null 2>&1 || return 0
  for f in "$P/$SO_LESSONS"/*.md; do
    so_live "$f" || continue
    sc=$(so_fm "$f" scope)
    case "$sc" in "path "?*) p=${sc#path } ;; *) continue ;; esac
    hit=""
    while IFS= read -r rel; do
      case "$rel" in "$p"|"$p"/*) hit=1 ;; esac
    done <<EOF
$rels
EOF
    [ -n "$hit" ] || continue
    case "$(so_fm "$f" level)" in
      warn|block) printf '\036%s\n' "$(so_enforce "$f" "path $p" deny)" ;;
    esac
  done
}
