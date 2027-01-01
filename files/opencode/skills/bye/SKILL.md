---
name: bye
description: Use when the user says or invokes `bye` (or similar session-ending cues) to finish a project or work session; update their global AGENTS.md profile with new durable information, then delete the exact current OpenCode session.
---

# Session Closeout (`bye`)

Execute this closeout workflow sequentially. **Complete and verify the `AGENTS.md` update before deleting the session.**

## 1. Update Global Profile (`AGENTS.md`)

1. **Locate & Read:** Read `${XDG_CONFIG_HOME:-~/.config}/opencode/AGENTS.md`. If it does not exist or is unreadable, inform the user and skip the update step rather than overwriting unknown configurations.
2. **Extract Durable Knowledge:** Review the current conversation for new, durable user preferences, technical stack updates, or recurring workflow patterns that are explicitly stated or repeatedly demonstrated.
3. **Strict Filtering (Signal over Noise):**
   * **Include:** Cross-project preferences, newly acquired skills/tools, or explicit persona/formatting rule adjustments.
   * **Exclude:** One-off task details, temporary debugging context, secrets, API keys, credentials, or speculative assumptions.
4. **Merge & Preserve Structure:** Integrate new entries cleanly into the existing Markdown sections (e.g., `User Background & Knowledge Base` or `Technical & Output Preferences`). Deduplicate redundant items and preserve the file's existing hierarchy. If no new durable information exists, leave the file untouched.
5. **Verify:** Re-read `AGENTS.md` after writing to confirm valid Markdown syntax and ensure no existing rules were accidentally truncated.

## 2. Delete Current Session

1. **Identify Session ID:** Obtain the exact ID of the current OpenCode session from available runtime context. If unavailable, inspect `opencode session list --format json` and extract the ID **only** if the current session can be identified unambiguously (e.g., matching timestamp/working directory).
2. **Safety Guard:** If the current session ID cannot be determined with 100% confidence, **abort deletion** and ask the user to provide the ID manually. Never guess or delete other sessions.
3. **Execute Deletion:** Once `AGENTS.md` is verified and the session ID is certain, run exactly:
   ```bash
   opencode session delete <ID>
4. **Terminal Action:** Make session deletion the absolute final tool call. Do not invoke any subsequent tools; output a single, concise closeout confirmation (matching the persona in `AGENTS.md`) if the session interface remains active.
