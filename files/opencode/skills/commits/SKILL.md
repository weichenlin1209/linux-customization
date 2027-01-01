---
name: commit
description: Use when the user asks to split, group, categorize, or commit changes as separate feature or fix commits; preserve unrelated working-tree changes and verify every staged diff.
---

# Categorized Git Commits

Create a clear commit for each logically separate feature, fix, or maintenance category while preserving unrelated work in the repository.

## Workflow

1. **Confirm authorization.** Only create commits when the user explicitly asks for a commit. If they request categorized commits, proceed with separate commits without asking them to approve each one unless the grouping or scope is unclear.
2. **Inspect repository state before staging.** Review `git status --short`, `git diff`, `git diff --cached`, and `git log --oneline -10`. Treat all existing modifications and staged changes as potentially user-owned. Do not assume they belong to the requested work.
3. **Classify changes.** Group related edits by user-visible feature or purpose. Keep unrelated changes in separate commits or out of the requested commits. If a file contains multiple categories, record which lines belong to each category.
4. **Stage one category at a time.** Use explicit paths only when every change in those files belongs to that category. For mixed files, stage only the intended hunks with a precise cached patch; preserve the unstaged hunks. Avoid broad staging such as `git add -A` and `git commit -a`. Do not discard, overwrite, or reset user changes. If existing staged changes cannot be cleanly excluded, stop and clarify before committing.
5. **Review the staged commit.** Before each commit, inspect `git diff --cached`, run `git diff --cached --check`, and confirm the staged content contains only the intended category. Also check that changes meant for later commits remain unstaged.
6. **Run appropriate checks.** Run the project's relevant build or tests before committing source changes. If the exact working tree has already passed the appropriate checks and has not changed since, do not rerun them unnecessarily.
7. **Commit categories separately.** Follow the repository's recent commit-message style. Use one concise message per category. Do not amend commits, push, or perform other remote operations unless explicitly requested.
8. **Verify completion.** Review the new commit hashes and messages with `git log`, then check `git status --short`. Report each commit and clearly identify any unrelated or intentionally uncommitted changes left in the worktree.

## Safeguards

- Preserve pre-existing staged and unstaged work; never silently fold it into a requested commit.
- Never commit secrets or files unrelated to the requested categories.
- If a hook rejects a commit, fix the issue and make a new commit; do not amend the rejected commit.
- Do not claim success until the commits and final repository status have been verified.
