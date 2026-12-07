# Forgetting: every recall and every block is logged, so say-once knows which lessons do something.
# A lesson unused for 30 sessions and 21 days is proposed for retirement, with its history, once.
# Nothing is retired without the person.
. "$(dirname "$0")/helpers.sh"

start() { hook SessionStart "{\"session_id\":\"$S\",\"source\":\"${1:-startup}\",\"hook_event_name\":\"SessionStart\"}"; }
bash_() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1")}}"; }
L=.say-once/lessons
R=.claude/rules/say-once
lesson() {  # lesson DIR ID SCOPE LEVEL WHEN RULE
  mkdir -p "$P/$1"
  printf -- '---\nid: %s\nscope: %s\nlevel: %s\nwho: me\nwhen: %s\nquote: q\nreason: not stated\nsource: chat\nrefs: \nends: never\nstatus: active\n---\n\n%s\n' "$2" "$3" "$4" "$5" "$6" > "$P/$1/$2.md"
}
old=$(date -d '-60 days' +%Y-%m-%d 2>/dev/null || date -v-60d +%Y-%m-%d)
recent=$(date -d '-3 days' +%Y-%m-%d 2>/dev/null || date -v-3d +%Y-%m-%d)

# ---- sessions are counted; a compaction is not a new session
P=$(new_project); S=r1
start >/dev/null; start compact >/dev/null
eq "sessions: one row per session, compaction not counted" 1 "$(grep -c . "$P/.say-once/sessions.tsv")"

# ---- every recall and every block is logged
lesson "$L" command-npm-publish 'command npm publish' block "$old" 'Never run npm publish.'
lesson "$L" command-npx-mocha 'command npx mocha' note "$old" 'Run npx mocha with the file.'
bash_ 'npm publish' >/dev/null
bash_ 'npm publish --dry-run' >/dev/null
bash_ 'npx mocha test/a.js' >/dev/null
U="$P/.say-once/uses.tsv"
eq "uses: each block logged" 2 "$(grep -c '	command-npm-publish	block$' "$U")"
eq "uses: a recall logged" 1 "$(grep -c '	command-npx-mocha	recall$' "$U")"

# ---- 30 idle sessions over 21 days: proposed once, with its history
P=$(new_project)
mkdir -p "$P/.say-once"
i=0; while [ $i -lt 31 ]; do printf '%s\told-%s\n' "$old" "$i"; i=$((i + 1)); done > "$P/.say-once/sessions.tsv"
lesson "$L" command-make-dist 'command make dist' warn "$old" 'Run make dist with V=1.'
lesson "$L" command-npm-ci 'command npm ci' warn "$old" 'Run npm ci with --ignore-scripts.'
printf '%s\told-30\tcommand-npm-ci\trecall\n' "$old" > "$P/.say-once/uses.tsv"
lesson "$R" always-tabs-makefile 'always' warn "$old" 'Use tabs in the Makefile.'
lesson "$L" command-npm-test 'command npm test' warn "$recent" 'Run npm test -- --bail.'
S=r2; b=$(start)
yes_ "retire: the idle lesson is proposed" has "$b" 'command-make-dist'
yes_ "retire: with its history" has "$b" 'never used'
yes_ "retire: says how many sessions" has "$b" '3[0-9] sessions'
no_ "retire: a lesson used last session is not" has "$b" 'command-npm-ci'
no_ "retire: an always lesson is not (a hook can't see it work)" has "$b" 'always-tabs-makefile'
no_ "retire: a lesson younger than 21 days is not" has "$b" 'command-npm-test'
yes_ "retire: proposal stored" grep -q '	retire	' "$P/.say-once/proposals.tsv"
yes_ "retire: nothing removed" [ -f "$P/$L/command-make-dist.md" ]
yes_ "retire: logged" grep -q 'propose retire command-make-dist' "$P/.say-once/log.md"
S=r3; b=$(start)
no_ "retire: proposed once, not every session" has "$b" 'command-make-dist'
