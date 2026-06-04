# Twitter/X draft: Autodesk Fusion on Linux

Full blog post: https://svankina.github.io/win11fusionvm/fusion-windows-vm.html

Browser preview: [`docs/twitter-preview.html`](twitter-preview.html)

Use the PNGs in [`docs/twitter-images/`](twitter-images/) as tweet attachments. The first post can stand alone; the replies are optional if you want a short thread.

---

## Single-post version

Attach all four images:

1. [`01-architecture.png`](twitter-images/01-architecture.png)
2. [`02-hardware-topology.png`](twitter-images/02-hardware-topology.png)
3. [`03-build-flow.png`](twitter-images/03-build-flow.png)
4. [`04-operations.png`](twitter-images/04-operations.png)

```text
Autodesk Fusion on Linux, no dual boot.

Windows 11 runs in KVM, owns a passed-through GPU, and uses the vendor driver. Linux stays my desktop on its own display adapter.

Full build notes: https://svankina.github.io/win11fusionvm/fusion-windows-vm.html
```

Alt text:

```text
Four diagrams summarizing a Linux host with its own display adapter, a Windows 11 VM with a passed-through GPU for Autodesk Fusion, recommended hardware topology, build flow, and daily operating rules.
```

---

## Short thread version

### 1/4 - Hook

Attach: [`01-architecture.png`](twitter-images/01-architecture.png)

```text
Autodesk Fusion on Linux, no dual boot.

Windows 11 runs in KVM, owns a passed-through GPU, and uses the vendor driver. Linux stays my desktop on its own display adapter.

Full build notes: https://svankina.github.io/win11fusionvm/fusion-windows-vm.html
```

Alt text:

```text
Diagram showing Linux owning one display adapter for the normal desktop while a Windows 11 VM owns a separate passed-through GPU for Autodesk Fusion.
```

### 2/4 - The split

Attach: [`02-hardware-topology.png`](twitter-images/02-hardware-topology.png)

```text
The trick is the split: Linux owns one display adapter. Windows owns another through VFIO.

Best: iGPU + dGPU.
Good: two dGPUs.
Hard mode: one GPU total.

If Fusion needs a real Windows GPU driver, this is the clean path.
```

Alt text:

```text
Three hardware topology cards: iGPU plus discrete GPU is best, two discrete GPUs is good, and one GPU total is hard mode for a first build.
```

### 3/4 - Build order

Attach: [`03-build-flow.png`](twitter-images/03-build-flow.png)

```text
Build order:
1. Enable IOMMU.
2. Install KVM/libvirt/OVMF/swtpm.
3. Bind guest GPU + audio to vfio-pci.
4. Install Windows with virtio.
5. Install the vendor GPU driver.
6. Remove the temporary SPICE/QXL display.
```

Alt text:

```text
Six-step build flow from BIOS IOMMU settings through host packages, GPU inventory, VFIO binding, Windows installation, and Fusion running on the vendor GPU driver.
```

### 4/4 - Operations

Attach: [`04-operations.png`](twitter-images/04-operations.png)

```text
Two rules matter day to day:

Use a real input plan: USB switch, second keyboard/mouse, or live USB passthrough.

Shut the VM down cleanly. Forced poweroff can wedge some passthrough GPUs until the host reboots.
```

Alt text:

```text
Two operating-rule cards: keep an input return path and use graceful shutdowns because forced VM poweroff can wedge passthrough GPUs.
```
