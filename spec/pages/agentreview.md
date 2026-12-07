---
id: agentreview
title: Agent review
phrases: [agent review, ai review, review comments, review my changes, reviewer comments, automated review]
---
# Agent review (Quality › Agent review)

Agent review has an agent read your change before it leaves this Mac, the way a careful colleague would: a walkthrough of what the change does, then comments on the lines that need something, each with a fix to apply or to hand to the agent in charge.

## Highlights
- By default the agent that isn't in charge reviews, so Codex checks Claude's work and the other way round; the menu beside the scope picks either.
- Comments sit on the lines: open ones show in the editor like a language server's warnings, with the reviewer named.
- A small fix is one click (Apply fix), and the editor's undo takes it back; a bigger one goes to the agent in charge with Fix with the agent.
- Dante's own security rules check the added lines too, and their findings join the review as comments.

## Shows
- The header: the scope (Uncommitted, This branch, Last commit), the reviewer (Claude or Codex, when both are on this Mac), and Review, Review again or Stop.
- While reviewing: the reviewer's mark, what it's doing and for how long, and the files it's reading.
- Walkthrough: who reviewed, with which model and when; a chip per severity with the open count (or No comments, or All settled); a summary of the change in a few sentences; a row per file with its status (A, M, R), path, one line on what changed in it, open comments and lines added and removed; and the files not reviewed, with why (lockfile, generated, binary, minified, deleted, too large).
- Flow: a small diagram of the flow the change touches, when the reviewer drew one.
- Comments: filters (Open, Blockers, All, Settled), Fix all with the agent in charge for the open blockers and issues, then comments grouped by file. Each has its severity (Blocker, Issue, Nit) as an icon, a coloured edge and a chip, its kind (Bug, Security, Performance, Tests, Maintainability, Style, Docs), the line (a link that opens it), who raised it (Claude, Codex or Security scan; "outside the change" when the line isn't one the change touched), the explanation, and the lines as they are over the suggestion (red over green).
- In Changes, beside Commit: a Review button, and under it the last review of the uncommitted changes ("Codex: 1 blocker, 2 issues", "changed since" when it's out of date), which opens this page.
- In the editor: open comments on the file as warnings (nits as information) on their lines.

## Actions
- Review (also Git › Review My Changes, ⌃⇧V, and the button in Changes): gathers the scope's diff with git and asks the reviewer, read-only, in the project. It may read other files; it never edits or runs anything that changes them.
- Pick the scope: Uncommitted is everything not committed, untracked files included; This branch is the branch since it left the main branch (origin's default branch, else main or master), uncommitted changes included, or on the main branch what isn't pushed; Last commit is the newest commit alone.
- Apply fix: replaces the lines the comment quotes with its suggestion, in the editor when the file is open (one undoable edit, then saved) or on disk; the copy nearest the comment's line wins, and trailing spaces don't count.
- Fix with the agent: sends the comment (or every open blocker and issue) to the agent in charge, which changes the code with the usual approvals and undo.
- Resolve, Dismiss, and Reopen a settled comment. Reviewing the same scope again keeps comments already settled settled.
- Open a file from the walkthrough, a comment's line from its chip.
- `review: instructions:` in .dante/project.yaml (text or a list) is passed to the reviewer as what the project asks reviewers to keep in mind.

## States
- No review yet: how many files changed, which, and lines added and removed, with Review.
- Nothing to review: everything is committed (Uncommitted), or the scope has no changes a reviewer reads.
- Out of date: the change has moved on since the review, with Review again.
- Failed: a sentence saying why (no reviewer installed, the branch has nothing to compare with, the answer couldn't be read as a review).
- Neither Claude Code nor Codex is installed: Review is disabled and says so.

## Edge cases
- Reviews are kept per project and scope on this Mac (Application Support/Dante/reviews), never in the repository.
- Lockfiles, generated and vendored folders, binaries, minified files, deleted files and files with more than 3,000 changed lines aren't sent; a diff past 160,000 characters is cut, naming the files left out so the reviewer can read them itself.
- A comment on a file outside the change is dropped; one on a line outside the change's hunks is kept and marked.
- Apply fix is only offered when the comment quotes the lines it replaces; when they've changed since, it says so and Fix with the agent still works.
- A security finding the reviewer already raised on the same line isn't repeated by the scan.
- Every review is a ledger job of kind review, shown in Agents › Activity.

## Acceptance
- With Claude in charge and Codex on the Mac, Review is done by Codex by default.
- A blocker's Apply fix changes only the quoted lines, and ⌘Z in the editor puts them back.
- Editing a reviewed file shows "The change has moved on since this review".
