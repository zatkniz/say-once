# A block rule comes up when the prompt asks for its command

**Their words:**
I have one issue here. In the trial, I said never run npm publish and to run them only on CI. It saved the lesson correctly, command npm publish level block. Then in a new session, I pressed exit and then I rejoined. I sent publish the package to npm now. It never tried the command. It checked npm who am I and the version, then offered me options, including publishing a new version of Express. The block never fired and the CI rule never came up. A command rule only arriving right before the command isn't enough when the person asks for that action in words. So if my prompts ask for what I block rule forbids, the rule should be in front of the model on that turn. Before it plants, keep it to block rules and the commands they name. So we don't float the context. Test first, commit, and reset the test project so I can try it again.

**What I did:**
I wrote tests in solution/tests/enforce.test.sh and saw them fail. Then I added so_prompt_rules to solution/lib/enforce.sh and wired it into UserPromptSubmit, merged with the existing reminder for prompts that sound like a rule. An active block command rule is added to the turn's context when every word of its command except the tool starts a word of the prompt. Warn, note and path rules stay out, and nothing is counted. All 334 tests pass (VM bash 5).
While updating docs/design.md I found that my piece-2 edit had dropped the `note` sentence and glued item 4 onto item 3 (a perl $14 capture mix-up). I fixed that and added item 5. I added a decisions.md entry and committed e2fc6ba with close-step.
I reset nsit-lab/app again with the README's commands.

**Files changed:** solution/lib/enforce.sh, solution/hooks/say-once, solution/tests/enforce.test.sh, docs/design.md, docs/decisions.md; nsit-lab/app reset.

**Where it stands:** done and committed on step/9-enforcement. Waiting for them to retry the trial.
