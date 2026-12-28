# Contributing to Kernel Safira

Thank you for contributing to **Kernel Safira**! This project serves both as an educational x86_64 OS / Cyber Range lab and as a *freestanding* validation suite for **DelSafe `v0.7.0`** across both the **Free Pascal** and **Clang C99** backends.

---

## Prerequisites

- `delsafec` (`0.7.0` or newer) on `PATH` or at `C:\Users\Pichau\Documents\DelSafe\bin\delsafec.exe`
- Free Pascal `3.2.2` (`ppcx64.exe`, optional for C99-only builds)
- MSYS2 UCRT64 (Windows) or native toolchain (Linux/macOS): `clang`, `x86_64-elf-as`, `x86_64-elf-ld`, `x86_64-elf-objcopy`, and `qemu-system-x86_64`

For step-by-step installation instructions, see [Windows Setup (Step-by-Step)](README.md#windows-setup-step-by-step).

Verify QEMU DLL health on Windows (especially after MSYS2 updates):
```powershell
delsafec doctor --check-dlls=C:\msys64\ucrt64\bin\qemu-system-x86_64.exe
```

---

## Required Verification Checklist (Dual-Backend)

Every change to `src/`, `user/`, or `initrd/` must pass on **both backends**:

```powershell
# 1. DelSafe static check and lint
delsafec check
delsafec lint src\kernel.dels

# 2. Free Pascal backend build and 2-boot headless QEMU regression
.\scripts\build.ps1 -Backend pascal
.\scripts\run.ps1 -Test

# 3. Bare-metal C99 backend build and 2-boot headless QEMU regression
.\scripts\build.ps1 -Backend c
.\scripts\run.ps1 -Test
```

On Linux / macOS, use `./scripts/build.sh --backend pascal|c` and `./scripts/run.sh --test`.

Both regression runs must pass **Boot #1 + DiskFS persistence check + Boot #2** (`[PASS] Serial output matches expected baseline.`).

---

## Code & Documentation Conventions

- **Never hand-edit `generated/` or `generated_c/`:** compiler output from `delsafec`.
- **External ABI syntax:** use `extern c` / `export extern c` (not `cdecl`).
- **Native Ring 3 apps (`initrd/*.dels`):** use strict DelSafe `v0.7.0` grammar accepted by `delscc.elf` (`module <name>;` ... `program Main; begin ... end <name>.`, keeping sources within `24 KB`). Note that `else` followed immediately by `if` is parsed as an `else if` chain sharing one `end if;`.
- **Shell script line endings:** keep `scripts/build.sh`, `scripts/run.sh`, and `scripts/cyberrange.sh` strictly **LF (`\n`)**.
- **Hardware & concurrency:** wrap raw pointer ops in `unsafe`, use `VolatileRead<T>`/`VolatileWrite<T>` for MMIO/page tables, guard IRQ/SMP state with `SpinLockAcquireIrqSave`/`SpinLockReleaseIrqRestore`, and prefer zero-copy `Span<UInt8>` parsing.
- **Deterministic serial output:** update [`tests/expected_serial.log`](tests/expected_serial.log) in the same commit when intentionally changing boot logs.
- **Do not alter `initrd/version.txt` prefix:** `RunVfsSelfTests` checks for `"safira-0.8"`.
- **Language & docs layout:** write all code comments, 7-bit ASCII runtime messages, and Markdown docs in English using relative GitHub links under [`docs/`](docs/README.md) (`guide/`, `architecture/`, `reference/`, `labs/`).

---

## Reporting DelSafe Compiler Issues

1. Isolate the minimal reproducer (`.dels` file and backend: Pascal, C99, or both).
2. Capture the exact `delsafec` diagnostic (`E0xxx`) or generated snippet from `generated/` / `generated_c/`.
3. If a temporary workaround is needed in Kernel Safira, document it in a brief comment and track it in [`ROADMAP.md`](ROADMAP.md).
