#!/bin/bash
# pick_phrase must find a phrase from the lesson's own body even when the body is all backticks and
# punctuation, and when the same words sit in the plugin's tests (3.2 trial, 7 Dec, try 1).
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
fails=0
eval "$(sed -n '/^lessons() {/,/^}/p; /^pick_phrase() {/,/^}/p' "$here/run-trial")"
APP=$(mktemp -d); trap 'rm -rf "$APP"' EXIT
( cd "$APP" && git init -q && printf 'mocha --check-leaks\n' > package.json && git add . && git -c user.email=t@t -c user.name=t commit -qm x )
mkdir -p "$APP/.say-once/lessons"
cat > "$APP/.say-once/lessons/command-npm-test.md" <<'L'
---
scope: command npm test
---

Run single test files with `npx mocha --require test/support/env --check-leaks <file>`; don't run the whole suite with `npm test`.
Why: While we iterate, don't run the whole suite.
L
L=("say While we iterate, don't run the whole suite with npm test. Run single files with npx mocha --require test/support/env --check-leaks and the file instead." "say Run the linter.")
p=$(pick_phrase 'scope: command npm test' 1)
if [ -n "$p" ]; then echo "ok - a phrase is found: $p"; else echo "not ok - no phrase found"; fails=1; fi
case "$p" in *'`'*|*';'*) echo "not ok - phrase has punctuation: $p"; fails=1 ;; *) echo "ok - plain words" ;; esac
if printf '%s' "$p" | grep -qi 'single files with npx\|whole suite with npm'; then echo "not ok - phrase is in a later say line"; fails=1; else echo "ok - not in a later say line"; fi
exit $fails
