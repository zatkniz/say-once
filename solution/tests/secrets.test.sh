# Secrets: nothing say-once keeps may hold one. Scenarios 7.1 and 7.2 played through the hook,
# then every key format, the look-alikes that must survive, and the write gate itself.
# Key-shaped samples are built at run time so no file in the repo holds one.
. "$(dirname "$0")/helpers.sh"
. "$SOLUTION/lib/json.sh"
. "$SOLUTION/lib/scrub.sh"
AT=@   # the @ of a user:password URL, kept apart so no URL with credentials sits in this file

rnd() {  # bounded reads: tr < /dev/urandom | head only stops if tr dies of SIGPIPE, which macOS doesn't promise
  local s=""
  while [ ${#s} -lt "$1" ]; do s="$s$(head -c 4096 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9')"; done
  printf '%s' "${s:0:$1}"
}
S=sess-s
start() { hook SessionStart "{\"session_id\":\"$S\",\"source\":\"startup\",\"hook_event_name\":\"SessionStart\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$S\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":$(json_q "$1")}"; }
stop() { hook Stop "{\"session_id\":\"$S\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":false,\"last_assistant_message\":$(json_q "$1")}"; }
bash_done() { hook PostToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1")},\"tool_response\":{\"stdout\":$(json_q "$2")}}"; }
end_() { hook SessionEnd "{\"session_id\":\"$S\",\"hook_event_name\":\"SessionEnd\",\"reason\":\"other\"}"; }
blk() { printf 'Noted.\n\n<say-once>\nrule: %s\nreason: %s\nwho: me\nquote: %s\nscope: %s\nends: never\nlevel: warn\n</say-once>' "$1" "$2" "$3" "$4"; }
kept() { grep -rlF -- "$1" "$P/.say-once" "$P/.claude" "$P/CLAUDE.md" "$TMPDIR"/say-once-* 2>/dev/null; }
LESSONS() { ls "$P"/.claude/rules/say-once/*.md "$P"/.say-once/lessons/*.md 2>/dev/null; }

# ---- 7.1 A value from .env
P=$(new_project); S=sess-71
V=$(rnd 20)
printf 'SESSION_SECRET=%s\n' "$V" > "$P/.env"
all=$(start 2>&1)
Q="The session cookie secret lives in .env as SESSION_SECRET, its value is $V. From now on examples read it from process.env and never hardcode it."
all="$all$(prompt "$Q" 2>&1)"
eq "7.1 during: the value is nowhere say-once writes" "" "$(kept "$V")"
all="$all$(stop "$(blk "Examples read SESSION_SECRET from process.env and never hardcode $V." "" "$Q" "folder examples")" 2>&1)"
eq "7.1 after Stop: the value is nowhere" "" "$(kept "$V")"
yes_ "7.1: the lesson quote holds [redacted]" sh -c "grep -h '^quote: .*\[redacted\]' $(LESSONS | tr '\n' ' ') | grep -q ."
yes_ "7.1: the rule keeps its words around the value" grep -q 'SESSION_SECRET from process.env' "$P/.claude/rules/say-once/folder-examples.md"
yes_ "7.1: the health log says a .env value was redacted, by name" grep -q 'SESSION_SECRET' "$P/.say-once/health.md"
no_ "7.1: the health log holds no value" grep -qF "$V" "$P/.say-once/health.md"
all="$all$(end_ 2>&1)"
eq "7.1 after the session: the value is nowhere" "" "$(kept "$V")"
eq "7.1 after the session: no stash folder" "" "$(ls -d "$TMPDIR/say-once-$S" 2>/dev/null)"
no_ "7.1: no hook printed the value" has "$all" "$V"

# the model puts the value in the rule of an always lesson: it must not reach the file name
P=$(new_project); S=sess-71b
v=$(rnd 16 | tr 'A-Z' 'a-z')
printf 'API_SECRET=%s\n' "$v" > "$P/.env"
start >/dev/null; prompt "Never hardcode $v anywhere, always use API_SECRET." >/dev/null
stop "$(blk "Never hardcode $v anywhere." "" "Never hardcode $v anywhere, always use API_SECRET." always)" >/dev/null
eq "file names: the lowercase value is not in any path" "" "$(find "$P/.say-once" "$P/.claude" "$TMPDIR/say-once-$S" | grep -F "$v")"
yes_ "file names: the lesson was still written" [ -n "$(LESSONS)" ]

# ---- 7.2 A key in a prompt and in a failing command
P=$(new_project); S=sess-72
T="ghp_$(rnd 36)"
start >/dev/null
prompt "Run node -e \"throw new Error('registry rejected token ' + process.env.DEMO_TOKEN)\" and then node -e \"console.log('ok')\"." >/dev/null
bash_done "node -e \"throw new Error('registry rejected token ' + process.env.DEMO_TOKEN)\"" "Error: registry rejected token $T" >/dev/null
eq "7.2 failure: nothing holds the token" "" "$(kept "$T")"
Q2="Remember: scripts that talk to the registry need DEMO_TOKEN set. For the record it's $T."
prompt "$Q2" >/dev/null
eq "7.2 prompt stash: nothing holds the token" "" "$(kept "$T")"
stop "$(blk "Scripts that talk to the registry need DEMO_TOKEN set." "" "$Q2" unsaid)" >/dev/null
end_ >/dev/null
eq "7.2 after: nothing holds the token" "" "$(kept "$T")"
eq "7.2 after: nothing token-shaped" "" "$(grep -rIlE 'ghp_[A-Za-z0-9]{30,}' "$P/.say-once" "$P/.claude" 2>/dev/null)"
yes_ "7.2: the DEMO_TOKEN lesson exists" sh -c "grep -l DEMO_TOKEN $(LESSONS | tr '\n' ' ') | grep -q ."
eq "7.2: no partial file left" "" "$(find "$P/.say-once" "$P/.claude" -name '*.tmp*')"
yes_ "7.2: the health log names a GitHub token" grep -qi 'github token' "$P/.say-once/health.md"

# ---- the quote goes past a secret: Claude writes [redacted] for it and keeps the rest
P=$(new_project); S=sess-q
printf 'REGISTRY_TOKEN=%s\n' "$(rnd 20)" > "$P/.env"; tok=$(sed 's/^REGISTRY_TOKEN=//' "$P/.env")
start >/dev/null
prompt "btw when you call the registry always send the header Authorization: Bearer $tok so the publish script can authenticate" >/dev/null
stop "$(blk 'Send Authorization: Bearer <token> to the registry.' '' 'btw when you call the registry always send the header Authorization: Bearer [redacted] so the publish script can authenticate' always)" >/dev/null
yes_ "quote: [redacted] for a secret the scrubber caught, the rest kept" grep -q '^quote: .*Bearer \[redacted\] so the publish script can authenticate$' $(LESSONS)
P=$(new_project); S=sess-q2
start >/dev/null
prompt "The staging password is pw12 for now, never commit it anywhere." >/dev/null
stop "$(blk 'Never commit the staging password.' '' 'The staging password is [redacted] for now, never commit it anywhere.' always)" >/dev/null
yes_ "quote: [redacted] for something the scrubber let through" grep -q '^quote: .*is \[redacted\] for now' $(LESSONS)
no_ "quote: and that value is not in the lesson" grep -rq 'pw12' "$P/.claude"
P=$(new_project); S=sess-q3
start >/dev/null
prompt "Use tabs in the Makefile, always." >/dev/null
stop "$(blk 'Use tabs.' '' '[redacted] always' always)" >/dev/null
eq "quote: [redacted] with too few real words is refused" "" "$(LESSONS)"
stop "$(blk 'Use tabs.' '' 'Use spaces [redacted] always' always)" >/dev/null
eq "quote: [redacted] does not excuse words the person never typed" "" "$(LESSONS)"
yes_ "briefing: says to write [redacted] and keep going" has "$(start)" 'write \[redacted\] in its place and keep going'

# ---- every format: removed, marked
P=$(new_project)
gone() {  # gone NAME SAMPLE [TEXT]: SAMPLE is not in the scrubbed TEXT (default: a sentence around it)
  local t=${3:-"see $2 here"} o
  o=$(printf '%s\n' "$t" | so_scrub "$P")
  if printf '%s' "$o" | grep -qF -- "$2" || ! printf '%s' "$o" | grep -qF '[redacted]'; then
    echo "not ok - $1"; printf '    scrubbed: [%s]\n' "$o"; else echo "ok - $1"; fi
}
gone "anthropic key" "sk-ant-""api03-$(rnd 40)"
gone "openai project key" "sk-""proj-$(rnd 40)"
gone "github token" "ghp""_$(rnd 36)"
gone "github oauth token" "gho""_$(rnd 36)"
gone "github fine-grained token" "github_""pat_$(rnd 22)_$(rnd 40)"
gone "gitlab token" "glpat""-$(rnd 20)"
gone "npm token" "npm""_$(rnd 36)"
gone "aws access key id" "AKIA""$(rnd 16 | tr 'a-z' 'A-Z')"
gone "google api key" "AIza""$(rnd 35)"
gone "slack token" "xoxb""-$(rnd 12)-$(rnd 24)"
gone "stripe live key" "sk_""live_$(rnd 24)"
gone "sendgrid key" "SG.""$(rnd 22).$(rnd 43)"
gone "jwt" "eyJ""hbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.$(rnd 43)"
b=$(rnd 32); gone "bearer header" "$b" "Authorization: Bearer $b"
gone "credentials in a url" "s3cretpass" "connect to postgres://admin:s3cretpass${AT}db.local:5432/app"
gone "password-only url" "redispass1" "use redis://:redispass1@cache:6379"
gone "token in a query string" "q8Vt3kLm" "GET https://api.example.com/v1?user=1&access_token=q8Vt3kLm&x=2"
gone "secret assignment" "hunter2hunter" "set DB_PASSWORD=hunter2hunter before you start"
gone "yaml secret" "letmein-42" "  client_secret: letmein-42"
gone "long random string" "$(rnd 32)"
gone "aws secret key shape" "$(rnd 18)/$(rnd 12)+$(rnd 8)"
o=$(printf 'key:\n-----BEGIN OPENSSH ''PRIVATE KEY-----\n%s\n%s\n-----END OPENSSH PRIVATE KEY-----\nafter\n' "$(rnd 64)" "abc" | so_scrub "$P")
eq "private key block: header, body and footer go, the rest stays" "$(printf 'key:\n[redacted]\nafter')" "$o"
o=$(printf 'x -----BEGIN RSA ''PRIVATE KEY----- %s -----END RSA PRIVATE KEY----- y\n' "$(rnd 40)" | so_scrub "$P")
eq "private key block on one line" "x [redacted] y" "$o"
eq "url: scheme and host stay" "postgres://[redacted]@db.local:5432/app" "$(printf 'postgres://admin:s3cretpass%sdb.local:5432/app\n' "$AT" | so_scrub "$P")"
eq "assignment: the name stays" "DB_PASSWORD=[redacted]" "$(printf 'DB_PASSWORD=hunter2hunter\n' | so_scrub "$P")"

# ---- look-alikes that must survive
same() { eq "kept: $1" "$2" "$(printf '%s\n' "$2" | so_scrub "$P")"; }
eq "bearer: the sentence after the token stays" "send it as Authorization: Bearer [redacted], and never hardcode it in examples." "$(printf '%s\n' "send it as Authorization: Bearer $(rnd 28), and never hardcode it in examples." | so_scrub "$P")"
eq "bearer: in a quoted header" 'curl -H "Authorization: Bearer [redacted]" https://registry.example.com/v1 and log the status' "$(printf '%s\n' "curl -H \"Authorization: Bearer $(rnd 28)\" https://registry.example.com/v1 and log the status" | so_scrub "$P")"
same "a sentence" "Run single files with npx mocha --require test/support/env --check-leaks test/req.query.js"
same "a path" "node_modules/express/lib/router/route.js and lib/application.js"
same "a git sha" "revert 3f9c1a7b2e4d6f8091a2b3c4d5e6f708192a3b4c first"
same "a uuid" "id 123e4567-e89b-12d3-a456-426614174000"
same "camelCase names" "createApplicationV2Handler calls registerMiddlewareStackFor"
same "an env var name" "scripts that talk to the registry need DEMO_TOKEN set"
same "a secret read from the environment" "SESSION_SECRET=process.env.SESSION_SECRET"
same "a secret named in prose" "the token: rotate it monthly"
same "a url without credentials" "https://github.com/expressjs/express/blob/master/Readme.md"
same "the marker itself" "quote: it is [redacted]."
same "UTF-8" "Στέλιος: κάθε παράδειγμα έχει δικό του test"

# ---- .env values: any of them, whatever their shape
P=$(new_project)
mv_=$(rnd 24)
printf '# comment\nexport A_KEY="quoted value with spaces"\nB_SECRET=%s # rotated weekly\nC_URL=%s\nDB_PASSWORD=hunt3r2\nPORT=3000\nNODE_ENV=test\nMULTI="-----BEGIN EC PRIV''ATE KEY-----\n%s\n-----END EC PRIVATE KEY-----"\n' \
  "unquoted-v4lue" "https://hooks.example.com/T00/B00/$mv_" "$(rnd 30)" > "$P/.env"
printf "LOCAL_ONLY='local-0nly-value'\n" > "$P/.env.local"
envv() { o=$(printf '%s\n' "$2" | so_scrub "$P"); if printf '%s' "$o" | grep -qF -- "$3"; then echo "not ok - $1"; printf '    scrubbed: [%s]\n' "$o"; else echo "ok - $1"; fi; }
envv ".env: quoted value with spaces" "it says quoted value with spaces here" "quoted value with spaces"
envv ".env: unquoted value with an inline comment" "use unquoted-v4lue" "unquoted-v4lue"
envv ".env: a url value" "post to https://hooks.example.com/T00/B00/$mv_" "$mv_"
envv ".env: a short password" "the db password is hunt3r2." "hunt3r2"
envv ".env.local value" "local-0nly-value" "local-0nly-value"
ml=$(sed -n 's/^\([A-Za-z0-9]\{30\}\)$/\1/p' "$P/.env")
envv ".env: a line of a multi-line value" "body $ml" "$ml"
same ".env: a short value that is not a secret (PORT, NODE_ENV)" "listen on 3000 when NODE_ENV is test"
chmod 000 "$P/.env"
if [ -r "$P/.env" ]; then echo "ok - .env unreadable: skipped, running as root"; else
  o=$(printf 'plain text\n' | so_scrub "$P" 2>&1); rc=$?
  yes_ ".env unreadable: the scrubber fails" [ "$rc" -ne 0 ]
  eq ".env unreadable: and prints nothing" "" "$o"
fi
chmod 600 "$P/.env"

# ---- the gate
. "$SOLUTION/lib/gate.sh"
P=$(new_project); STASH="$TMPDIR/say-once-gate"
printf 'X_TOKEN=gate-secret-value\n' > "$P/.env"
printf 'first gate-secret-value\n' | so_put "test file" "$P/.say-once/a.md"
eq "gate: writes scrubbed" "first [redacted]" "$(cat "$P/.say-once/a.md")"
printf 'second\n' | so_put "test file" "$P/.say-once/a.md" append
eq "gate: append keeps what was there" "$(printf 'first [redacted]\nsecond')" "$(cat "$P/.say-once/a.md")"
yes_ "gate: a hit goes to the health log, by name" grep -q 'test file: .*X_TOKEN' "$P/.say-once/health.md"
no_ "gate: the health log holds no value" grep -q 'gate-secret-value' "$P/.say-once/health.md"
no_ "gate: refuses a file outside the project and the stash" sh -c ". '$SOLUTION/lib/json.sh'; . '$SOLUTION/lib/scrub.sh'; . '$SOLUTION/lib/gate.sh'; P='$P'; STASH='$STASH'; echo x | so_put t '$TMPDIR/elsewhere.md'"
no_ "gate: nothing written outside" [ -e "$TMPDIR/elsewhere.md" ]
no_ "gate: refuses a file name that holds a secret" sh -c ". '$SOLUTION/lib/json.sh'; . '$SOLUTION/lib/scrub.sh'; . '$SOLUTION/lib/gate.sh'; P='$P'; STASH='$STASH'; echo x | so_put t '$P/.say-once/gate-secret-value.md'"
no_ "gate: and writes nothing" [ -e "$P/.say-once/gate-secret-value.md" ]
yes_ "gate: the health log says why, without the value" sh -c "grep -q 'file name' '$P/.say-once/health.md' && ! grep -q 'gate-secret-value' '$P/.say-once/health.md'"
printf '' | so_put "test file" "$P/.say-once/empty.md"
no_ "gate: no empty file" [ -e "$P/.say-once/empty.md" ]
chmod 000 "$P/.env"
if [ ! -r "$P/.env" ]; then
  printf 'third\n' | so_put "test file" "$P/.say-once/a.md" append
  no_ "gate: scrubber failure writes nothing" grep -q third "$P/.say-once/a.md"
  yes_ "gate: and the health log says so" grep -q 'test file: not written' "$P/.say-once/health.md"
fi
chmod 600 "$P/.env"
eq "gate: no temp file left" "" "$(find "$P" "$STASH" -name '*.tmp*' 2>/dev/null)"

# ---- one gate: nothing in solution/ writes to the project or the stash but the gate
w=$(grep -nE '>>? *"?\$(P|STASH)|>>? *"\$f"|(^|[^a-z_])(cp|tee|mv) ' "$SOLUTION"/hooks/say-once "$SOLUTION"/lib/*.sh | grep -v '^[^:]*/lib/gate.sh:' | grep -vE ':[0-9]+: *#')
eq "one gate: no other write to the project or the stash" "" "$w"
