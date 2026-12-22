# Contributing to Kernel Safira

Thank you for contributing to **Kernel Safira**! This project has two goals: serving as a clear educational x86_64 OS kernel and exercising the *freestanding* capabilities of the **DelSafe** language across both the **Free Pascal** and **C99** backends.

---

## Prerequisites

Make sure the following tools are installed (Windows + PowerShell + MSYS2 UCRT64):

- `delsafec` (`0.6.0` or newer) on `PATH` or at `C:\Users\Pichau\Documents\DelSafe\bin\delsafec.exe`
- Free Pascal `3.2.2` (`ppcx64.exe`)
- MSYS2 UCRT64: `clang.exe` (or `x86_64-elf-gcc.exe`), `x86_64-elf-as.exe`, `x86_64-elf-ld.exe`, `x86_64-elf-objcopy.exe`, and `qemu-system-x86_64.exe`

For step-by-step installation instructions (including MSYS2 packages), see [Windows Setup (Step-by-Step)](README.md#windows-setup-step-by-step).

You can verify QEMU's transitive DLL health (especially after MSYS2 updates) with:
```powershell
delsafec doctor --check-dlls=C:\msys64\ucrt64\bin\qemu-system-x86_64.exe
```

---

## Required Verification Checklist (Dual-Backend)

Every change to kernel code (`src/`), userland (`user/`), or InitRD assets (`initrd/`) must pass on **both backends** before committing or opening a PR:

```powershell
# 1. DelSafe static check and lint
delsafec check
delsafec lint src\kernel.dels

# 2. Free Pascal backend build and headless QEMU regression
.\scripts\build.ps1 -Backend pascal
.\scripts\run.ps1 -Test

# 3. Bare-metal C99 backend build and headless QEMU regression
.\scripts\build.ps1 -Backend c
.\scripts\run.ps1 -Test
```

Both `.\scripts\run.ps1 -Test` runs must print:
```text
[PASS] Serial output matches expected baseline.
```

---

## Code Conventions

- **Never hand-edit `generated/` or `generated_c/`:** these directories contain compiler output from `delsafec` (versioned for inspection only).
- **External ABI syntax:** use `extern c` / `export extern c` (not `cdecl`, removed in DelSafe `v0.6.0`).
- **Hardware and raw memory access:** wrap raw pointer operations in `unsafe` blocks and use `VolatileRead<T>` / `VolatileWrite<T>` for MMIO and page-table entries.
- **Concurrency:** guard state shared between IRQs and tasks with `SpinLock` (`SpinLockAcquireIrqSave` / `SpinLockReleaseIrqRestore`).
- **Slices and strings:** prefer *zero-copy* `Span<UInt8>` / `SubSpan` parsing over heap or buffer copies.
- **Deterministic serial output:** if you intentionally change boot log messages, update [`tests/expected_serial.log`](tests/expected_serial.log) in the same commit.
- **Do not alter `initrd/version.txt` prefix:** `RunVfsSelfTests` in [`src/kernel.dels`](src/kernel.dels) checks for the ASCII prefix `"safira-0.8"`.
- **Language & encoding:** write all code comments, runtime messages (7-bit ASCII), and Markdown docs (UTF-8) in English using relative GitHub links.

---

## Reporting DelSafe Compiler Issues

If you discover a bug or limitation in `delsafec` while developing Kernel Safira:

1. Isolate the minimal reproducer (affected `.dels` module and backend: Pascal, C99, or both).
2. Capture the exact compiler diagnostic (`E0xxx`) or generated snippet from `generated/` / `generated_c/`.
3. If a temporary workaround is needed in Kernel Safira, explain why in a brief comment and track it in the compiler notes section of [`ROADMAP.md`](ROADMAP.md).
