# Sourced by every *.test.sh. Prints "ok - name" or "not ok - name"; tests/run counts them.
SOLUTION=${SOLUTION:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
HOOK="$SOLUTION/hooks/say-once"

eq() {  # eq NAME EXPECTED ACTUAL
  if [ "$2" = "$3" ]; then echo "ok - $1"; else
    echo "not ok - $1"
    printf '    expected: [%s]\n    actual:   [%s]\n' "$2" "$3"
  fi
}
yes_() {  # yes_ NAME COMMAND...   passes when the command exits 0
  local n=$1; shift
  if "$@" >/dev/null 2>&1; then echo "ok - $n"; else echo "not ok - $n"; fi
}
no_() {  # no_ NAME COMMAND...     passes when the command exits non-zero
  local n=$1; shift
  if "$@" >/dev/null 2>&1; then echo "not ok - $n"; else echo "ok - $n"; fi
}
has() { printf '%s' "$1" | grep -qE -- "$2"; }   # has TEXT ERE

new_project() {  # a fresh, empty project folder
  mktemp -d "$TMPDIR/proj.XXXXXX"
}
# hook EVENT JSON: runs the hook as Claude Code would, in project $P
hook() {
  printf '%s' "$2" | (cd "$P" && CLAUDE_PROJECT_DIR="$P" /bin/bash "$HOOK" "$1")
}
# json_q TEXT: TEXT as a JSON string, quotes included (tests only; the plugin has its own)
json_q() {
  printf '"%s"' "$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/	/\\t/g' | awk 'NR>1{printf "\\n"} {printf "%s", $0}')"
}
