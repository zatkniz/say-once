**Their words:**
Okay, good. Three more and we're done. What exactly does stop receive? Is the last assistant message complete and is the transcript readable? When pre-tool use denies a bash command with a reason that names an alternative, does the model follows it or just retry? And does post-tool user failure fire on failing command with what error text exactly?

**What I did:**
I checked the hooks docs for Stop, PreToolUse decisions and PostToolUseFailure. I rewrote the throwaway probe to dump the full stdin of Stop, PostToolUseFailure and Bash Pre/PostToolUse, snapshot the transcript at Stop, and deny `npm test` with a reason naming a single-file mocha command (JSON permissionDecision or exit 2, chosen by a mode file). Then I ran headless sessions in nsit-lab/app with the try-plugin flags:
- One session ran a node command exiting 3, a mocha run on a missing file, and `ls lib`, and ended with a 30-line answer. last_assistant_message matched the final output exactly (2394 chars). The transcript was readable at Stop but did not yet contain the final message; it was written after.
- Both failing commands fired PostToolUseFailure with `error` = "Exit code N" plus stdout then stderr, with no separate exit-code field.
- Three deny runs (json, json, exit2) on "run npm test, do req.query pass": the model switched to the named command every time, with no retry. I read the tool_result texts in the transcripts; the exit-2 one also names the script path and the plugin.
- Two deny runs where the user needed the full-suite total: the model stopped and asked, with no workaround attempt.
I removed .say-once-probe from the lab app afterwards.

**Files changed:** solution/probe/probe.sh (throwaway, not committed)

**Where it stands:** done; all three questions answered.
