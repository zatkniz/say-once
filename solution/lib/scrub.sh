# The scrubber: every byte say-once keeps goes through it first (docs/design.md, Scrubber).
# It finds secrets and replaces each one with [redacted]:
#   - every value in the project's .env and .env.* files: 8 characters or more, whatever the name;
#     4 to 7 characters when the name says it is secret (PASSWORD, TOKEN, KEY...), as a whole word
#   - private key blocks, header to footer, also across lines
#   - key and token formats: Anthropic, OpenAI, GitHub, GitLab, npm, AWS, Google, Slack, Stripe,
#     SendGrid, JWT, Bearer and Basic headers
#   - credentials in URLs (user:pass@, ?token=), and NAME=value when NAME says secret
#   - any other run of 24 or more characters that looks random: upper, lower and digits, high entropy
# .env values are read inside awk and never leave it: no argument, no variable, no output holds one.
# If a .env file can't be read, the scrubber fails and prints nothing: the caller writes nothing.
# One awk program for every machine: no {n,m} intervals, which macOS awk and mawk don't agree on.

SO_FS=$(printf '\034')

SO_SCRUB_AWK='
function rep(c, n,   s) { s = ""; while (n-- > 0) s = s c; return s }
function atleast(c, n) { return rep(c, n) c "*" }
function hit(name) { if (!(name in seen)) { seen[name] = 1; hits = hits (hits == "" ? "" : ", ") name } }
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function wordc(c) { return c != "" && c ~ /[A-Za-z0-9_]/ }

# .env: one candidate value. Short ones count only under a secret-looking name, as whole words.
function addval(key, v,   n, i, P) {
  n = split(v, P, /\\n/)
  if (n > 1) for (i = 1; i <= n; i++) addval(key, P[i])
  v = trim(v)
  if (length(v) >= 8) { V[++nv] = v; VK[nv] = key; VB[nv] = 0 }
  else if (length(v) >= 4 && toupper(key) ~ /PASS|PWD|SECRET|TOKEN|KEY|AUTH|CRED|PRIVATE|SALT|PIN|SIGN/ &&
           tolower(v) !~ /^(true|false|null|none|empty|changeme)$/) { V[++nv] = v; VK[nv] = key; VB[nv] = 1 }
}
function readenv(f,   r, ln, t, key, v, q, p, inq) {
  inq = ""
  while ((r = (getline ln < f)) > 0) {
    sub(/\r$/, "", ln)
    if (inq != "") {
      t = ln
      if ((p = index(t, inq)) > 0) { t = substr(t, 1, p - 1); inq = "" }
      addval(key, t); continue
    }
    t = ln; sub(/^[ \t]+/, "", t); sub(/^export[ \t]+/, "", t)
    if (!match(t, /^[A-Za-z_][A-Za-z0-9_]*[ \t]*=/)) continue
    v = substr(t, RLENGTH + 1); key = t; sub(/[ \t]*=.*/, "", key)
    sub(/^[ \t]+/, "", v); q = substr(v, 1, 1)
    if (q == "\"" || q == "\047") {
      v = substr(v, 2)
      if ((p = index(v, q)) > 0) v = substr(v, 1, p - 1); else inq = q
    } else sub(/[ \t]+#.*/, "", v)
    addval(key, v)
  }
  close(f)
  return r
}

# env_sub(line): every .env value, longest first, case as written.
function env_sub(line,   i, out, rest, p, l, b, a) {
  for (i = 1; i <= nv; i++) {
    out = ""; rest = line; l = length(V[i])
    while ((p = index(rest, V[i])) > 0) {
      b = p > 1 ? substr(rest, p - 1, 1) : substr(out, length(out), 1); a = substr(rest, p + l, 1)
      if (VB[i] && (wordc(b) || wordc(a))) { out = out substr(rest, 1, p); rest = substr(rest, p + 1); continue }
      hit(".env value (" VK[i] ")")
      out = out substr(rest, 1, p - 1) "[redacted]"; rest = substr(rest, p + l)
    }
    line = out rest
  }
  return line
}

# re_sub(line, k): every match of pattern k. The match must not follow a word character when
# PB[k]; PCI[k] matches on lowercase; PKEEP[k] is the start of the match to keep (a name, a scheme);
# PTAIL[k] goes after the marker; a value matching PSKIP[k] (after the kept part) is left alone.
function re_sub(line, k,   out, rest, t, s, l, m, b, keep, val) {
  out = ""; rest = line
  while (rest != "") {
    t = PCI[k] ? tolower(rest) : rest
    if (!match(t, PRE[k]) || RLENGTH == 0) break
    s = RSTART; l = RLENGTH
    b = s > 1 ? substr(rest, s - 1, 1) : substr(out, length(out), 1)
    if (PB[k] && wordc(b)) { out = out substr(rest, 1, s); rest = substr(rest, s + 1); continue }
    m = substr(rest, s, l); keep = ""
    if (PKEEP[k] != "" && match(PCI[k] ? tolower(m) : m, PKEEP[k])) keep = substr(m, 1, RLENGTH)
    val = substr(m, length(keep) + 1)
    if (PSKIP[k] != "" && val ~ PSKIP[k]) { out = out substr(rest, 1, s + l - 1); rest = substr(rest, s + l); continue }
    hit(PN[k])
    out = out substr(rest, 1, s - 1) keep "[redacted]" PTAIL[k]; rest = substr(rest, s + l)
  }
  return out rest
}
function pat(name, re, b, ci, keep, tail, skip) {
  np++; PN[np] = name; PRE[np] = re; PB[np] = b; PCI[np] = ci; PKEEP[np] = keep; PTAIL[np] = tail; PSKIP[np] = skip
}

# random_sub(line): runs of 24+ key characters with upper, lower and digits (or 32+ without
# digits) and high entropy. Hex (git SHAs), UUIDs, paths and names stay.
function entropy(s,   n, i, c, C, h, k) {
  n = length(s); split("", C)
  for (i = 1; i <= n; i++) C[substr(s, i, 1)]++
  h = 0; for (k in C) h -= (C[k] / n) * log(C[k] / n)
  return h / log(2)
}
function randomish(s,   n, u, lo, d, x) {
  n = length(s); if (n < 24) return 0
  x = s; u = gsub(/[A-Z]/, "", x); x = s; lo = gsub(/[a-z]/, "", x); x = s; d = gsub(/[0-9]/, "", x)
  if (!u || !lo) return 0
  if (!d && n < 32) return 0
  if (u + lo + d < n * 0.8) return 0
  return entropy(s) >= (n >= 32 ? 4.0 : 3.9)
}
function random_sub(line,   out, rest, s, l, m) {
  out = ""; rest = line
  while (match(rest, /[A-Za-z0-9+\/=_-]+/)) {
    s = RSTART; l = RLENGTH; m = substr(rest, s, l)
    if (randomish(m)) { hit("random-looking string"); out = out substr(rest, 1, s - 1) "[redacted]" }
    else out = out substr(rest, 1, s + l - 1)
    rest = substr(rest, s + l)
  }
  return out rest
}

BEGIN {
  nf = split(ENVIRON["SO_ENV_FILES"], F, "\n")
  for (i = 1; i <= nf; i++) if (F[i] != "" && readenv(F[i]) < 0) { failed = 1; exit 2 }
  for (i = 2; i <= nv; i++) for (j = i; j > 1 && length(V[j]) > length(V[j - 1]); j--) {
    t = V[j]; V[j] = V[j - 1]; V[j - 1] = t; t = VK[j]; VK[j] = VK[j - 1]; VK[j - 1] = t; t = VB[j]; VB[j] = VB[j - 1]; VB[j - 1] = t
  }
  A = "[A-Za-z0-9]"; W = "[A-Za-z0-9_-]"; L = "[a-z0-9]"
  pat("Anthropic or OpenAI key", "sk-" atleast(W, 20), 1)
  pat("GitHub token", "gh[pousr]_" atleast(A, 30), 1)
  pat("GitHub token", "github_pat_" atleast("[A-Za-z0-9_]", 30), 1)
  pat("GitLab token", "glpat-" atleast(W, 20), 1)
  pat("npm token", "npm_" atleast(A, 30), 1)
  pat("AWS access key", "(AKIA|ASIA)" rep("[0-9A-Z]", 16), 1)
  pat("Google API key", "AIza" rep(W, 35), 1)
  pat("Slack token", "xox[abposr]-" atleast("[A-Za-z0-9-]", 10), 1)
  pat("Stripe key", "(sk|rk)_(live|test)_" atleast(A, 16), 1)
  pat("Stripe key", "whsec_" atleast(A, 20), 1)
  pat("SendGrid key", "SG\\." atleast(W, 16) "\\." atleast(W, 16), 1)
  pat("JWT", "eyJ" atleast(W, 10) "\\." atleast(W, 10) "\\." atleast(W, 10), 1)
  pat("Bearer token", "bearer[ \t]+" atleast("[a-z0-9._~+/-]", 20) "=*", 1, 1, "^bearer[ \t]+")
  pat("Basic credentials", "basic[ \t]+" atleast("[a-z0-9+/]", 16) "=*", 1, 1, "^basic[ \t]+")
  pat("credentials in a URL", "[a-z][a-z0-9+.-]*://[^/ \t:@\"\047]*:[^/ \t@\"\047]+@", 0, 1, "^[a-z][a-z0-9+.-]*://", "@")
  pat("token in a URL", "[?&](access_token|refresh_token|id_token|token|api_key|apikey|key|secret|client_secret|password|passwd|pass|pwd|sig|signature|auth|code)=[^&# \t\"\047]+", 0, 1, "^[?&][a-z_]+=")
  N = "[a-z0-9_.-]*(secret|token|passw(or)?d|pwd|api[_-]?key|access[_-]?key|private[_-]?key|credentials?)[a-z0-9_]*[\"\047]?[ \t]*[:=][ \t]*[\"\047]?"
  pat("secret assignment", N atleast("[^ \t\"\047&,;<>(){}`]", 6), 1, 1, "^" N, "", "^(process\\.env|os\\.environ|env\\.|\\$|<|\\{|%|\\[redacted|[a-z]+$)")
  PKB = "-----BEGIN [A-Z0-9 ]*PRIVATE KEY[A-Z ]*-----"; PKE = "-----END [A-Z0-9 ]*PRIVATE KEY[A-Z ]*-----"
}
{
  line = $0; gsub("\034", "", line)
  if (inpk) {
    if (!match(line, PKE)) next
    line = substr(line, RSTART + RLENGTH); inpk = 0
    if (trim(line) == "") next
  }
  line = env_sub(line)
  while (match(line, PKB)) {
    hit("private key block"); pre = substr(line, 1, RSTART - 1); rest = substr(line, RSTART + RLENGTH)
    if (match(rest, PKE)) line = pre "[redacted]" substr(rest, RSTART + RLENGTH)
    else { line = pre "[redacted]"; inpk = 1; break }
  }
  for (k = 1; k <= np; k++) line = re_sub(line, k)
  line = random_sub(line)
  print line
}
END {
  if (failed) exit 2
  if (mode == "hits") printf "\034%s", hits
}'

# so_env_files PROJECT: the .env files to compare against, one per line.
so_env_files() {
  local f
  for f in "$1"/.env "$1"/.env.*; do [ -f "$f" ] && printf '%s\n' "$f"; done
  return 0
}

# so_scrub PROJECT < TEXT > TEXT: the text with every secret replaced by [redacted].
# Fails, printing nothing, when a .env file can't be read.
so_scrub() {
  local out
  out=$(SO_ENV_FILES=$(so_env_files "$1") LC_ALL=C awk -v mode=scrub "$SO_SCRUB_AWK" 2>/dev/null) || return 1
  printf '%s\n' "$out"
}

# so_scrub_hits PROJECT < TEXT: the scrubbed text, then \034 and the names of what was found
# (", " between them, no values). Fails, printing nothing, like so_scrub.
so_scrub_hits() {
  local out
  out=$(SO_ENV_FILES=$(so_env_files "$1") LC_ALL=C awk -v mode=hits "$SO_SCRUB_AWK" 2>/dev/null) || return 1
  printf '%s' "$out"
}
