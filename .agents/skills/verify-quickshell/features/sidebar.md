# Left sidebar

## Sub-features
Open the sidebar, close it, and retain working Quickshell event dispatch.

## How to get to it (user POV)
In Mango, release the Super key to toggle the sidebar. Escape dismisses the attached panel when it has focus.

## Driving it with qs-dev
Run the default launch command in the [skill](../SKILL.md). It uses the shell's `sidebarLeft` IPC and checks `closed.png`, `opened.png`, `closed-again.png`, and `ipc-after.txt`.

## Gotchas
The harness drives the sidebar through the same IPC surface as the Mango binding, not the physical keybind or Mango-specific focus and monitor behavior.
