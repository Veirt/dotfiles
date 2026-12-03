---
name: verify-quickshell
description: Verify the Illogical Impulse Quickshell sidebar and triage freezes on Mango without driving the live desktop.
---

# Quickshell: preview and freeze triage

## Launch, doctor, and drive

From the agent's dotfiles worktree root, on x86_64 Linux:

~~~bash
nix develop ./nix#quickshell --no-write-lock-file --command nix/home/files/illogical-impulse/qs-dev
~~~

Requires Nix, Git, Bash, GNU coreutils, host `bwrap` with user namespaces, and `dbus-run-session`. The flake pins Quickshell/Qt, headless Sway, and grim. The command refuses to fall back to the desktop if the sandbox fails. To test another candidate, pass the path to its `ii` directory after `qs-dev`. Do not edit a candidate while its run is in progress.

The runner starts with a private HOME, runtime, network and D-Bus session, no GPU or host Wayland sockets, and Quickshell file watching disabled. The `sidebarLeft` IPC target is the readiness signal. The check opens and closes the sidebar and verifies both an observable screen change and continued IPC responsiveness. See the [sidebar journey](features/sidebar.md).

## Evidence and cleanup

The runner prints `.artifacts/quickshell/run.*` and exits nonzero on failure, including `124` for a timed-out action. Start with `driver.log` (the first failing action), `qs.log`, `sway.log`, screenshots, and `threads.txt` when the candidate still exists. The 35-second run budget starts after Nix setup. Its PID namespace reaps preview processes on exit and clears scratch state; evidence stays. There are no hard CPU/memory caps, so keep heavy stress experiments in a VM.

This is a sidebar smoke test. It does not cover two chat turns, the live Sophia process, a hardware renderer, or Mango's input/focus integration. Reproduce the exact user journey before claiming a fix. For chat, distinguish submitting a second message from opening another saved chat; capture the input, when it freezes, and whether shell IPC still answers. Use a disposable Mango VM if the failure needs real compositor integration.

## Freeze triage

From another terminal, SSH session, or text VT if the desktop is unresponsive:

~~~bash
nix/home/files/illogical-impulse/qs-triage        # list instances and config paths
nix/home/files/illogical-impulse/qs-triage PID    # substitute the exact Quickshell PID
~~~

The helper is read-only and leaves private logs, process snapshots, and IPC status in `.artifacts/quickshell/triage.*`. Redact private data before sharing.

- **PID alive, IPC exits 124:** Quickshell did not answer. Compare the main thread's CPU time and wait channel across snapshots. Rising CPU suggests a busy event loop or render churn; a stable wait channel suggests blocking, not a proven deadlock. For a repeatable isolated hang, capture debugger stacks; don't weaken host ptrace policy. Use [Qt's QML Profiler](https://doc.qt.io/qtcreator/creator-qml-performance-monitor.html) for expensive bindings or JavaScript.
- **IPC answers, chat stuck:** check whether Sophia received the request, whether it emitted a terminal event, and whether the view received or rendered the reply. Do not equate responsive IPC with a working view.
- **Other Wayland clients also frozen:** collect Mango/graphics evidence from SSH or a VT. Don't guess that a Quickshell restart will fix it.

Collect evidence before recovery. Do not `pkill` or restart Mango from an agent. If a restart is authorized, verify the exact non-lock Quickshell instance first; relaunch a known-good wrapper from inside the Mango session or relog.

## Promotion is not development

The new launcher defaults to a Nix-store config. This takes effect only after the operator activates the new Home Manager generation and starts a new Mango session. Run `qs-triage` and confirm the new instance's config is under `/nix/store/`. Until then use a separate worktree: the currently listed checkout may still be watched. Review all changes before switching Home Manager, record the previous generation with `home-manager generations`, and keep a known-good config available before promoting. An older launcher that reads mutable Git files is not an immutable rollback.
