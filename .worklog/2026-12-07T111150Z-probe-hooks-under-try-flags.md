**Their words:**
That's great. The final round runs the plugin like try plugin does. No user settings, no auto memory, only the project and my plugin. This is the point as well. So my hooks have to work with exactly those flags. My test project is in the lab app. Write throwaway probes in solution folder and run them there with those flags. Headless where possible. First question. So do the plugins hooks run? Can they write the file inside the project? And which one interpreters? So the find, Node, Python 3, Bash, JQ. My design has a hook doing the writing, so this decides everything as you understand.

**What I did:**
I wrote a throwaway probe: solution/hooks/hooks.json wiring SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, PostToolUseFailure, Stop and SessionEnd to solution/probe/probe.sh (plain bash and sed, no other dependency). claude plugin validate passed with warnings. I ran claude -p in nsit-lab/app with the exact try-plugin flags and env, and unset the plugin env vars that the shell I run in inherits. My first run failed because the prompt was parsed as an --allowedTools value; I moved it after `--`. On the second run all seven events fired, every one wrote a file into the project's .say-once-probe/ and into CLAUDE_PLUGIN_DATA, and the SessionStart stdout marker reached the model. In the hook's environment bash 3.2, node 24, python3 3.14, jq 1.7.1 and git were all found and all three of jq, node and python parsed the hook's stdin JSON. Claude Code also warned that its sign-in ends between 8 and 11 Dec.

**Files changed:** solution/hooks/hooks.json, solution/probe/probe.sh (both throwaway, not committed)

**Where it stands:** done; interactive mode not probed yet.
