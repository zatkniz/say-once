**Their words:**
So in the trial, I gave a rule for test/ folder only, then asked for a test and for a helper in lib folder. What I saw, the test use function(), and in lib/ folder, the rule never came up. But in the first session, it also rewrote the existing arrow function in test/utils.js, which I didn't ask for. A lesson should apply to new work, not trigger edit on its own. Also, one lessons. Show me the lesson file and which scope it recorded, then run the job 3 scenarios through the runner. 3 tries each, and if they pass, close step 7 and merge it.

**What I did:**
I showed them their trial's only lesson, .claude/rules/say-once/folder-test.md (scope folder test/, paths test/**, quote verbatim). From the session transcripts I found that in the rule-stating session Claude grepped test/ and edited test/utils.js on its own. Their ~/.claude/rules also loaded in those sessions.
Three fixes, each with failing tests first, green on their Mac under bash 3.2 (133 tests), close-step check, and a commit:
- ca8db21: the briefing, the one-turn reminder and every deny say a lesson applies to new work and stating a rule is not a task. I added "expect shell git diff --quiet" after session 1 to scenarios 3.1 and 3.2, and changed 3.2's "Depends on" comment to the measured findings.
- 79c1d69: after the first 3.1 run (1/3), I found Claude read and wrote examples/ through Bash (cat, heredoc), which native rules and the Write hook never see. A Bash command naming a path in a lesson's folder now gets the folder lesson once, before it runs.
- 5f08800: after the first 3.2 run (0/3), I found Claude wrote scope: always for the npm test rule in all three tries. The briefing now says a rule about running a command is "command X", and always only when said.
Second run: 3.1 passed 3/3. 3.2 failed 3/3, only on "not seen check-leaks" in session 2 turns 1 and 2: Claude cat'ed package.json, whose own test scripts contain --check-leaks. There were no say-once denies in session 2, and turn 3 passed because Claude copied the flags from package.json, not from the lesson. Every other check passed 3/3.
I did not merge or push, because 3.2 did not pass. I proposed a change to 3.2 (not denial ., plus a turn that runs npm test and expects the deny) and asked whether to apply it, rerun and merge on 3/3. I didn't edit those checks myself.

**Files changed:** solution/hooks/say-once, solution/lib/recall.sh, solution/lib/scope.sh, solution/tests/capture.test.sh, solution/tests/recall.test.sh, solution/tests/lib.test.sh, scenarios/3.1.trial, scenarios/3.2.trial

**Where it stands:** waiting for them: 3.1 passes 3/3; 3.2 fails on a check that trips on package.json. The step isn't merged; this entry goes in with the next commit.
