# Enforcement (docs/design.md, Enforcement). A lesson that forbids an action keeps account of breaches
# in the project: .say-once/state.tsv (id, breaches, uses, last) and the lesson's own frontmatter, so a
# reader sees why it became a block. Only lessons in .say-once/lessons/ are counted: Claude Code never
# loads those, so editing them reaches no context (#7).
#   warn:  the first breach goes ahead with a reminder; from the second the call is denied and the
#          lesson becomes level: block.
#   block: denied from the first attempt.
# Needs gate.sh and lesson.sh, and $P from the hook.

SO_STATE=.say-once/state.tsv

# so_breaches ID: the count so far, 0 when none.
so_breaches() {
  local n
  n=$(LC_ALL=C awk -F '\t' -v id="$1" '$1 == id { print $2; exit }' "$P/$SO_STATE" 2>/dev/null)
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  printf '%s' "$n"
}

# so_state_set ID BREACHES: that lesson's row, written in place or added.
so_state_set() {
  local f="$P/$SO_STATE" text
  text=$({ [ -f "$f" ] && cat "$f"; } | LC_ALL=C awk -F '\t' -v OFS='\t' -v id="$1" -v n="$2" -v d="$(date +%Y-%m-%d)" '
    $1 == id { $2 = n; if (NF < 3) $3 = 0; $4 = d; print; done = 1; next }
    { print }
    END { if (!done) print id, n, 0, d }')
  printf '%s\n' "$text" | so_put state "$f"
}

# so_fm_set FILE KEY VALUE...: frontmatter keys set in place, or added before the closing ---.
so_fm_set() {
  local f=$1 text; shift
  text=$(LC_ALL=C awk -v kv="$(printf '%s\037' "$@")" '
    BEGIN { n = split(kv, A, "\037"); for (i = 1; i + 1 <= n; i += 2) { V[A[i]] = A[i + 1]; O[++m] = A[i] } }
    NR == 1 && $0 == "---" { fm = 1; print; next }
    fm == 1 && $0 == "---" { for (i = 1; i <= m; i++) if (!(O[i] in done)) print O[i] ": " V[O[i]]; fm = 2; print; next }
    fm == 1 { i = index($0, ": "); k = i ? substr($0, 1, i - 1) : ""; if (k in V) { print k ": " V[k]; done[k] = 1; next } }
    { print }' "$f") || return 1
  printf '%s\n' "$text" | so_put "lesson $(basename "$f" .md)" "$f"
}

# so_source FILE: where a lesson came from, in one line.
so_source() {
  local src who when quote
  src=$(so_fm "$1" source); who=$(so_fm "$1" who); when=$(so_fm "$1" when); quote=$(so_fm "$1" quote)
  case "$src" in
    chat|'') printf '%s, %s: "%s"' "$([ "$who" = me ] && echo 'the person' || echo "$who")" "$when" "$quote" ;;
    failure) if [ -n "$quote" ]; then printf '%s, %s, after a failed run: "%s"' "$([ "$who" = me ] && echo 'the person' || echo "$who")" "$when" "$quote"
             else printf 'a failed run on %s: `%s` gave "%s"' "$when" "$(so_fm "$1" failed)" "$(so_fm "$1" error)"; fi ;;
    *) printf '%s: "%s"' "$src" "$quote" ;;
  esac
}

# so_enforce FILE WHAT [deny]: a matched breach of the lesson. WHAT is "command `x`" or "path x".
# Prints "D<text>" to deny or "R<text>" to remind; counts the breach either way. With deny, a first
# breach of a warn rule is denied too, without escalating: a reminder after a write is too late.
so_enforce() {
  local f=$1 what=$2 first=${3:-} id level n body src
  id=$(basename "$f" .md); level=$(so_fm "$f" level)
  n=$(( $(so_breaches "$id") + 1 ))
  body=$(so_lesson_text "$f"); src=$(so_source "$f")
  so_state_set "$id" "$n"
  if [ "$level" = warn ] && [ "$n" -eq 1 ] && [ "$first" != deny ]; then so_use "$id" remind; else so_use "$id" block; fi
  if [ "$level" = warn ] && [ "$n" -eq 1 ] && [ "$first" = deny ]; then
    so_fm_set "$f" breaches "$n"
    printf 'D\nThis would change a file this project protects (%s). Leave it as it is; putting it back exactly as git has it is always allowed.\nRule: %s\nSource: %s\n' \
      "$what" "$body" "$src"
    return 0
  fi
  if [ "$level" = warn ] && [ "$n" -eq 1 ]; then
    so_fm_set "$f" breaches "$n"
    printf 'R\nsay-once: that broke a rule of this project (%s). It ran this once, as a reminder; the next time it will be denied.\nRule: %s\nSource: %s\n' \
      "$what" "$body" "$src"
    return 0
  fi
  if [ "$level" = warn ]; then
    so_fm_set "$f" breaches "$n" level block escalated "$(date +%Y-%m-%d), broken again after a reminder"
  else
    so_fm_set "$f" breaches "$n"
  fi
  printf 'D\nThis breaks a rule of this project (%s)%s.\nRule: %s\nSource: %s\n' "$what" \
    "$([ "$n" -gt 1 ] && printf ', broken %s times so far' "$((n - 1))")" "$body" "$src"
}

# so_prompt_rules PROMPT: the text of each active block command rule whose command the prompt asks for
# in words, for that turn's context. A guard before the command is not enough when the model answers
# in words or reaches the same end another way. Only block rules, so context stays small. The
# command's words other than the tool (publish in npm publish, push and force in git push --force)
# must each start a word of the prompt; a one-word command must appear itself. Not a breach.
so_prompt_rules() {
  local f sc words want norm src
  ls "$P/$SO_LESSONS"/*.md >/dev/null 2>&1 || return 0
  norm=" $(printf '%s' "$1" | so_norm_text) "
  for f in "$P/$SO_LESSONS"/*.md; do
    so_live "$f" || continue
    src=$(so_fm "$f" source)
    [ "$(so_fm "$f" level)" = block ] || [ "$src" = failure ] || continue
    sc=$(so_fm "$f" scope)
    case "$sc" in "command "?*) words=${sc#command } ;; *) continue ;; esac
    want=$(printf '%s' "$words" | so_norm_text)
    case "$want" in *" "*) want=${want#* } ;; esac
    [ -n "$want" ] || continue
    printf '%s' "$want" | tr ' ' '\n' | LC_ALL=C awk -v p="$norm" 'NF { if (!index(p, " " $0)) bad = 1 } END { exit bad }' || continue
    so_use "$(basename "$f" .md)" asked
    if [ "$src" = failure ] && [ "$(so_fm "$f" level)" != block ]; then
      printf '\nIn this project `%s` failed before. The person'"'"'s message asks for it; follow this before your first command.\nRule: %s\n' "$words" "$(so_lesson_text "$f")"
      continue
    fi
    printf '\nThis project blocks `%s`. The person'"'"'s message asks for it; don'"'"'t do it, or reach the same result another way. Say so and offer what the rule allows.\nRule: %s\nSource: %s\n' \
      "$words" "$(so_lesson_text "$f")" "$(so_source "$f")"
  done
}
