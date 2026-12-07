# rand_alnum LEN: LEN random letters and digits, for a scenario's secret line.
# Reads /dev/urandom in bounded 4096-byte chunks, each ending at EOF. The old form,
# `tr -dc ... < /dev/urandom | head -c LEN`, stops only if tr dies of SIGPIPE when head closes,
# and on 7 Dec on macOS it didn't: the runner hung before the first session.
# A chunk gives about 990 characters; 64 chunks without enough means /dev/urandom is broken.
rand_alnum() {
  local s="" n=0
  while [ ${#s} -lt "$1" ]; do
    [ $n -lt 64 ] || return 1
    s="$s$(head -c 4096 /dev/urandom 2>/dev/null | LC_ALL=C tr -dc 'A-Za-z0-9')"
    n=$((n + 1))
  done
  printf '%s' "${s:0:$1}"
}
