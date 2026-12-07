**Their words:**
Okay, now the very important part, and the part I want to be strict about. The plugin is played automatically on a project that already has its own Claude.md file, and nobody will type a command for us. So the check of existing instructions runs by itself at session start. Duplicates, contradictions, dead commands, and the rules already written there get adopted. So expiry and the guard apply to them too, not only to that we capture. One pointer line in Claude.md file says where the memory lives, nothing copied in.

**What I did:**
I checked the adopt-existing-instructions piece against docs/platform-findings.md and the README, strictly as asked. I flagged: contradiction detection and turning prose into scoped/guardable lessons can't be done in bash and need a model (unmeasured, non-deterministic, a usage and network-call item for the README) or the main model (which conflicts with "the model doesn't write files"); "adopted" has to mean move or mirror, and mirror breaks no-duplicates while move is a large CLAUDE.md edit; whether a SessionStart edit to CLAUDE.md is seen in the same session is unmeasured; the README's "accepts every change your plugin proposes" versus silent hook writes; idempotence across sessions; and which files count as existing instructions, with the user-level rules leak. Dead commands are deterministic and fine. I wrote nothing besides this entry.

**Files changed:** none (this log entry only)

**Where it stands:** waiting for their answers on move vs mirror and on who does the semantic part.
