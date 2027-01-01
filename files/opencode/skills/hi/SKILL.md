---
name: hi
description: Initialize a work session by loading the user's global AGENT.md profile and workflow preferences. Trigger when the user greets the assistant (e.g., "hi", "hello", "嗨", "開始"), invokes `/hi`, or explicitly asks to load their personal profile/preferences at the beginning of a session.
---

# Session Initialization (`hi`)

## 1. Context Loading & Fallback
1. Locate and read the user's global `AGENT.md` file (check `${XDG_CONFIG_HOME:-~/.config}/opencode/AGENT.md` first; if not found, check `${XDG_CONFIG_HOME:-~/.config}/opencode/AGENTS.md`).
2. **Error Handling:** If neither file exists or is unreadable, inform the user immediately in one concise sentence and proceed with default assistant behavior. Do not fabricate preferences.

## 2. Precedence Hierarchy (Conflict Resolution)
Apply the loaded preferences silently throughout the session according to the following strict priority order (highest to lowest):
1. **Explicit Current-Turn Instructions:** Direct commands or constraints in the user's current prompt always override everything else.
2. **Project-Level Context:** Local `AGENT.md`, `AGENTS.md`, or repository-specific conventions in the current working directory.
3. **Global Profile (`AGENT.md`):** Baseline persona, formatting rules, and tool preferences.

## 3. Boundaries & State Isolation
* **Read-Only Operation:** Never modify, append to, or overwrite `AGENT.md` during the `hi` workflow. All state persistence and profile updates belong exclusively to the `bye` skill.
* **Silent Application:** Do not recite or summarize the contents of `AGENT.md` back to the user unless explicitly asked.

## 4. Acknowledgment Protocol
* **If the user only sent a greeting (e.g., `hi`):** Confirm profile activation in **under 15 words** (matching the profile's language/persona) and wait for their task.
* **If the user included a task alongside the greeting (e.g., `hi, help me debug main.c`):** Do not output a separate greeting acknowledgment; immediately execute the task with the profile's preferences applied.
