# Forgetting (docs/design.md, Retirement). Every recall, reminder and block of a lesson is logged in
# .say-once/uses.tsv (date, session, id, kind), and every session in .say-once/sessions.tsv (date,
# session), so say-once knows which lessons do something. A lesson unused for SO_RETIRE_SESSIONS
# sessions and SO_RETIRE_DAYS days is proposed for retirement, with its history, once. Nothing is
# retired without the person.
# Needs gate.sh, lesson.sh, enforce.sh, and $P and $sid from the hook.

SO_RETIRE_SESSIONS=30
SO_RETIRE_DAYS=21

# so_use ID KIND: one row in the use log. KIND is recall, remind, block or asked. Lessons for the whole
# project are left out: they load every session, and a hook can't see whether they did anything.
so_use() {
  case "$1" in always-*|'') return 0 ;; esac
  printf '%s\t%s\t%s\t%s\n' "$(date +%Y-%m-%d)" "${sid:-unknown}" "$1" "$2" | so_put "" "$P/.say-once/uses.tsv" append
}
# so_session_seen SOURCE: counts this session once; a compaction is the same session.
so_session_seen() {
  local f="$P/.say-once/sessions.tsv"
  [ "$1" = compact ] && return 0
  [ -f "$f" ] && LC_ALL=C awk -F '\t' -v s="$sid" '$2 == s { x = 1 } END { exit !x }' "$f" && return 0
  printf '%s\t%s\n' "$(date +%Y-%m-%d)" "$sid" | so_put "" "$f" append
}
# so_epoch DATE: seconds, with GNU or BSD date.
so_epoch() { date -d "$1" +%s 2>/dev/null || date -j -f %Y-%m-%d "$1" +%s 2>/dev/null; }

# so_retire_check: proposes the lessons that have gone unused, and prints one briefing line for each
# proposal that is new this session.
so_retire_check() {
  local S="$P/.say-once/sessions.tsv" U="$P/.say-once/uses.tsv" total f id when last n ldate lsid days now hist uses rel pf="$P/.say-once/proposals.tsv"
  [ -f "$S" ] || return 0
  total=$(grep -c . "$S"); now=$(so_epoch "$(date +%Y-%m-%d)")
  for f in $(so_all_lessons); do
    id=$(basename "$f" .md)
    case "$id" in always-*) continue ;; esac
    [ "$(so_fm "$f" status)" = active ] || continue
    rel=${f#"$P/"}
    [ -f "$pf" ] && LC_ALL=C awk -F '\t' -v r="$rel" '$2 == r && $4 == "retire" { x = 1 } END { exit !x }' "$pf" && continue
    when=$(so_fm "$f" when)
    uses=0; lsid=""; ldate=""
    if [ -f "$U" ]; then
      uses=$(LC_ALL=C awk -F '\t' -v i="$id" '$3 == i' "$U" | grep -c .)
      last=$(LC_ALL=C awk -F '\t' -v i="$id" '$3 == i { l = $1 "\t" $2 } END { print l }' "$U")
      ldate=${last%%$'\t'*}; lsid=${last#*$'\t'}
    fi
    if [ -n "$lsid" ]; then
      n=$(LC_ALL=C awk -F '\t' -v s="$lsid" '$2 == s { print NR; exit }' "$S")
    else
      ldate=$when
      n=$(LC_ALL=C awk -F '\t' -v d="$when" '$1 >= d { print NR; exit }' "$S")
    fi
    [ -n "$n" ] || n=$total
    [ $((total - n)) -ge "$SO_RETIRE_SESSIONS" ] || continue
    days=$(( (now - $(so_epoch "${ldate:-$when}")) / 86400 ))
    [ "$days" -ge "$SO_RETIRE_DAYS" ] || continue
    if [ "$uses" -eq 0 ]; then hist="never used since $when"
    else hist="used $uses times, last on $ldate"; fi
    hist="$hist, $((total - n)) sessions and $days days ago; from $(so_fm "$f" source) on $when; breaches: $(so_breaches "$id")"
    so_propose "$rel" "" retire "$(so_rule_line "$f")" "" "$hist" || continue
    so_log "- $(date +%Y-%m-%d) propose retire $id: $hist"
    printf -- '- #%s retire `%s`: "%s" (%s)\n' "$(LC_ALL=C awk -F '\t' 'END { print $1 }' "$pf")" "$id" "$(so_rule_line "$f")" "$hist"
  done
}
