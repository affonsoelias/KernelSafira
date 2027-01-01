<p align="center">
  <img src="assets/logo.png" alt="Kernel Safira Logo" width="180" />
</p>

<h1 align="center">Kernel Safira Documentation (<code>v6.3.0</code>)</h1>

Welcome to the documentation hub for **Kernel Safira** — an educational, self-contained **x86_64** operating system written in **DelSafe `v0.7.0`** (dual-backend Free Pascal `3.2.2` and Clang C99) and **GAS Intel Assembly**.

The documentation follows the **Diátaxis** layout so every file has a single clear purpose and zero duplication:

```text
docs/
├── README.md                    # This portal (reading tracks & index)
├── assets/logo.png              # Project mascot & README logo
├── guide/                       # Learning from scratch
│   ├── getting-started.md       # Plain-English boot story, glossary & walkthroughs
│   ├── code-tour.md             # Complete file-by-file map of src/, user/, initrd/, scripts/
│   └── os-theory.md             # OS & security theory mapped to Safira (Sections 1–23)
├── architecture/                # How the system works internally
│   ├── overview.md              # Full v6.3.0 architecture (Phases 1–53)
│   └── phase1-history.md        # Historical Phase 1 minimal-boot study case
├── reference/                   # Single source of truth for technical lookups
│   ├── syscalls.md              # int 0x80 ABI (syscalls 1..44, structs & opcodes)
│   ├── shell-and-apps.md        # 60 shell commands, assoc.db badges & 23 spkg packages
│   └── toolchain.md             # delscc, sasm, slink (.sobj), safirad/svcctl (.svc) & spkg
└── labs/                        # Hands-on practice
    ├── os-experiments.md        # 14 guided OS, reverse-engineering & SOC labs
    └── cyber-range.md           # 3-VM Red vs. Blue Cyber Range & forensics guide
```

---

## Choose Your Reading Track

### 1. New to Operating Systems?
1. [Getting Started](guide/getting-started.md) — what happens from power-on to `safira>`, plain-English glossary, and 4 end-to-end walkthroughs.
2. [OS Theory](guide/os-theory.md) — modes, rings, paging, interrupts, SMP, cryptography, sockets, L3 forwarding, and Cyber Ranges.
3. [OS Experiments](labs/os-experiments.md) — start with Labs 1–5 to change colors, add a shell command, inspect binaries, and run Ring 3 apps.

### 2. Kernel, Compiler & Systems Developer
1. [Architecture Overview (`v6.3.0`)](architecture/overview.md) — memory map, GDT/TSS/IDT, SMP, Dual-NIC L3 router, `#BP`/`#DB` debug engine, FHS layout, `Security Suite`, and dual-backend build pipeline.
2. [Code Tour](guide/code-tour.md) — file-by-file map of all `50` kernel modules (`13` GUI), `14` built-in user ELFs, `initrd/` apps, and build/test scripts.
3. [Syscall ABI Reference (`1..44`)](reference/syscalls.md) — exact register conventions, error codes, and packed record layouts.
4. [Native Toolchain & Services](reference/toolchain.md) — `delscc.elf`, `sasm.elf`, `slink.elf`, `.sobj`, `safirad.elf`/`svcctl.elf` (`.svc`), and `spkg.elf`.
5. [Phase 1 History](architecture/phase1-history.md) — minimal early-boot snapshot for studying the simplest possible `boot.s` -> `kmain` path.

### 3. Reverse Engineering, Security & Cyber Range
1. [Shell, Apps & Packages Reference](reference/shell-and-apps.md) — all `60` shell commands, `sys/assoc.db`, magic-byte signatures, GUI badges, and `23` `spkg` packages.
2. [OS Experiments (Labs 11–14)](labs/os-experiments.md#experiment-11-reverse-engineering-crackme1--crackme2-with-cutter--dbg) — `cutter`/`dbg`, `shash`/`safira_db`, target daemons + `ids`/`audit`, and extension spoofing forensics.
3. [3-VM Cyber Range Lab Guide](labs/cyber-range.md) — `Red <-> Router/FW <-> Blue` QEMU multicast topology, Multiboot `-append`, Fail2Ban, and host port forwarding.

---

## Root Project Documents

| Document | Purpose |
| :--- | :--- |
| [README.md](../README.md) | Project overview, Quick Start (Windows / Linux / macOS), verified `v6.3.0` binary sizes |
| [ROADMAP.md](../ROADMAP.md) | Full phase checklist (`53 / 53` completed) and repository directory structure |
| [CHANGELOG.md](../CHANGELOG.md) | Release history (`v0.1` through `v6.3.0`) |
| [CONTRIBUTING.md](../CONTRIBUTING.md) | Prerequisites, dual-backend verification checklist, LF script rules & coding conventions |
