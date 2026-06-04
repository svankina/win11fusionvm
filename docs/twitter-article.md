# Autodesk Fusion on Linux: Windows VM + GPU Passthrough

Linux host. Windows 11 guest. Real GPU. No dual boot.

The setup is not Wine/RDP. Fusion runs inside Windows with the vendor GPU driver.

## The architecture

```text
                 +----------------------+
                 |      Linux host      |
                 | desktop/editor/etc.  |
                 +----------+-----------+
                            | owns
                            v
                 +----------------------+
                 | iGPU or host-only GPU|---> Linux monitor
                 +----------------------+

                 +----------------------+
                 |    Windows 11 VM     |
                 |   Autodesk Fusion    |
                 +----------+-----------+
                            | owns through VFIO
                            v
                 +----------------------+
                 | discrete GPU + audio |---> Fusion monitor
                 +----------------------+
```

Best hardware:

```text
iGPU + dGPU          Linux uses motherboard HDMI/DP. Windows gets dGPU.
Two dGPUs            Linux gets one. Windows gets one.
One GPU total        Avoid for first build. Fragile.
```

Motherboard HDMI only works if the CPU/chipset has an iGPU.

## Build flow

```text
BIOS
  enable VT-d/IOMMU
  set Linux display adapter primary
  |
  v
Linux host
  install KVM/libvirt/OVMF/swtpm
  |
  v
PCI inventory
  find GPU IDs + IOMMU group
  |
  v
VFIO
  bind Windows GPU + audio to vfio-pci
  |
  v
Windows VM
  Q35 + OVMF + TPM + virtio disk/network
  |
  v
Windows drivers
  virtio tools + GPU vendor driver
  |
  v
Fusion
  remove temporary display
  run on passed-through GPU
```

## Host packages

Ubuntu/Pop!_OS:

```bash
sudo apt update
sudo apt install qemu-kvm libvirt-daemon-system libvirt-clients virt-manager ovmf swtpm virtiofsd
sudo usermod -aG libvirt,kvm "$USER"
```

Log out/in.

```bash
virsh -c qemu:///system list --all
```

## Pick the Windows GPU

```bash
lspci -nn | grep -Ei 'vga|3d|audio'
```

Example:

```text
42:00.0 VGA compatible controller: AMD Radeon RX 580 [1002:67df]
42:00.1 Audio device: AMD HDMI Audio [1002:aaf0]
```

Check IOMMU groups:

```bash
for d in /sys/kernel/iommu_groups/*/devices/*; do
  echo "$(basename "$(dirname "$(dirname "$d")")") $(basename "$d") $(lspci -nns "${d##*/}")"
done | sort -V
```

Pass through GPU + audio together. Do not split an unsafe IOMMU group.

## Bind guest GPU to VFIO

`/etc/modprobe.d/vfio.conf`:

```conf
options vfio-pci ids=1002:67df,1002:aaf0 disable_idle_d3=1

softdep amdgpu pre: vfio-pci
softdep radeon pre: vfio-pci
softdep snd_hda_intel pre: vfio-pci
```

```bash
printf '%s\n' vfio vfio_pci vfio_iommu_type1 | sudo tee /etc/modules-load.d/vfio.conf
sudo update-initramfs -u -k all
sudo reboot
```

Verify:

```bash
for d in 0000:42:00.0 0000:42:00.1; do
  echo -n "$d -> "
  basename "$(readlink /sys/bus/pci/devices/$d/driver)"
done
```

Expected: `vfio-pci` for both.

## VM shape

```text
Windows 11 + Fusion
        |
virtio tools + vendor GPU driver
        |
Q35 + OVMF + TPM 2.0 + host-passthrough CPU
        |
virtio disk + virtio network + VFIO GPU
        |
KVM / QEMU / libvirt
        |
Linux host
```

Settings:

```text
Chipset     Q35
Firmware    UEFI/OVMF
TPM         swtpm, TPM 2.0
CPU         host-passthrough
vCPU/RAM    6-8 vCPU, 16-24 GB RAM
Disk        150-250 GB, virtio
Network     virtio
ISOs        Windows 11 + virtio-win.iso
Display     temporary QXL/SPICE until GPU driver works
```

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

After Windows GPU driver works, remove the temporary display:

```xml
<video>
  <model type='none'/>
</video>
```

## Windows install order

```text
1. Install Windows.
2. Install virtio guest tools.
3. Install GPU vendor driver.
4. Reboot.
5. Install Fusion.
```

Health check:

```powershell
Get-PnpDevice -PresentOnly -Class Display |
  Format-List FriendlyName,Problem,ConfigManagerErrorCode

Get-CimInstance Win32_VideoController |
  Format-List Name,Status,VideoModeDescription,CurrentHorizontalResolution,CurrentVerticalResolution
```

Expected: `CM_PROB_NONE`, `OK`, real monitor resolution.

## Operations

Input:

```text
Best: USB switch or dedicated keyboard/mouse.
Live passthrough: OK, but live-only. Do not persist your only input devices.
```

Files:

```bash
sshfs fusion:C:/Users/you/Documents/FusionExports ~/fusion-stls \
  -o reconnect,ServerAliveInterval=15,ServerAliveCountMax=3,idmap=user
```

Daily:

```bash
virsh -c qemu:///system start win11-fusion
virsh -c qemu:///system shutdown win11-fusion
```

Avoid `virsh destroy`. Some GPUs require a host reboot after forced VM poweroff.

## Troubleshooting map

```text
800x600 locked       Re-enable GPU in Windows.
Black guest display  Boot temp SPICE/QXL, fix GPU driver, remove temp display.
No install disk      Load virtio storage driver.
No network           Install virtio network driver.
Linux grabs GPU      Check VFIO config, initramfs, BIOS primary display.
Fusion GPU warning   Install vendor driver; avoid Basic Display Adapter.
```

800x600 fix:

```powershell
Get-PnpDevice -PresentOnly -Class Display |
  Where-Object FriendlyName -match 'Radeon|NVIDIA|Intel' |
  Enable-PnpDevice -Confirm:$false
```

Linux binding check:

```bash
lspci -k -s 42:00.0
```

Expected:

```text
Kernel driver in use: vfio-pci
```

## Done when

```text
[x] Linux display is on iGPU/host GPU.
[x] Windows GPU binds to vfio-pci on Linux boot.
[x] VM uses Q35 + OVMF + TPM + virtio disk/network.
[x] Windows has virtio drivers.
[x] Windows has vendor GPU driver.
[x] Fusion runs on passed-through GPU.
[x] Temporary emulated display is removed.
[x] Input return path exists.
[x] Shutdown is graceful.
```
