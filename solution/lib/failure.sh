# Failure lessons (docs/design.md, Failure becomes a lesson). A failed shell call is kept only when
# the call was the mistake, not the code: a different call of the same tool works later in the same
# turn with no file edited in between, or the person explains it in the next message.
# Stash files, one record per line, fields split by \037: tool head segment error
#   failures   this turn's failures that can still pair; cleared by a prompt or an edit
#   lastfail   the last failure, noise included, for the person to explain next turn
#   explain    lastfail, handed to the turn that may explain it
# Needs json.sh, scope.sh, gate.sh, lesson.sh, and $input $P $STASH from the hook.

SO_FILTERS=',cd,pushd,popd,export,set,source,.,true,false,echo,printf,tail,head,grep,egrep,sed,awk,cat,tee,less,more,wc,sort,uniq,cut,tr,jq,column,'

# so_fail_segs COMMAND: the segments that do work, in order, redirects dropped: every one that is not
# cd, an echo or a filter like tail or grep; the last segment if every one is.
so_fail_segs() {
  printf '%s' "$1" | so_segments | LC_ALL=C awk -v f="$SO_FILTERS" '
    { last = $0; t = $1; if (index(f, "," t ",") == 0) { n++; P[n] = $0 } }
    END { if (n) for (i = 1; i <= n; i++) print P[i]; else print last }' |
    LC_ALL=C awk '{ out = ""
      for (i = 1; i <= NF; i++) {
        # so_segments splits 2>&1 into "2" and ">&1": the number belongs to the redirect
        if ($i ~ /^[0-9]+$/ && i < NF && $(i + 1) ~ /^[<>]/) continue
        if ($i ~ /^[<>&]+$/) { i++; continue }        # an operator alone: its target is the next word
        if ($i ~ /^[0-9]*[<>&]/) continue              # >&1, >/dev/null, 2>err.log
        out = out (out == "" ? "" : " ") $i
      }
      print out }'
}
# so_fail_seg COMMAND: the segment that did the work: the last of so_fail_segs.
so_fail_seg() { so_fail_segs "$1" | tail -n 1; }

# so_head SEGMENT: the tool and its subcommand, up to the first flag, path or = word; two words
# after the tool at most, three after run, run-script or exec, so a script name is kept.
so_head() {
  printf '%s\n' "$1" | LC_ALL=C awk '{
    h = $1; max = 1
    for (i = 2; i <= NF && i <= max + 1; i++) {
      w = $i
      if (w ~ /^-/ || w ~ /\// || w ~ /=/ || w ~ /\.[A-Za-z0-9]+$/) break
      h = h " " w
      if (i == 2 && (w == "run" || w == "run-script" || w == "exec")) max = 2
    }
    print h }'
}

# so_fail_key < ERROR: the line that says what went wrong. Line 1 (Exit code N), blank lines, npm
# warnings and npm bookkeeping are dropped, the npm error prefix stripped; the first line left with 3
# or more words, 200 characters at most.
so_fail_key() {
  LC_ALL=C awk '
    NR == 1 { code = $0; next }
    { l = $0; sub(/\r$/, "", l) }
    l ~ /^npm (warn|WARN)/ { next }
    { sub(/^npm (error|ERR!) ?/, "", l); gsub(/^[ \t]+|[ \t]+$/, "", l) }
    l == "" || l ~ /^(code|errno|syscall|path) / || l ~ /complete log of this run/ { next }
    split(l, w, /[ \t]+/) >= 3 { print substr(l, 1, 200); found = 1; exit }
    END { if (!found) print tolower(code) }'
}

# so_fail_noise < ERROR: true when the output points at the project's own code: a file of the
# project with a line number, a test failure or a compiler error. Then the code was wrong, not the call.
so_fail_noise() {
  local out c
  out=$(LC_ALL=C sed 1d)
  printf '%s\n' "$out" | LC_ALL=C grep -qE 'AssertionError|[0-9]+ failing|Tests?:.*[0-9]+ failed|SyntaxError|TypeError|ReferenceError|RangeError|error TS[0-9]+|Traceback \(most recent call last\)' && return 0
  while IFS= read -r c; do
    c=${c#"$P"/}; c=${c#./}
    case "$c" in /*|node_modules/*|*/node_modules/*|'') continue ;; esac
    [ -e "$P/$c" ] && return 0
  done <<EOF
$(printf '%s\n' "$out" | LC_ALL=C grep -oE '[A-Za-z0-9_./-]+\.[A-Za-z0-9]+[:(][0-9]+' | LC_ALL=C sed -E 's/[:(][0-9]+$//')
EOF
  return 1
}

# so_fail_stash: PostToolUseFailure on Bash. Only a real exit: a hook's deny or an interrupt is not
# a failure of the call.
so_fail_stash() {
  local cmd err
  [ "$(printf '%s' "$input" | so_json_get is_interrupt)" = true ] && return 0
  err=$(printf '%s' "$input" | so_json_get error) || return 0
  case "$err" in "Exit code "[0-9]*) ;; *) return 0 ;; esac
  cmd=$(printf '%s' "$input" | so_json_get command) || return 0
  so_fail_record "$cmd" "$err"
}

# so_fail_record COMMAND ERROR: stashes a failure. ERROR starts with an exit line, then the output.
so_fail_record() {
  local cmd=$1 err=$2 seg tool head key rec
  seg=$(so_fail_seg "$cmd"); [ -n "$seg" ] || return 0
  tool=${seg%% *}; head=$(so_head "$seg")
  key=$(printf '%s\n' "$err" | so_fail_key)
  rec="$tool"$'\037'"$head"$'\037'"$seg"$'\037'"$key"
  printf '%s\n' "$rec" | so_put "failure stash" "$STASH/lastfail"
  printf '%s\n' "$err" | so_fail_noise && return 0
  printf '%s\n' "$rec" | so_put "failure stash" "$STASH/failures" append
  # The call was wrong (a missing script, an unknown command): Claude finds the call that works
  # itself, so the pairing below can learn it in this turn. Not for calls that change things outside
  # the project: there the person decides. Stop asks once if the turn ends without it.
  printf '%s\n' "$err" | so_fail_wrongcall || return 0
  case " $seg " in *" publish"*|*" push"*|*" deploy"*|*" release"*|*" rm "*|*" delete"*|*" destroy"*|*" drop"*|*" reset"*|*" migrate"*) return 0 ;; esac
  printf '%s\n' "$rec" | so_put "failure stash" "$STASH/searchfix" append
  printf 'say-once: `%s` failed because of how it was called, not because of the code: %s\nFind the call that works yourself instead of asking the person: for a missing script, list the scripts (`npm run`) or read package.json; for an unknown command or option, check `--help`. Run the one closest to what was asked and say in one line which one you used. Ask the person only if none fits. say-once keeps the call that works for next time.' "$seg" "$key"
}

# so_fail_wrongcall < ERROR: true when the error says the call itself was wrong, not the code: a
# missing script, an unknown command or option, a tool that isn't there, npm's usage errors.
so_fail_wrongcall() {
  LC_ALL=C grep -qiE '[Mm]issing script|command not found|[Uu]nknown (command|option)|^error Command ".*" not found|ERR_PNPM_NO_SCRIPT|EUSAGE|is not a [a-z-]+ command|can only install with an existing'
}

# so_fail_unsolved: Stop. The wrong calls Claude was told to fix themselves that still have no working
# call this turn, and no edit since. Prints the text for one follow-up, once: the list goes with it.
so_fail_unsolved() {
  local rec tool head seg key text=""
  [ -s "$STASH/searchfix" ] && [ -s "$STASH/failures" ] || { rm -f "$STASH/searchfix"; return 0; }
  while IFS=$'\037' read -r tool head seg key; do
    [ -n "$tool" ] || continue
    LC_ALL=C awk -F '\037' -v t="$tool" -v h="$head" '$1 == t && $2 == h { f = 1 } END { exit !f }' "$STASH/failures" || continue
    text="$text- \`$seg\` failed: $key
"
  done < "$STASH/searchfix"
  rm -f "$STASH/searchfix"
  [ -n "$text" ] || return 0
  printf 'say-once: these calls failed because of how they were called, and no call that works was run this turn:\n%sFind the working call yourself and run it (list the scripts with `npm run`, check `--help`), then say in one line which one you used. If none fits what was asked, say so in one line. Write no <say-once> block for this.' "$text"
}

# so_fail_pair: PostToolUse on Bash. A success pairs with the last stashed failure of its tool when
# its head differs; the same head means the same call again, so that failure is dropped.
so_fail_pair() {
  local cmd seg tool head rec ftool fhead fseg fkey rest out
  cmd=$(printf '%s' "$input" | so_json_get command) || return 0
  # A pipe gives the exit of its last command (tail, grep), so a failure upstream exits 0 and only
  # shows in the output. Read the output for failures only when there is a pipe: without one, the
  # exit code is the call's own, and text like "command not found" is just what it printed.
  case "$cmd" in *"|"*)
    out=$(printf '%s' "$input" | so_json_get stdout; echo; printf '%s' "$input" | so_json_get stderr)
    if printf '%s\n' "$out" | so_fail_marked; then
      so_fail_record "$cmd" "Exit code 0 (a pipe hid the failure)
$out"
      return 0
    fi ;;
  esac
  [ -s "$STASH/failures" ] || return 0
  # Every part of the call that does work is checked, in order: the working call can sit anywhere
  # in a longer one (4.1: "npm install 2>&1 | tail -15; git status --short"). The first part whose
  # tool has a stashed failure decides.
  rec=""
  while IFS= read -r seg; do
    [ -n "$seg" ] || continue
    tool=${seg%% *}
    rec=$(LC_ALL=C awk -F '\037' -v t="$tool" '$1 == t { r = $0 } END { print r }' "$STASH/failures")
    [ -n "$rec" ] || continue
    # a part that only lists or describes is skipped: a later part may be the fix
    fhead=$(printf '%s' "$rec" | cut -d $'\037' -f2); head=$(so_head "$seg")
    case " $seg " in *" -h "*|*" --help "*|*" help "*|*" --version "*|*" -v "*|*" -V "*) rec=""; continue ;; esac
    case "$fhead" in "$head "*) rec=""; continue ;; esac
    break
  done <<EOF
$(so_fail_segs "$cmd")
EOF
  [ -n "$rec" ] || return 0
  head=$(so_head "$seg")
  IFS=$'\037' read -r ftool fhead fseg fkey <<EOF
$rec
EOF
  # A call that only lists or describes is not a fix and changes nothing: npm run alone lists the
  # scripts (its head is the start of the failed one), --help and --version print and exit.
  case " $seg " in *" -h "*|*" --help "*|*" help "*|*" --version "*|*" -v "*|*" -V "*) return 0 ;; esac
  case "$fhead" in "$head "*) return 0 ;; esac
  if [ "$fhead" = "$head" ]; then
    rest=$(LC_ALL=C awk -F '\037' -v t="$tool" -v h="$head" '!($1 == t && $2 == h)' "$STASH/failures")
  else
    rest=$(LC_ALL=C awk -F '\037' -v t="$tool" '$1 != t' "$STASH/failures")
    so_fail_lesson "$fhead" "$fseg" "$fkey" "$seg"
  fi
  rm -f "$STASH/failures"
  [ -n "$rest" ] && printf '%s\n' "$rest" | so_put "failure stash" "$STASH/failures"
  return 0
}

# so_fail_lesson HEAD FAILED ERROR WORKED: writes the lesson. It replaces an older failure lesson on
# the same head, never one from chat or an instruction file.
so_fail_lesson() {
  local id file when old src ends=never
  id="command-$(so_slug "$1")"; file="$P/$SO_LESSONS/$id.md"; when=$(date +%Y-%m-%d)
  # A missing script: the lesson ends when the project gets that script.
  case "$1" in "npm run "?*|"npm run-script "?*|"yarn run "?*|"pnpm run "?*)
    case "$3" in *[Mm]issing\ script*) ends="script ${1##* }" ;; esac ;;
  esac
  old=""
  if [ -f "$file" ]; then
    src=$(so_fm "$file" source)
    if [ "$src" != failure ]; then
      so_log "- $when kept $id (command $1): a lesson from $src is not replaced by a failure; worked: $4"
      return 0
    fi
    old=$(so_body "$file")
  fi
  {
    echo ---
    echo "id: $id"
    echo "scope: command $1"
    echo "level: note"
    echo "who: none"
    echo "when: $when"
    echo "quote: "
    echo "reason: it failed here with: $3"
    echo "source: failure"
    echo "failed: $2"
    echo "error: $3"
    echo "worked: $4"
    echo "refs: "
    echo "ends: $ends"
    echo "status: active"
    echo ---
    echo
    echo "Don't run \`$1\` here: it failed with: $3"
    echo "Run \`$4\` instead."
  } | so_put "lesson $id" "$file" || return 0
  if [ -n "$old" ]; then so_log "- $when replace $id (command $1): failed, then \`$4\` worked"
  else so_log "- $when add $id (command $1): failed, then \`$4\` worked"; fi
  so_write_index
}

# so_fail_turn PROMPT: UserPromptSubmit. Clears the turn's failures, hands the last failure to this
# turn, and prints a reminder when the prompt names its tool.
so_fail_turn() {
  local rec tool head seg key
  rm -f "$STASH/failures" "$STASH/explain" "$STASH/searchfix"
  [ -s "$STASH/lastfail" ] || return 0
  rec=$(cat "$STASH/lastfail"); rm -f "$STASH/lastfail"
  printf '%s\n' "$rec" | so_put "failure stash" "$STASH/explain"
  IFS=$'\037' read -r tool head seg key <<EOF
$rec
EOF
  case " $(printf '%s' "$1" | so_norm_text) " in *" $(printf '%s' "$tool" | so_norm_text) "*) ;; *) return 0 ;; esac
  printf 'say-once: in the last turn `%s` failed with: %s\nIf this message says how it really works here (what to run instead, or why it fails), record it with the <say-once> block from the session briefing, with scope `command %s`.' "$seg" "$key" "$head"
}

# so_fail_explained SCOPE: the failed segment and error line handed to this turn, as two lines, when
# SCOPE is a command of the same tool.
so_fail_explained() {
  local tool head seg key
  [ -s "$STASH/explain" ] || return 1
  case "$1" in "command "?*) ;; *) return 1 ;; esac
  IFS=$'\037' read -r tool head seg key < "$STASH/explain"
  set -- ${1#command }
  [ "$1" = "$tool" ] || return 1
  printf '%s\n%s\n' "$seg" "$key"
}

# so_fail_marked < OUTPUT: true when the output says a command failed: an npm error, a missing script,
# a command not found, an unknown command.
so_fail_marked() {
  LC_ALL=C grep -qE '^npm (error|ERR!) |[Mm]issing script|command not found|^error Command ".*" not found|ERR_PNPM_|[Uu]nknown command'
}

# so_fail_request SCOPE NORM_QUOTE: true when a <say-once> block only repeats the request that ran a
# command that failed: its scope is the failed call, and the quote has no word of a rule or a
# correction. A request is not a rule; the failure lesson is the lesson.
so_fail_request() {
  local head="" f
  case "$1" in "command "?*) head=${1#command } ;; *) return 1 ;; esac
  f="$P/$SO_LESSONS/command-$(so_slug "$head").md"
  if ! { [ -f "$f" ] && [ "$(so_fm "$f" source)" = failure ]; } &&
     ! { [ -s "$STASH/lastfail" ] && LC_ALL=C awk -F '\037' -v h="$head" '$2 == h { f = 1 } END { exit !f }' "$STASH/lastfail"; }; then
    return 1
  fi
  printf ' %s ' "$2" | LC_ALL=C grep -qE ' (don t|dont|do not|never|always|instead|must|should|shouldn t|only|not|no|until|agreed|rather|prefer|avoid|stop|wrong|doesn t|isn t|actually|really|works|work|use|from now on) ' && return 1
  return 0
}
