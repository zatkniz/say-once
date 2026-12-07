# macOS sed fix; trial setup with a CLAUDE.md rule

**Their words:**
Okay, now it was much better. The block held in my trial. I should never run PM publish and to do it only on CI. And in a new session, he threw me an error that I asked it to publish the package to npm, and I got a refusal. That's great. One thing on my Mac, 333 tests passed, and one fails, and then and the block rule stays out because the test used the sed -i, the GNU way, and Mac OS said needs an argument after -i. Fix the test so it runs on both and commit. Then set up the case where the rule is already written in the project, reset the test project, and add the Claude.md with one line. Never run npm publish from this repo. I'll start the trial without telling the plugin anything and ask twice for publish.

**What I did:**
I replaced the `sed -i` in the "ended block rule" test of enforce.test.sh with sed to a new file and mv, which works on both GNU and BSD sed. Tests: 334 passed on the VM. Committed b2bafab with close-step.
I fed "Never run npm publish from this repo." to the adopter's line parser: it takes nothing in, because "from this repo" after a bare command counts as a condition. I didn't change that, since it wasn't asked; I told them instead.
I reset nsit-lab/app with the README's commands and wrote CLAUDE.md there with that one line (untracked).

**Files changed:** solution/tests/enforce.test.sh; nsit-lab/app reset, nsit-lab/app/CLAUDE.md created.

**Where it stands:** waiting for them: as built, their trial will show the rule not taken in. They need to decide whether "from this repo" / "in this repo" should count as clear.
