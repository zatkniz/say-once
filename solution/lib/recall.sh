# Recall for scoped lessons. Hook context from PreToolUse only reaches the model with the tool's result,
# after the call ran (docs/platform-findings.md #12), so a lesson that must come before the call
# travels in a deny: the model reads it, then runs the call again or changes it (#10).
#   command lessons: before a shell segment that is their command. note and warn once per session,
#                    block every time.
#   folder lessons:  Claude Code loads them on a read or a write there (#5, #12), after the call.
#                    Before the first write in the folder, if they haven't loaded yet this session.
# Needs json.sh, scope.sh, lesson.sh, and $input $P $STASH from the hook.

so_shown() { [ -f "$STASH/shown" ] && grep -qxF "$1" "$STASH/shown"; }
so_mark() { mkdir -p "$STASH" && printf '%s\n' "$1" >> "$STASH/shown"; }
so_deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":%s}}\n' \
    "$(so_json_str "$1")"
}

so_recall_command() {
  local cmd segs f sc words seg hit id reason="" body
  cmd=$(printf '%s' "$input" | so_json_get command) || return 0
  ls "$P/$SO_LESSONS"/*.md >/dev/null 2>&1 || return 0
  segs=$(printf '%s' "$cmd" | so_segments) || return 0
  for f in "$P/$SO_LESSONS"/*.md; do
    [ "$(so_fm "$f" status)" = active ] || continue
    sc=$(so_fm "$f" scope)
    case "$sc" in "command "?*) words=${sc#command } ;; *) continue ;; esac
    hit=""
    while IFS= read -r seg; do so_cmd_match "$words" "$seg" && hit=1; done <<EOF
$segs
EOF
    [ -n "$hit" ] || continue
    id=$(basename "$f" .md); body=$(so_body "$f")
    if [ "$(so_fm "$f" level)" = block ]; then
      reason="$reason
This project blocks \`$words\`:
$body
"
    elif ! so_shown "$id"; then
      so_mark "$id"
      reason="$reason
A rule for \`$words\` in this project:
$body
"
    fi
  done
  [ -n "$reason" ] || return 0
  so_deny "say-once stopped this call so you see the project's rule before it runs.
$reason
If the command already follows the rule, run it again. If not, change it. A blocked command stays blocked.
The rule is for this call: don't change other existing code because of it unless the person asks."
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

so_recall_folder() {
  local target rel f id pats pat hit reason=""
  target=$(printf '%s' "$input" | so_json_get file_path) || target=$(printf '%s' "$input" | so_json_get notebook_path) || return 0
  case "$target" in "$P"/*) rel=${target#"$P"/} ;; /*) return 0 ;; *) rel=${target#./} ;; esac
  ls "$P/$SO_RULES"/*.md >/dev/null 2>&1 || return 0
  for f in "$P/$SO_RULES"/*.md; do
    pats=$(so_fm "$f" paths); [ -n "$pats" ] || continue
    [ "$(so_fm "$f" status)" = active ] || continue
    id=$(basename "$f" .md); so_shown "$id" && continue
    hit=""
    while IFS= read -r pat; do
      pat=$(printf '%s' "$pat" | sed -e 's/^[[:space:]"]*//' -e 's/[[:space:]"]*$//')
      [ -n "$pat" ] && so_path_match "$rel" "$pat" && hit=1
    done <<EOF
$(printf '%s' "$pats" | tr ',' '\n')
EOF
    [ -n "$hit" ] || continue
    so_mark "$id"
    reason="$reason
A rule for $(so_fm "$f" scope | sed 's/^folder //'):
$(so_body "$f")
"
  done
  [ -n "$reason" ] || return 0
  so_deny "say-once stopped this write so you see the folder's rule first.
$reason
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
        Bash) so_recall_command ;;
        Write|Edit|MultiEdit|NotebookEdit) so_recall_folder ;;
      esac ;;
  esac
}
