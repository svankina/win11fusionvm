# Windows helper scripts

- `install-toggle-input-startup.ps1` installs a generated AutoHotkey v2 toggle
  script as an interactive logon scheduled task.
- `repair-display-adapter.ps1` re-enables a present passthrough display adapter
  if Windows disables it.

Run `../scripts/configure-winfusionwm` on the Linux host to generate the
machine-specific `toggle-input.*` and `return-input-to-host.cmd` files for a VM.
