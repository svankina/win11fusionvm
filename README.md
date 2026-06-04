# winfusionwm — reusable Windows 11 Fusion VM runbook

This repository is a machine-neutral runbook for creating a Windows 11 KVM/libvirt
VM that runs Autodesk Fusion with a dedicated physical GPU. Host-specific PCI
addresses, GPU IDs, paths, usernames, USB IDs, and IP addresses are **not** stored
in the repo. Generate them per host with `scripts/configure-winfusionwm`.

## Agent operating rules

1. Do not hard-code local hardware values in tracked files.
2. Run `scripts/configure-winfusionwm` on the target host and review the generated
   directory before applying anything privileged.
3. Keep generated files outside the repo unless the user explicitly asks
   otherwise. The default is `~/.config/winfusionwm/<vm-name>/`.
4. Shut down passthrough-GPU VMs gracefully with `virsh shutdown` or Windows Shut
   down. Avoid `virsh destroy` unless a host reboot is acceptable.
5. Attach primary keyboard/mouse devices live-only. Do not persist the only input
   devices in the VM XML.

## 1. Install host prerequisites

Ubuntu/Pop!_OS/Debian-family example:

```bash
sudo apt update
sudo apt install qemu-kvm libvirt-daemon-system libvirt-clients virt-manager ovmf swtpm virtiofsd pciutils usbutils libxml2-utils
sudo usermod -aG libvirt,kvm "$USER"
```

Log out and back in so group membership applies, then verify:

```bash
virsh -c qemu:///system list --all
ls -l /dev/kvm
```

Enable SVM/VT-x and IOMMU/VT-d in firmware before continuing.

## 2. Generate host-specific config

Run the configurator from the repo root:

```bash
./scripts/configure-winfusionwm
```

It infers what it can and asks for the rest:

| Value | Inference / prompt |
| --- | --- |
| Guest GPU PCI address and vendor/device IDs | Lists `lspci` display adapters and prefers a non-boot VGA device. |
| GPU audio function | Looks for same-slot or same-IOMMU-group audio devices. |
| VFIO module config | Builds `vfio-pci ids=...` plus likely driver softdeps. |
| VM sizing | Defaults from host RAM/CPU, then prompts. |
| OVMF paths | Searches common distro paths. |
| Windows and virtio ISOs | Searches common download/package locations; blank is allowed. |
| libvirt network and host gateway | Uses `virsh net-list` / `net-dumpxml` when available. |
| USB input switch devices | Optional; lists `lsusb` and asks which devices to switch. |

Generated files land in `~/.config/winfusionwm/<vm-name>/` by default, including:

- `RUNBOOK.md` — generated, host-specific next steps for agents.
- `answers.env` — consumed by `scripts/apply-host-config`.
- `<vm-name>.xml` — normal libvirt XML with no emulated display.
- `<vm-name>-with-display.xml` — temporary SPICE/QXL fallback XML.
- `vfio.conf` and `modules-load-vfio.conf` — host VFIO snippets.
- `input-switch.env` and `windows/` helpers if USB switching was configured.

## 3. Review and apply host config

Review the generated directory first:

```bash
less ~/.config/winfusionwm/<vm-name>/RUNBOOK.md
less ~/.config/winfusionwm/<vm-name>/vfio.conf
```

Apply the generated host config as root:

```bash
sudo ./scripts/apply-host-config ~/.config/winfusionwm/<vm-name>
```

The apply script backs up existing host files under `/var/backups/winfusionwm/`,
installs VFIO snippets, defines the generated libvirt XML, and regenerates
initramfs with `update-initramfs`, `dracut`, or `mkinitcpio` when present.

Reboot the Linux host after applying.

## 4. Verify after reboot

For each passthrough PCI function from the generated runbook:

```bash
lspci -k -s <BDF>
```

Expected:

```text
Kernel driver in use: vfio-pci
```

If the host driver still owns the device, re-check firmware IOMMU settings,
`vfio.conf`, initramfs regeneration, and whether the chosen GPU is also the host
boot/display GPU.

## 5. Create/start the VM

If the disk image does not exist yet, create it with the generated size:

```bash
source ~/.config/winfusionwm/<vm-name>/answers.env
mkdir -p "$(dirname "$VM_DISK_PATH")"
qemu-img create -f qcow2 "$VM_DISK_PATH" "$VM_DISK_SIZE"
```

Start and manage the VM:

```bash
virsh -c qemu:///system start <vm-name>
virsh -c qemu:///system shutdown <vm-name>
virsh -c qemu:///system list --all
```

During Windows install, load virtio storage/network drivers from `virtio-win.iso`
if needed. Install the vendor GPU driver inside Windows, then Fusion.

If the passed-through physical display is black during driver setup, define the
fallback XML, stop/start the VM gracefully, and connect with SPICE:

```bash
virsh -c qemu:///system define ~/.config/winfusionwm/<vm-name>/<vm-name>-with-display.xml
remote-viewer "$(virsh -c qemu:///system domdisplay <vm-name>)"
```

After the vendor GPU driver works, define the normal no-emulated-display XML
again.

## 6. Optional USB input switch

If configured, use the generated `input-switch.env`:

```bash
./scripts/win11-input-switch --config ~/.config/winfusionwm/<vm-name>/input-switch.env status
./scripts/win11-input-switch --config ~/.config/winfusionwm/<vm-name>/input-switch.env vm
./scripts/win11-input-switch --config ~/.config/winfusionwm/<vm-name>/input-switch.env host
./scripts/win11-input-switch --config ~/.config/winfusionwm/<vm-name>/input-switch.env toggle
```

Before switching your only keyboard/mouse to Windows, verify the generated
Windows return helper works or keep a spare input path.

Generated Windows helpers live in:

```text
~/.config/winfusionwm/<vm-name>/windows/
```

Copy them into the Windows VM. With AutoHotkey v2 installed, this installs the
Win+Shift+I toggle hotkey:

```powershell
.\install-toggle-input-startup.ps1 -ScriptPath .\toggle-input.ahk
```

## 7. Troubleshooting

### Windows is stuck at 800x600

Windows may have disabled the passthrough display adapter. Copy and run:

```powershell
.\repair-display-adapter.ps1
```

Optionally target a specific adapter:

```powershell
.\repair-display-adapter.ps1 -HardwareIdPrefix 'PCI\VEN_<VVVV>&DEV_<PPPP>'
```

### Windows installer cannot see the disk

Load the virtio storage driver from `virtio-win.iso`.

### Windows has no network

Install the virtio network driver from `virtio-win.iso`.

### GPU does not reset after VM poweroff

Some passthrough GPUs do not recover after forced poweroff. Prefer graceful guest
shutdowns. If a reset failure occurs, a full Linux host reboot may be required.
