# stream-events.awk: turns a Claude Code stream-json file into one event per line, tab-separated.
#
#   B <id> <command>          a Bash call
#   T <id> <tool> <path>      a Write, Edit, MultiEdit or NotebookEdit call
#   O <id>                    a tool result without error
#   E <id> <kind> <text>      a tool result with is_error. kind: failed (the command ran and exited
#                             non-zero, or exited 0 through a pipe with a failure line in its output:
#                             npm error, missing script, command not found), denied (a hook stopped it), error (anything else, such as
#                             a permission Claude Code itself refused)
#   R <text>                  a turn's final reply (the result message)
#   P <text>                  a permission denial reported by Claude Code, not by a hook
#   H <hook> <text>           a hook response event (with --include-hook-events)
#
# POSIX awk only (macOS awk, mawk, gawk). It walks each line character by character, tracks
# objects and strings, and looks at the innermost object that carries a tool_use or tool_result
# type, so it does not depend on key order. Strings are decoded with a length cap.

function jstr(s, p, max,    out, c, e, n, k) {
  out = ""; n = length(s); k = 0
  while (p <= n) {
    c = substr(s, p, 1)
    if (c == "\"") return out
    if (c == "\\") {
      p++; e = substr(s, p, 1)
      if (e == "n" || e == "t" || e == "r") c = " "
      else if (e == "u") { c = "?"; p += 4 }
      else c = e
    }
    if (k < max) { out = out c; k++ }
    else return out
    p++
  }
  return out
}

function getstr(o, key, max,    k, p) {
  k = "\"" key "\":\""
  p = index(o, k)
  if (!p) return ""
  return jstr(o, p + length(k), max)
}

# marked(text): the output says a command failed. Newlines are spaces here, so no ^ anchors.
function marked(t) {
  return t ~ /npm (error|ERR!) |[Mm]issing script|command not found|error Command ".*" not found|ERR_PNPM_|[Uu]nknown command/
}

function handle(obj, s0, d,    name, id, txt, kind, low) {
  if (d == 1) {
    if (index(obj, "\"type\":\"result\"")) { print "R\t" getstr(obj, "result", 6000); return }
    if (index(obj, "\"subtype\":\"permission_denied\"")) { print "P\t" substr(obj, 1, 400); return }
    if (index(obj, "\"subtype\":\"hook_response\"")) {
      print "H\t" getstr(obj, "hook_name", 200) "\t" getstr(obj, "output", 8000) " " getstr(obj, "stdout", 8000)
      return
    }
  }
  if (maxhit >= s0) return
  if (index(obj, "\"type\":\"tool_use\"")) {
    maxhit = s0
    name = getstr(obj, "name", 200); id = getstr(obj, "id", 200)
    if (name == "Bash") { cmd[id] = getstr(obj, "command", 4000); print "B\t" id "\t" cmd[id] }
    else if (name == "Write" || name == "Edit" || name == "MultiEdit" || name == "NotebookEdit")
      print "T\t" id "\t" name "\t" getstr(obj, "file_path", 1000) getstr(obj, "notebook_path", 1000)
    return
  }
  if (index(obj, "\"type\":\"tool_result\"")) {
    maxhit = s0
    id = getstr(obj, "tool_use_id", 200)
    txt = getstr(obj, "content", 600)
    if (txt == "") txt = getstr(obj, "text", 600)
    if (index(obj, "\"is_error\":true")) {
      low = tolower(txt)
      if (low ~ /^exit code/) kind = "failed"
      else if (low ~ /hook/) kind = "denied"
      else kind = "error"
      print "E\t" id "\t" kind "\t" txt
    } else if (index(cmd[id], "|") && marked(getstr(obj, "content", 8000) " " getstr(obj, "text", 8000)))
      # A pipe exits with its last command (tail), so a failure upstream shows only in the output.
      # The same lines the plugin reads (solution/lib/failure.sh, so_fail_marked).
      print "E\t" id "\tfailed\t" txt
    else print "O\t" id
  }
}

{
  line = $0; n = length(line)
  if (substr(line, 1, 1) != "{") next
  depth = 0; maxhit = 0; instr = 0
  for (i = 1; i <= n; i++) {
    c = substr(line, i, 1)
    if (instr) {
      if (c == "\\") i++
      else if (c == "\"") instr = 0
      continue
    }
    if (c == "\"") { instr = 1; continue }
    if (c == "{") { depth++; st[depth] = i; continue }
    if (c == "}" && depth > 0) {
      handle(substr(line, st[depth], i - st[depth] + 1), st[depth], depth)
      depth--
    }
  }
}
