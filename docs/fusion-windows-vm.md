# Autodesk Fusion on Linux: Windows VM + GPU Passthrough

Target: Linux remains the daily OS. Windows 11 runs in KVM/libvirt. Fusion uses a real passed-through GPU with the vendor driver.

Not Wine. Not Remote Desktop. Not Microsoft Basic Display Adapter.

---

## 0. Hardware topology

Use one display adapter for Linux and one for Windows.

| Topology | Verdict |
| --- | --- |
| iGPU + discrete GPU | Best. Linux on motherboard HDMI/DP, Windows gets the discrete GPU. |
| Two discrete GPUs | Good. Linux gets one, Windows gets one. |
| One GPU total | Avoid for first build. Single-GPU passthrough is fragile. |

Motherboard HDMI only works if the CPU/chipset has an iGPU. Many Intel desktop CPUs and AMD APUs do. Many Ryzen/Threadripper CPUs do not.

Required:

- IOMMU support: AMD-Vi/IOMMU or Intel VT-d.
- GPU dedicated to Windows.
- Guest GPU + audio function in a safe IOMMU group.
- Windows 11 ISO.
- `virtio-win.iso`.
- GPU vendor driver.
- Fusion installer.
- Input plan: second keyboard/mouse, USB switch, or live USB passthrough.

---

## 1. BIOS/UEFI

Enable:

- SVM or VT-x.
- IOMMU / AMD-Vi / VT-d.
- iGPU, if Linux will use motherboard HDMI/DP.
- Primary display = Linux display adapter, not the Windows GPU.

Verify KVM:

```bash
ls -l /dev/kvm
```

---

## 2. Host packages

Ubuntu/Pop!_OS:

```bash
sudo apt update
sudo apt install qemu-kvm libvirt-daemon-system libvirt-clients virt-manager ovmf swtpm virtiofsd
sudo usermod -aG libvirt,kvm "$USER"
```

Log out/in, then:

```bash
virsh -c qemu:///system list --all
```

---

## 3. Pick the Windows GPU

Find GPU IDs:

```bash
lspci -nn | grep -Ei 'vga|3d|audio'
```

Example:

```text
03:00.0 VGA compatible controller: Example passthrough GPU [1234:1111]
03:00.1 Audio device: Example HDMI Audio [1234:2222]
```

Check IOMMU groups:

```bash
for d in /sys/kernel/iommu_groups/*/devices/*; do
  echo "$(basename "$(dirname "$(dirname "$d")")") $(basename "$d") $(lspci -nns "${d##*/}")"
done | sort -V
```

Pass through the GPU and its audio function together.

---

## 4. Bind the Windows GPU to VFIO

Create `/etc/modprobe.d/vfio.conf`. Replace IDs with yours.

```conf
options vfio-pci ids=1234:1111,1234:2222 disable_idle_d3=1

softdep amdgpu pre: vfio-pci
softdep radeon pre: vfio-pci
softdep snd_hda_intel pre: vfio-pci
```

Load VFIO early:

```bash
printf '%s\n' vfio vfio_pci vfio_iommu_type1 | sudo tee /etc/modules-load.d/vfio.conf
sudo update-initramfs -u -k all
sudo reboot
```

Verify after reboot:

```bash
for d in 0000:03:00.0 0000:03:00.1; do
  echo -n "$d -> "
  basename "$(readlink /sys/bus/pci/devices/$d/driver)"
done
```

Expected:

```text
0000:03:00.0 -> vfio-pci
0000:03:00.1 -> vfio-pci
```

---

## 5. VM settings

Create with `virt-manager` or libvirt XML.

| Setting | Value |
| --- | --- |
| Chipset | Q35 |
| Firmware | UEFI/OVMF |
| TPM | Emulated TPM 2.0 (`swtpm`) |
| CPU | host-passthrough |
| vCPU | 6-8 |
| RAM | 16-24 GB |
| Disk | 150-250 GB qcow2/raw |
| Disk bus | virtio |
| Network | virtio |
| Install ISOs | Windows ISO + `virtio-win.iso` |
| Temporary display | QXL/SPICE or virtio display |

If Windows installer cannot see the disk, load the virtio storage driver from `virtio-win.iso`.

---

## 6. Attach GPU

Attach both PCI functions:

```xml
<hostdev mode='subsystem' type='pci' managed='yes'>
  <source>
    <address domain='0x0000' bus='0x42' slot='0x00' function='0x0'/>
  </source>
</hostdev>

<hostdev mode='subsystem' type='pci' managed='yes'>
  <source>
    <address domain='0x0000' bus='0x42' slot='0x00' function='0x1'/>
  </source>
</hostdev>
```

Keep a temporary emulated display until the Windows GPU driver works. Then remove it:

```xml
<video>
  <model type='none'/>
</video>
```

---

## 7. Windows install order

1. Install Windows.
2. Install virtio guest tools.
3. Install GPU vendor driver.
4. Reboot.
5. Install Fusion.

Health check:

```powershell
Get-PnpDevice -PresentOnly -Class Display |
  Format-List FriendlyName,Problem,ConfigManagerErrorCode

Get-CimInstance Win32_VideoController |
  Format-List Name,Status,VideoModeDescription,CurrentHorizontalResolution,CurrentVerticalResolution
```

Expected: GPU is `CM_PROB_NONE`, status is `OK`, resolution is the real monitor resolution.

---

## 8. Input, files, operations

Input:

- Best: dedicated keyboard/mouse or hardware USB switch.
- If live-passing your only keyboard/mouse: attach live only. Do not persist in VM XML.

Files:

```bash
sshfs fusion:C:/Users/you/Documents/FusionExports ~/fusion-stls \
  -o reconnect,ServerAliveInterval=15,ServerAliveCountMax=3,idmap=user
```

Daily commands:

```bash
virsh -c qemu:///system start win11-fusion
virsh -c qemu:///system shutdown win11-fusion
```

Do not use `virsh destroy` unless a host reboot is acceptable. Some GPUs do not reset after forced VM poweroff.

---

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| 800x600, resolution locked | Re-enable GPU in Windows Device Manager or PowerShell. |
| Black guest display | Boot with temporary SPICE/QXL, repair GPU driver, remove temporary display. |
| Installer cannot see disk | Load virtio storage driver. |
| Windows has no network | Install virtio network driver. |
| Linux grabs guest GPU | Check VFIO config, initramfs, BIOS primary display. |
| Fusion graphics warning | Install vendor GPU driver; avoid Microsoft Basic Display Adapter. |

800x600 PowerShell fix:

```powershell
Get-PnpDevice -PresentOnly -Class Display |
  Where-Object FriendlyName -match 'Radeon|NVIDIA|Intel' |
  Enable-PnpDevice -Confirm:$false
```

Linux binding check:

```bash
lspci -k -s 03:00.0
```

Expected:

```text
Kernel driver in use: vfio-pci
```

---

## Done when

- Linux display is on iGPU/host GPU.
- Windows GPU binds to `vfio-pci` on Linux boot.
- VM uses Q35 + OVMF + TPM 2.0 + virtio disk/network.
- Windows has virtio drivers.
- Windows has vendor GPU driver.
- Fusion runs on the passed-through GPU.
- Temporary emulated display is removed.
- Input return path exists.
- Shutdown is graceful.
