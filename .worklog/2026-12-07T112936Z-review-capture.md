**Their words:**
Okay, let's capture. I don't want the model writing files itself. Each scenario runs 3 times and I need the same result. So the model phrases and the hook writes. It ends its replies with a small block and the stop hook checks the code to words really are in one of my messages before writing. The weak spot is that it forgets, especially for things said in passing. So a second net, a cheap pattern check on my message that reminds me for that turns only, and the instruction repeated after combustion. And if I say Maria agreed something, the lesson says Maria.

**What I did:**
I read "code to words" as quoted words and "combustion" as compaction. I checked the capture piece against docs/platform-findings.md. No direct contradiction; I flagged that the block must be in the final text after the last tool call (text between tool calls unmeasured), that getting their messages at Stop is better done from UserPromptSubmit's prompt than from transcript parsing (current prompt in transcript at Stop not checked, and bash 3.2 has no JSON parser) but that stash holds raw text and must not outlive the session, that UserPromptSubmit context delivery and compaction are both unmeasured, that a lesson written at Stop follows the mid-session loading rules, and that the quote check needs normalisation. I wrote nothing besides this entry.

**Files changed:** none (this log entry only)

**Where it stands:** waiting for their next piece.
