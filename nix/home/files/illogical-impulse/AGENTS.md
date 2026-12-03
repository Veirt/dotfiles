# Quickshell

- Read [the Quickshell verification skill](../../../../.agents/skills/verify-quickshell/SKILL.md).
- Edit in a separate worktree; never edit a checkout listed as the running shell's config by `qs-triage`.
- Use `qs-dev` for the baseline and candidate. Never launch candidate QML on the host display, activate Home Manager, or kill/restart the live shell or Mango during agent development.
- Report the exact failing action, exit status, evidence directory, and what is not covered. A passing sidebar smoke test is not proof of a chat fix.
