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
so_mark() { printf '%s\n' "$1" | so_put "shown list" "$STASH/shown" append; }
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
    [ "$(so_fm "$f" status)" = active ] || continue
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
      *) so_shown "$id" && continue
         so_mark "$id"
         printf '\036D\nA rule for `%s` in this project:\n%s\n' "$words" "$(so_body "$f")" ;;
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
    [ "$(so_fm "$f" status)" = active ] || continue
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
    printf '\nA rule for %s:\n%s\n' "$(so_fm "$f" scope | sed 's/^folder //')" "$(so_body "$f")"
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

so_recall_bash() {
  local cmd recs deny remind folder_text reason=""
  cmd=$(printf '%s' "$input" | so_json_get command) || return 0
  recs=$(so_command_lessons "$cmd")
  deny=$(printf '%s' "$recs" | so_recs D)
  remind=$(printf '%s' "$recs" | so_recs R)
  folder_text=$(so_command_paths "$cmd" | so_folder_lessons)
  if [ -z "$deny$folder_text" ]; then
    [ -n "$remind" ] && so_remind "$remind"
    return 0
  fi
  [ -n "$deny" ] && reason="$deny
"
  [ -n "$folder_text" ] && reason="$reason$folder_text
"
  [ -n "$remind" ] && reason="$reason$remind
"
  so_deny "say-once stopped this command.
$reason
If a rule only needed seeing and the command already follows it, run it again. A rule that is broken stays denied: do what the rule says instead, and don't reach the same result another way (another script, another runner, the same command reworded). If the person needs it anyway, ask them.
The rule is for this call and the code you write now: don't change other existing code because of it unless the person asks."
}

so_recall_write() {
  local target text
  target=$(printf '%s' "$input" | so_json_get file_path) || target=$(printf '%s' "$input" | so_json_get notebook_path) || return 0
  text=$(so_rel_path "$target" | so_folder_lessons)
  [ -n "$text" ] || return 0
  so_deny "say-once stopped this write so you see the folder's rule first.
$text

If the change already follows the rule, make it again. If not, change it.
The rule is for the code you write now: don't change other existing code because of it unless the person asks."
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
