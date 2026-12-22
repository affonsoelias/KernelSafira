# Kernel Safira Architecture — Phase 1 (Foundation)

> **Note:** This document captures the **Phase 1 foundation** (early boot and bare-metal setup), updated to match the current repository layout (`.dels` + GAS Intel + dual-backend). For the full **v1.0 architecture (Phases 1 to 10)**, see [`04_COMPLETE_ARCHITECTURE_V1.md`](04_COMPLETE_ARCHITECTURE_V1.md).

---

## 1. Boot Timeline (Foundation)

Here is what happens inside the processor when you run `.\scripts\run.ps1`:

```text
               [ 0 ms ] QEMU reads 'build/kernel.elf' from disk
                           │
                           ▼
               [ 1 ms ] QEMU validates the Multiboot 1 header (0x1BADB002)
                           │
                           ▼
               [ 2 ms ] QEMU loads the kernel into physical RAM at 1 MB (0x100000)
                        (plus the InitRD module build/initrd.tar, when present)
                           │
                           ▼
               [ 3 ms ] CPU jumps to '_start' in src/boot/boot.s (32-bit, GAS Intel)
                           │
                           ├─► Disables interrupts (cli) and sets stack (esp = stack_top)
                           ├─► Saves mb_magic (EAX) and mb_info_addr (EBX)
                           ├─► Identity-maps 128 MB: PML4[0] -> PDPT[0] -> PD[0..63] (2 MB)
                           ├─► Enables PAE (CR4), loads PML4 (CR3), enables EFER.LME (0xC0000080)
                           ├─► Enables Paging (CR0.PG) and loads 64-bit GDT (lgdt)
                           └─► Far Jump (jmp 0x08:long_mode_entry)
                           │
                           ▼
               [ 4 ms ] CPU wakes up in real 64-bit Long Mode!
                           │
                           ├─► Reloads DS/ES/FS/GS/SS with GDT_DATA (0x10)
                           ├─► Sets 64-bit stack (movabs rsp, offset stack_top)
                           ├─► Passes (edi = mb_magic, rsi = mb_info_addr) via SysV AMD64 ABI
                           └─► Executes 'call kmain'
                           │
                           ▼
               [ 5 ms ] 'kmain' in src/kernel.dels takes control
                           │
                           ├─► SerialInit: configures UART 16550 on COM1 (0x3F8)
                           ├─► ConsoleInit: points to 0xB8000 (VolatileWrite) in 80x25
                           ├─► Initializes GDT/TSS, PMM/Heap/VMM, VFS/TarFS, IDT/PIC/PIT/PS2
                           └─► Runs self-tests via DelSafePanic and starts Shell (safira>)
```

---

## 2. The Secret to Bare-Metal Free Pascal (`system.pas`)

On the Pascal backend, FPC always requires a unit named `System`. Using the default Windows or Linux `System` unit tries to invoke host DLLs or `glibc`, which immediately crashes in bare-metal mode.

### How Safira solves it:
1. Provides a minimal unit in [`src/rtl/system.pas`](../src/rtl/system.pas) (primitive types, `FillChar`/`fpc_zeromem`, and `Chr`).
2. Compiles with `-Us` (tells FPC this file *is* the root `System` unit).
3. Passes `-n` (ignores global `fpc.cfg` and blocks host OS units).

On the C99 backend (`-Backend c`), `delsafec emit c --unit --freestanding` omits `<stdio.h>`, `<stdlib.h>`, `<string.h>`, and `int main`, including only `<stdint.h>`, `<stdbool.h>`, and `<stddef.h>`.

---

## 3. Bridging Assembly and DelSafe (`export extern c`)

In [`src/boot/boot.s`](../src/boot/boot.s):
```gas
.extern kmain
call kmain
```

In [`src/kernel.dels`](../src/kernel.dels):
```pascal
export extern c procedure kmain(mbMagic: UInt32; mbInfoAddr: USize);
```

### Why these directives are mandatory:
- **`extern c`**: uses the System V AMD64 calling convention (`rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, return in `rax`).
- **`export`**: disables name mangling (emits `[public, alias: 'kmain']` in Pascal and a non-`static` global symbol in C99), letting the linker resolve `call kmain`.
- In DelSafe `v0.6.0` (Phase 89), `cdecl` / `export cdecl` was replaced by `extern c` / `export extern c`.

---

## 4. The ELF32 Container Trick for Multiboot 1

Because the **Multiboot 1** specification originated in the 32-bit era, `qemu -kernel` rejects raw ELF64 images with:
```text
Cannot load x86-64 image, give a 32bit one.
```

### Solution in [`scripts/build.ps1`](../scripts/build.ps1):
1. `x86_64-elf-as`, `ppcx64`/`clang`, and `x86_64-elf-ld` produce a **64-bit** executable (`build/kernel64.elf`).
2. `x86_64-elf-objcopy` wraps those sections in an ELF32 container:
   ```powershell
   x86_64-elf-objcopy -O elf32-i386 build/kernel64.elf build/kernel.elf
   ```
3. QEMU loads the image at `0x100000` in 32-bit Protected Mode, and [`src/boot/boot.s`](../src/boot/boot.s) switches to 64-bit Long Mode before calling `kmain`.

---

## 5. Early Boot Memory Map

Configured by [`src/boot/linker.ld`](../src/boot/linker.ld) and [`src/boot/boot.s`](../src/boot/boot.s):

```text
+───────────────────────+ 0x00000000 (Start of Physical RAM)
│   IVT / BDA           │ (Legacy PC hardware)
+───────────────────────+ 0x000A0000
│   VGA Graphics        │
+───────────────────────+ 0x000B8000
│   VGA Text Buffer     │ <-- console.dels (80x25, 2 bytes per cell)
+───────────────────────+ 0x000C0000
│   BIOS ROM / Expans.  │
+───────────────────────+ 0x00100000 (1 MB — Kernel load address)
│   .text               │ <-- .multiboot (KEEP), _start, kmain, and drivers
+───────────────────────+
│   .rodata             │ <-- string literals and initial gdt64
+───────────────────────+
│   .data               │ <-- initialized globals (mb_magic, mb_info_addr)
+───────────────────────+
│   .bss                │ <-- initial PML4/PDPT/PD and 16 KB stack
+───────────────────────+ _kernel_end (end of kernel image)
│   Free Memory         │ <-- managed by PMM (4 KB bitmap) and Heap
+───────────────────────+ 0x08000000 (128 MB — initial identity-map limit)
```

---

## 6. How the First Drivers Work

### VGA Console ([`src/drivers/console.dels`](../src/drivers/console.dels))
- **Base address:** `0x000B8000` (`VGA_MEMORY`).
- **Linear index:** `idx = (y * 80) + x`.
- **Safe MMIO writes:** packs ASCII character and attribute byte into a 16-bit word and writes via `VolatileWrite<UInt16>`.
- **Cursor and scroll:** updates the hardware cursor via ports `0x3D4`/`0x3D5` and scrolls rows up past line 25.

### UART COM1 Serial ([`src/drivers/serial.dels`](../src/drivers/serial.dels))
- **Base port:** `0x03F8`, configured at **38400 baud, 8N1**.
- **TX polling:** waits for bit `0x20` of the Line Status Register (`0x3FD`) before writing each byte to `0x3F8`.
- **RX support (added in Phase 6):** reads incoming bytes for use by the interactive shell (`safira>`).

Continue to [`04_COMPLETE_ARCHITECTURE_V1.md`](04_COMPLETE_ARCHITECTURE_V1.md) for the full v1.0 architecture (GDT/TSS/IDT, PMM/Heap/VMM 4 KB, Scheduler, VFS/TarFS, Ring 3, and ELF64).
