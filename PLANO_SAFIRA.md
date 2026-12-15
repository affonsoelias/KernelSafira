# Plano de Desenvolvimento — Kernel Safira

O **Kernel Safira** é um sistema operacional didático/experimental escrito em **DelSafe** (gerando units **Free Pascal** bare-metal via `--freestanding`) e **Assembly x86_64 (GAS Intel)**, inspirado na simplicidade e clareza do [Toro Kernel](https://github.com/torokernel/torokernel), focado em execução via **QEMU** sem dependências de sistemas operacionais hospedeiros.

---

## 1. Visão Geral da Arquitetura

```
               +--------------------------------------+
               |      Aplicações / Shell Safira       |
               +--------------------------------------+
               |     Free Pascal Bare-Metal RTL       |
               | (System.pas mínima, Memory, Strings) |
               +--------------------------------------+
               |          Núcleo do Kernel            |
               |  (GDT, IDT, PIC, Timer, Scheduler)   |
               +--------------------------------------+
               |         Drivers Essenciais           |
               |   (VGA Text 0xB8000, Serial COM1)    |
               +--------------------------------------+
               |       Bootloader Multiboot           |
               |     (boot.s / linker.ld -> 1MB)      |
               +--------------------------------------+
                                  |
                                  v
                    [ QEMU-System-x86_64 / i386 ]
```

### Decisões Técnicas Iniciais

| Componente | Escolha Técnica | Justificativa |
| :--- | :--- | :--- |
| **Linguagem Principal** | DelSafe v0.6.0 (`--freestanding`) → Free Pascal 3.2.2 (`x86_64`) / Clang C99 | Segurança de tipos/borrow checker + código bare-metal compilado em ambos os backends. |
| **Assembly de Boot** | GNU `as` (`x86_64-elf-as`, sintaxe Intel) | `.intel_syntax noprefix` alinhado com `asm ... end asm;` do DelSafe. |
| **Formato Executável** | ELF (Multiboot Compliant) | Permite carregar diretamente com `qemu -kernel kernel.elf`. |
| **Linker** | GNU `ld` (`C:\msys64\ucrt64\bin\x86_64-elf-ld.exe`) | Gera o mapa de memória exato a partir de `0x100000` (1 MB). |
| **Emulador de Teste** | QEMU UCRT64 (`C:\msys64\ucrt64\bin\qemu-system-x86_64.exe`) | Rápido e com depuração/regressão via `-serial stdio` e `run.ps1 -Test`. |

---

## 2. Estrutura de Diretórios Proposta

O projeto em `C:\Users\Pichau\Documents\Kernel_Safira` está organizado da seguinte forma:

```
C:\Users\Pichau\Documents\Kernel_Safira\
├── delsafe.json                 # Perfil freestanding, backend pascal e caminhos DelSafe
├── src\
│   ├── boot\
│   │   ├── boot.s               # Ponto de entrada Assembly (GAS Intel) & Multiboot Header
│   │   └── linker.ld            # Script de linkagem (seções .text, .data, .bss)
│   ├── rtl\
│   │   └── system.pas           # Unidade System mínima obrigatória para o FPC
│   ├── arch\
│   │   ├── isr.s                # GDT/IDT/TSS, yield int 0x30, int 0x80, Ring 3 demo, CR3/CR2 e stubs ISR
│   │   ├── ports.dels           # Acesso a portas x86 I/O (inb/outb/io_wait/sti/cli/hlt)
│   │   ├── gdt.dels             # GDT 64-bit (Kernel + User 0x1B/0x23) e TSS 64-bit (0x28, rsp0)
│   │   ├── pic.dels             # Remapeamento do PIC 8259A Master/Slave e mascaras/EOI
│   │   └── idt.dels             # IDT (0..48 + gate DPL=3 em int 0x80), #PF (CR2) & IsrDispatch
│   ├── drivers\
│   │   ├── console.dels         # Driver VGA modo texto (0xB8000, cursor HW, scroll, dec)
│   │   ├── serial.dels          # Driver de porta serial UART (COM1 0x3F8 TX/RX, hex/dec)
│   │   ├── pit.dels             # Driver do Timer PIT 8254 (IRQ 0 a 100 Hz)
│   │   └── keyboard.dels        # Teclado PS/2 IRQ-safe (ring buffer 128 B + SpinLock)
│   ├── mm\
│   │   ├── multiboot.dels       # Parser Multiboot 1 (MultibootInfo, MmapEntry, Module)
│   │   ├── pmm.dels             # Physical Memory Manager (Bitmap 4 KB, protecao InitRD)
│   │   ├── heap.dels            # Heap do Kernel (GetMem/FreeMem com split e coalizao)
│   │   └── vmm.dels             # VMM 4 KB (PML4..PT, PTE bitfield/union, VmmIsUserRange)
│   ├── fs\
│   │   ├── vfs.dels             # Camada VFS (VfsOps C-ABI em packed record, VfsFindBySpan/VfsRead)
│   │   ├── tarfs.dels           # Leitor InitRD POSIX USTAR (512 B) via modulo Multiboot
│   │   └── elf64.dels           # Loader ELF64 (PT_LOAD + Ring 3 + zero .bss + rollback)
│   ├── sched\
│   │   ├── spinlock.dels        # SpinLock freestanding (AtomicCompareExchange/Store/Load + fences)
│   │   ├── sched.dels           # TCB, TaskSpawn, TaskSpawnUserMapped (Ring 3), TSS rsp0 e reap
│   │   └── syscall.dels         # Despachante de syscalls int 0x80 (write, yield, exit, getpid)
│   ├── shell\
│   │   └── shell.dels           # Shell interativo (help/mem/tasks/uptime/ls/cat/user/exec/test/clear/reboot)
│   └── kernel.dels              # Ponto de entrada do kernel (kmain), auto-testes e DelSafePanic
├── user\
│   ├── hello.s                  # Programa de usuario ELF64 real (.text/.rodata/.bss) em Ring 3
│   └── user.ld                  # Linker script de usuario (base 0x40000000, paginas de 4 KB)
├── initrd\                      # Assets do InitRD (+ build\hello.elf) empacotados em build\initrd.tar
├── generated\                   # Units Pascal (.pas) geradas pelo delsafec (versionadas)
├── generated_c\                 # Headers/fontes C99 (.h/.c) gerados pelo delsafec (versionados)
├── build\                       # Binários compilados (.o, .ppu, kernel64.elf, kernel.elf)
├── tests\
│   └── expected_serial.log      # Baseline da saída serial para regressão no QEMU
├── scripts\
│   ├── build.ps1                # Pipeline GAS Intel + delsafec + ppcx64 + ld + objcopy
│   └── run.ps1                  # Execução no QEMU (inclui flag -Test headless)
├── PLANO_SAFIRA.md
└── README.md                    # Documentação do projeto
```

---

## 3. Fases de Implementação (Roadmap)

### Fase 1: O "Hello World" Bare-Metal e Migração DelSafe (Fundação) [CONCLUÍDA]
- [x] Criar a estrutura de diretórios e o script de build automatizado em PowerShell (`scripts\build.ps1`).
- [x] Escrever o `boot.s` com cabeçalho Multiboot e transição para Long Mode 64-bit usando o GNU Assembler (GAS - Sintaxe `.intel_syntax noprefix`).
- [x] Criar a unidade `system.pas` minimalista contendo os tipos primitivos (`Int8..UInt64`, `PtrUInt`, etc.) e stubs exigidos pelo compilador FPC.
- [x] Adicionar suporte `--freestanding`, `--unit`, `PtrFromAddr<T>`/`AddrOf`, `expr as TargetType`, `packed record`, `extern asm`, `@cfg(freestanding)` e `DelSafePanic` ao compilador `DelSafe`.
- [x] Migrar os drivers iniciais (`ports.dels`, `serial.dels`, `console.dels`) e o `kernel.dels` para DelSafe, gerando units em `generated\*.pas` compiladas pelo `ppcx64`.
- [x] Gerar o binário `kernel.elf` e validar a saída serial no QEMU via `scripts\run.ps1 -Test` contra `tests\expected_serial.log`.

### Fase 1.5: Paridade do Backend C99 Freestanding [CONCLUÍDA]
**Objetivo:** compilar os mesmos módulos DelSafe do kernel (`ports.dels`, `serial.dels`, `console.dels`, `kernel.dels`) **sem modificá-los** via `delsafec emit c --unit --freestanding`, linkar com `boot.o` + `linker.ld` e validar o mesmo comportamento no `scripts\run.ps1 -Test` (`tests\expected_serial.log`).

- [x] **Preâmbulo C99 Freestanding (zero `libc`) em `uDelSafeEmitterC.pas`:** emitir apenas `<stdint.h>`, `<stdbool.h>` e `<stddef.h>` em `--freestanding` (sem `<stdio.h>`, `<stdlib.h>`, `<string.h>`, `<assert.h>` ou `<math.h>`), omitir `int main`, definir `DELSAFE_EXPORT` para ELF freestanding e usar inicialização zero C99 (`= {0}`) sem depender de `memset` externo.
- [x] **Contratos (`require`/`ensure`) e `Assert` -> `DelSafePanic`:** declarar `extern void DelSafePanic(const char* msg, const char* fileName, int32_t line);` nos módulos freestanding que não a definem e baixar contratos/asserts para chamar `DelSafePanic`.
- [x] **Emissão Modular `.h` + `.c` (`--unit --freestanding`):** gerar `<modulo>.h` (include guard, `#include "<import>.h"`, constantes/tipos públicos e protótipos `extern`) e `<modulo>.c` (símbolos privados como `static` + protótipos `static` antecipados para evitar colisões como `HEX_CHARS` e problemas de ordem como `KernelProfileName`/`SerialIsTransmitEmpty`), ativando `InterfaceOnly` nos imports em `delsafec.lpr`.
- [x] **Tradução automática conservadora de Inline `asm ... end asm;` Intel:** restringir a inferência de operandos nomeados `%[var]` e *clobbers* automáticos a uma *allowlist* segura e conhecida de instruções x86_64 de sistema (`mov`, `in`, `out`, `cli`, `sti`, `hlt`, `lgdt`, `lidt`, `ltr`, etc.) compiladas com `-masm=intel`, mantendo a sintaxe atual sem alterar `ports.dels`. Emitir **erro explícito de compilação (`E0951`)** se aparecer uma instrução fora da *allowlist* (ou com *clobbers* implícitos não mapeados, nunca chutando), recomendando `extern asm` (arquivo `.s`) ou *constraints* explícitas opcionais no futuro para blocos complexos.
- [x] **Pipeline `scripts\build.ps1 -Backend pascal | c`:** manter `pascal` como padrão e, quando `-Backend c`, salvar headers/fontes C99 versionados em `generated_c\`, compilar com `clang --target=x86_64-none-elf -std=c99 -ffreestanding -masm=intel -mcmodel=small -mno-red-zone -mno-sse -mno-sse2 -mno-mmx -fno-stack-protector -fno-pic -fno-pie -O1 -c` (com detecção opcional de `x86_64-elf-gcc`), linkar `boot.o` + `*.o` via `x86_64-elf-ld` e validar no QEMU (`.\scripts\run.ps1 -Test`).
- [x] **Testes adicionais de unit C99 no DelSafe:** validado `--unit --freestanding` modular multi-módulo com isolamento `static` (`HEX_CHARS`), `DelSafePanic` em contratos/asserts, `asm` inline com variáveis locais em `clang --target=x86_64-none-elf`, rejeição `E0951` e teste na suíte `delsafec test --target=all`.

### Fase 2: Drivers de Entrada/Saída e Debug [CONCLUÍDA]
- [x] Base inicial de `console.dels` (`ConsoleInit`, `ConsoleClear`, `ConsoleWriteStr`, `ConsoleWriteLn`, `ConsoleWriteHex`, `ConsoleSetColor` com `contract require`).
- [x] Base inicial de `serial.dels` (COM1 `0x3F8`: `SerialInit`, `SerialWriteStr`, `SerialWriteLn`, `SerialWriteHex`, `SerialWriteDec`).
- [x] Expandido `console.dels` com controle/habilitação do cursor VGA por hardware via `0x3D4`/`0x3D5` (`ConsoleEnableCursor`, `ConsoleDisableCursor`, `ConsoleSetCursor`), `ConsoleWriteDec`, tratamento de `\r`/`\b`/`\t` e rolagem automática (*scroll*), mais `IoWait`/`EnableInterrupts` em `ports.dels` — validado no QEMU em `-Backend pascal` e `-Backend c`.

### Fase 3: Tabelas de CPU e Interrupções [CONCLUÍDA]
- [x] Implementada a GDT 64-bit em `src\arch\gdt.dels` (`packed record`, seletores `0x08`/`0x10`) + `gdt_load` em `src\arch\isr.s`.
- [x] Implementada a IDT (256 entradas) em `src\arch\idt.dels` + 48 stubs em `src\arch\isr.s` e `IsrDispatch` (`^InterruptFrame`) capturando exceções de CPU (`0..31`) e despachando IRQs (`32..47`).
- [x] Remapeados os chips PIC 8259A Master/Slave (`0x20`/`0x28`) em `src\arch\pic.dels` via `ports.dels` (`PicRemap`, `PicSetMask`, `PicClearMask`, `PicSendEoi`).
- [x] Adicionados driver do Timer PIT 8254 em `src\drivers\pit.dels` (IRQ 0 a 100 Hz com validação determinística de ticks no boot) e driver de teclado PS/2 Set 1 em `src\drivers\keyboard.dels` (IRQ 1 com Shift, Backspace, Tab e Enter).
- [x] Validado em QEMU headless (`scripts\build.ps1` + `scripts\run.ps1 -Test`) nos dois backends: **Free Pascal** (`43168 bytes`) e **Clang C99** (`18944 bytes`).

### Fase 4: Gerenciamento de Memória (Physical Memory Manager) [CONCLUÍDA]
- [x] Interpretar a estrutura `multiboot_info_t` enviada pelo QEMU (`eax`/`ebx` salvos em `boot.s` → `kmain(mbMagic, mbInfoAddr)` e mapeamento de identidade expandido para 128 MB em `pd_table[0..63]`) usando `packed record`, `PtrFromAddr<T>` e `OffsetOf` em `src\mm\multiboot.dels`.
- [x] Implementar o alocador de blocos físicos de 4 KB (`src\mm\pmm.dels`) com bitmap (`BitTest`/`BitSet`/`BitClear`), zeragem com `VolatileWrite<UInt64>`, proteção de `_kernel_end` (`kernel_end_addr` em `isr.s`) + região Multiboot, e alinhamento 4 KB garantido em ambos os backends (`@align(4096)` + ajuste `PmmBitmapBase` em `PmmBitmapStorage: array[1024] of UInt64` para contornar o limite de `VARMIN` 16 B do FPC 3.2.2).
- [x] Criar o alocador de heap dinâmico do kernel (`GetMem` e `FreeMem` em `src\mm\heap.dels`) apoiado em `PmmAllocContiguous` com alinhamento de 16 bytes, *splitting* e coalizão bidirecional de blocos livres, validado por auto-testes determinísticos em `kmain` no QEMU (`-Backend pascal`: `60064 bytes`, `[PASS]`; `-Backend c`: `25680 bytes`, `[PASS]`).

### Fase 5: Concorrência e Multitarefa (O Estilo Toro) [CONCLUÍDA]
- [x] Criar o `SpinLock` freestanding IRQ-safe em `src\sched\spinlock.dels` (`AtomicCompareExchange<UInt32>`, `AtomicStore`, `AtomicLoad`, `MemoryFence`, `CompilerFence`, `CpuRelax` + `irq_save_disable`/`irq_restore` em `isr.s`) e as estruturas `TaskContextFrame` (176 B) / `TaskControlBlock` (TCB com `cdecl procedure(arg: USize)`) em `src\sched\sched.dels`.
- [x] Implementar chaveamento de contexto unificado via `InterruptFrame` (`IsrDispatch` retornando `nextRsp` em `rax` → `mov rsp, rax` + `iretq` em `isr.s`), `TaskSpawn` (pilha de 16 KB alocada no PMM), `TaskTrampoline`, `TaskExit` e `TaskYield` cooperativo via interrupção de software `int 0x30` (vetor 48).
- [x] Implementar escalonamento round-robin preemptivo no Timer PIT (`IRQ 0`, `SCHED_QUANTUM = 2`, EOI antes da troca) + `SchedReapFinished`, validados por auto-testes determinísticos em `kmain` no QEMU (`-Backend pascal`: `77144 bytes`, `[PASS]`; `-Backend c`: `31148 bytes`, `[PASS]`, zero vazamento de frames).

### Fase 6: Shell Interativo no Kernel (Ring 0) + Fila de Teclado IRQ-Safe [CONCLUÍDA]
- [x] Substituir o eco direto na IRQ 1 (`src\drivers\keyboard.dels`) por um *ring buffer* circular de 128 B protegido por `SpinLock` (`KeyboardPushChar` / `KeyboardHasChar` / `KeyboardTryReadChar`), mais leitura RX em `src\drivers\serial.dels` (`SerialHasData` / `SerialTryReadChar`), desacoplando a IRQ do consumo.
- [x] Criar uma tarefa dedicada de Shell (`src\shell\shell.dels` → `ShellTaskMain`) escalonada em paralelo pelo `sched.dels` (com edição básica via Backspace e prompt `safira>`).
- [x] Implementar comandos interativos (`help`, `mem`, `tasks`, `uptime`, `clear`, `test`, `reboot`) com parsing zero-copy via `Span<UInt8>`/`SubSpan`, validados por auto-testes + smoke test interativo no QEMU nos dois backends (`-Backend pascal`: `97520 bytes`, `[PASS]`; `-Backend c`: `39932 bytes`, `[PASS]`).

### Fase 7: Gerenciador de Memória Virtual 4 KB (VMM & Page Fault Handler) [CONCLUÍDA]
- [x] Substituir o mapeamento estático de 2 MB de `boot.s` por paginação dinâmica de 4 KB alocada via PMM (`src\mm\vmm.dels`: `PML4 → PDPT → PD → PT`, 32.767 páginas mapeadas em `[0x1000 .. 128 MB)` com página `0x0` como guarda de ponteiro nulo) usando `VmmInit`, `VmmMapPage`, `VmmUnmapPage`, `VmmVirtToPhys` e `vmm_load_cr3`/`vmm_invlpg` em `src\arch\isr.s`.
- [x] Modelar entradas PTE com `PteBits` (`packed record` com bitfields `Bool : 1` / `UInt64 : 40`) + `PteEntry` (`union`) e validar o layout exato (`$8000000020000007`) e mapeamento dinâmico fora dos 128 MB (`0x20000000`) nos dois backends (`-Backend pascal`: `106052 bytes`, `[PASS]`; `-Backend c`: `44552 bytes`, `[PASS]`).
- [x] Implementar o handler específico de `#PF` (vetor 14) em `src\arch\idt.dels` lendo `CR2` (`VmmReadFaultAddr`) e exibir estatísticas de `CR3`/`paginas_mapeadas` no comando `mem` do Shell.

### Fase 8: VFS + InitRD (TarFS via Módulos Multiboot) [CONCLUÍDA]
- [x] Estender `src\mm\multiboot.dels` (`MultibootModule`, `MbHasModules`, `MbGetModuleCount`, `MbGetModulePtr`) e `src\mm\pmm.dels` para interpretar e proteger as regiões de memória carregadas via `qemu -initrd` (`build\initrd.tar`, `4096 bytes`).
- [x] Implementar o leitor somente-leitura **TarFS (USTAR POSIX 512 B)** em `src\fs\tarfs.dels` (`TarHeader`, `TarFsVerifyLayout`, `TarParseOctal`, `TarFsReadCallback`) montando os arquivos `initrd\readme.txt`, `initrd\motd.txt` e `initrd\version.txt` no boot.
- [x] Criar a camada **VFS** em `src\fs\vfs.dels` (`VfsOps` com ponteiro `cdecl function(...) return USize` em `packed record`, `VfsRegisterFile`, `VfsFindBySpan`, `VfsRead`) e comandos `ls` / `cat <arq>` em `src\shell\shell.dels`, validados no QEMU nos dois backends (`-Backend pascal`: `119404 bytes`, `[PASS]`; `-Backend c`: `49204 bytes`, `[PASS]` + smoke test interativo ao vivo).

### Fase 9: TSS, Isolamento Ring 3 (User Mode) e Syscalls [CONCLUÍDA]
- [x] Adicionar segmentos de usuário 64-bit (`0x18`/`0x20` → RPL 3 `0x1B`/`0x23`) e descritor **TSS (Task State Segment, 104 B)** em `src\arch\gdt.dels` (`Tss64`, `GdtSetKernelStack`, `GdtVerifyTssLayout`) + `tss_load` (`ltr`) em `src\arch\isr.s` com `TSS.rsp0` atualizado dinamicamente em cada troca de contexto em `src\sched\sched.dels`.
- [x] Implementar entrada real em **Ring 3** via `TaskSpawnUser` (`iretq` para `cs=$001B`, `ss=$0023` mapeando código/pilha de usuário em `0x40000000`/`0x40004000` com `VMM_USER` e isolamento de `PDPT[0]` do kernel validado por `VmmIsUserRange`).
- [x] Implementar o gate `int 0x80` (`DPL=3`, flags `$EE`) em `src\arch\idt.dels`, o despachante `src\sched\syscall.dels` (`SYS_WRITE`, `SYS_YIELD`, `SYS_EXIT`, `SYS_GETPID`), programa demo em Ring 3 em `isr.s` e o comando `user` no Shell (`src\shell\shell.dels`), validados no QEMU nos dois backends (`-Backend pascal`: `135872 bytes`, `[PASS]`; `-Backend c`: `54256 bytes`, `[PASS]`, zero vazamento de frames e smoke test `user` ao vivo).

### Fase 10: Loader ELF64 em Ring 3 + `exec <arq>` do TarFS [CONCLUÍDA]
- [x] Criar programa real de usuário x86_64 em `user\hello.s` + `user\user.ld` (base `0x40000000`, `.text`/`.rodata`/`.bss` alinhados em 4 KB, validando `.bss` zerado e executando `SYS_GETPID`, `SYS_WRITE`, `SYS_YIELD` e `SYS_EXIT(77)`), empacotado em `build\initrd.tar` pelo `scripts\build.ps1`.
- [x] Generalizar o rastreamento de múltiplas páginas de usuário em `src\sched\sched.dels` (`TaskSpawnUserMapped`, `userVirtPages`/`userPhysPages`, pilha em `0x40040000` e limpeza automática no `SchedReapFinished`) e criar o loader `src\fs\elf64.dels` (`Elf64Ehdr`, `Elf64Phdr`, `Elf64VerifyLayout`, `Elf64SpawnFromVfs` com validação de cabeçalho, faixa de usuário, carga `PT_LOAD`, zero `.bss` e rollback completo em erro).
- [x] Adicionar o comando `exec <arq>` em `src\shell\shell.dels` e auto-testes em `src\kernel.dels` (rejeição de não-ELF sem vazamento + 2 ciclos completos de `hello.elf` com `exit=77`), validados no QEMU nos dois backends (`-Backend pascal`: `151380 bytes`, `[PASS]`; `-Backend c`: `58508 bytes`, `[PASS]` + smoke test `ls` / `exec hello.elf` ao vivo).

### Fase 11: Espaços de Endereçamento por Processo (`CR3`) + Userland em DelSafe
- [ ] Adicionar clonagem do espaço do kernel em `src\mm\vmm.dels` (`VmmCreateAddressSpace`, `VmmDestroyAddressSpace`, mapeamento em uma `PML4` própria por processo) e troca automática de `CR3` no `SchedSelectNextAndSwitch` (`sched.dels`) — permitindo vários processos ELF64 isolados simultaneamente em `0x40000000` sem conflito entre si.
- [ ] Criar biblioteca de User Mode em DelSafe (`user\libuser.dels` + `user\crt0.s`) compilada com `--freestanding` (wrappers de syscalls `SysWrite`, `SysYield`, `SysExit`, `SysGetPid`, `SysUptime`, `SysRead`) e compilar novos binários ELF64 (`fib.elf`, `shell_user.elf`) em DelSafe para o `initrd.tar`.
- [ ] Expandir `src\sched\syscall.dels` com `SYS_UPTIME` e `SYS_READ` (leitura segura da fila de teclado/serial para buffer validado via `VmmIsUserRange`).

### Fase 12: Sleep/Bloqueio no Scheduler + IPC por Pipes entre Processos
- [ ] Adicionar estados `TASK_SLEEPING` (com `wakeTick: UInt64`) e `TASK_BLOCKED` ao `TaskControlBlock` (`sched.dels`), acordando tarefas automaticamente em `SchedOnTimerTick` sem desperdício de CPU em *busy-wait*.
- [ ] Implementar a syscall `SYS_SLEEP (ms)` e primitivas de **IPC por Pipes** (`src\ipc\pipe.dels` com ring buffer + `SpinLock` e syscalls `SYS_PIPE`, `SYS_READ_FD`, `SYS_WRITE_FD`) permitindo comunicação produtor/consumidor entre duas tarefas Ring 3 concorrentes.
- [ ] Adicionar comando `execbg <arq>` no Shell e testes determinísticos de dois processos ELF64 trocando mensagens via Pipe no QEMU nos dois backends.

### Fase 13: Barramento PCI + Armazenamento em Disco (`VirtIO-Blk` / ATA PIO) + FS Persistente
- [ ] Criar enumerador PCI em `src\drivers\pci.dels` (portas `0xCF8`/`0xCFC`: detecção de `vendorId`, `deviceId`, BARs e IRQ routing usando `packed record` + `OffsetOf`).
- [ ] Implementar driver de bloco (`ATA PIO` ou `VirtIO-Blk` legado/PCI com anéis DMA em páginas alocadas pelo PMM e `VolatileRead`/`VolatileWrite`) lendo e gravando setores de 512 B em uma imagem de disco no QEMU (`-drive`).
- [ ] Estender o `VFS` (`src\fs\vfs.dels`) para suportar montagem de filesystem gravável (`writeFn` no `VfsOps` + `create`/`rm`) e comandos `write <arq> <texto>` / `rm <arq>` no Shell com persistência validada entre reinicializações no QEMU.

### Fase 14: Rede Bare-Metal (`E1000` / `VirtIO-Net`) + Ethernet / ARP / IPv4 / ICMP
- [ ] Implementar driver de placa de rede (`Intel E1000` via BAR0 MMIO ou `VirtIO-Net` no QEMU `-nic`) com anéis de descritores TX/RX (`packed record`, `@align(4096)` / alinhamento físico, interrupção de RX na IDT).
- [ ] Implementar pilha de rede minimalista zero-copy (`Span<UInt8>` + `packed record` big-endian) com camadas **Ethernet II**, **ARP** e **IPv4 + ICMP Echo** (`src\net\`).
- [ ] Adicionar comandos `netinfo` e `ping <ip>` no Shell testando resposta ARP/ICMP contra a rede user-mode (`SLIRP` `10.0.2.2`) do QEMU.

### Fase 15: ACPI + APIC / SMP Multi-Core + Framebuffer Gráfico
- [ ] Implementar parser básico de tabelas **ACPI** (`RSDP` → `RSDT` → `MADT`) usando `Span<T>` / `VmmMapPage` para descobrir núcleos de CPU e endereços do **Local APIC / IOAPIC**.
- [ ] Inicializar o **Local APIC** e acordar um segundo núcleo (`AP` via `INIT-SIPI-SIPI` em `qemu -smp 2`), validando execução paralela real protegida pelos `SpinLock`s atômicos do DelSafe `v0.6.0`.
- [ ] Configurar **Framebuffer Linear Gráfico** (Multiboot VBE ou `bochs-vbe` `BGA` no QEMU) com renderização de texto bitmap 8×16, caixas e prompt visual em modo gráfico de alta resolução.

### Melhorias de Ferramentas DelSafe (Linter Opcional `L007`) [CONCLUÍDA]
- [x] **Regra `L007` (`ptr-from-addr-style`) em `uDelSafeLinter.pas` e `uDelSafeProject.pas`:** verifica exclusivamente conversões **inteiro -> ponteiro bruto (`^T`)** (`PtrFromAddr<T>(addr)` vs `addr as ^T`), sem gerar falsos positivos em outros usos de `as` (`Char as UInt8`, `@buf[0] as CStr`, `p as USize`, etc.).
- [x] **Configuração hierárquica em 3 níveis + CLI (em ordem de precedência):**
  1. Flag de CLI: `delsafec lint --ptr-style=both|intrinsic|cast`
  2. Exceção pontual no código: `@allow(ptr-from-addr-style)` em módulo ou função
  3. `lint.overrides` por pasta/padrão de arquivos no `delsafe.json` (ex.: `src/drivers/*.dels` com `"intrinsic"` enquanto o núcleo usa `"cast"`)
  4. Configuração global no `delsafe.json`: `lint.ptr_from_addr_style` (`"both"` padrão | `"intrinsic"` | `"cast"`) e `lint.ptr_from_addr_severity` (`"hint"` | `"warning"` | `"error"`)
- [x] **Auto-fix (`--fix`):** `L007` marcada como `Fixable = True` convertendo automaticamente entre `addr as ^T` e `PtrFromAddr<T>(addr)`.
- [x] **Documentação e testes:** atualizado `C:\Users\Pichau\Documents\DelSafe\CHANGELOG.md`, `CLI_GUIDE.md`, e adicionado `tests\language\memory\lint_allow_attr_test.dels` + validação end-to-end em projetos e no `Kernel_Safira`.

### Melhorias Planejadas da Linguagem DelSafe para Evolução do Kernel (Sob Demanda)
> Sincronizadas com a **Phase 62** em `C:\Users\Pichau\Documents\DelSafe\docs\planning\DEVELOPMENT_ROADMAP.md`. Cada recurso será implementado no compilador `DelSafe` (com atualização correspondente do `DelSafe/CHANGELOG.md` e suíte `tests/freestanding/`) à medida que as próximas fases do Kernel Safira exigirem:

- **Fase 2–3 (Drivers MMIO, GDT/IDT, PIC, PIT, Teclado PS/2):**
  - [x] **MMIO `volatile` (`VolatileRead<T>` / `VolatileWrite<T>`)**: implementado em Phase 62.1 (`E0312` fora de `unsafe`, `*(volatile T*)` em C99 e `{$PUSH}{$OPTIMIZATION OFF}` em FPC) e adotado em `src\drivers\console.dels` (VGA `0xB8000`).
  - [x] **Atributos de rotina de sistemas (`@noreturn`, `@naked`) e ponteiros de função C-ABI em `packed record`**: implementados até DelSafe `v0.6.0` (Phase 62); `@noreturn` já aplicado em `HaltForever` (`ports.dels`) e `DelSafePanic` (`kernel.dels`).
- **Fase 4 (PMM, Paginação 4 KB, Multiboot / ACPI / Heap):**
  - [x] **Alinhamento explícito e seções de linker (`@align(N)`, `@section("...")`)**: implementado em Phase 62.2 (`__attribute__((aligned(N), section("...")))` em C99 e `{$CODEALIGN ...}` em FPC); observação no FPC 3.2.2: `{$CODEALIGN VARMIN=4096}` é limitado internamente pelo FPC a 16 bytes em `.bss`, tratado em `pmm.dels` via `PmmBitmapStorage` + alinhamento de ponteiro `4096` B em `PmmInit`.
  - [x] **Views/Slices sem alocação (`Span<T>` / `Slice<T>`) e `AlignOf(T)` / `OffsetOf(T, field)` em `comptime`**: implementados até DelSafe `v0.6.0` (Phase 62); `OffsetOf` já validado em `multiboot.dels`.
  - [x] **`union` (`union record` / variant) e ergonomia para descritores de hardware (`bitfields` / helpers de bits)**: `BitTest`/`BitSet`/`BitClear`/`BitExtract`/`BitInsert` e `bitfield`/`union` implementados até DelSafe `v0.6.0` (Phase 62); helpers de bits adotados no PMM (`src\mm\pmm.dels`).
- **Fase 5 (Multitarefa, Preempção, Spinlocks & SMP):**
  - [x] **Atômicos e barreiras de memória em `--freestanding`**: implementados até DelSafe `v0.6.0` e validados em `src\sched\spinlock.dels` e `src\kernel.dels` nos dois backends (`AtomicLoad`/`Store`/`FetchAdd`/`CompareExchange`, `MemoryFence`, `CompilerFence`, `CpuRelax`).
- **Pendências / Ajustes Reportados ao Compilador DelSafe (encontrados nas Fases 4–8):**
  - [ ] **Colisão `fn` variável local vs sintaxe lambda (`E0001`):** `var fn: cdecl procedure(...)` compila na declaração, mas `fn(arg)` dispara `Expected "=>" or "begin" in lambda body` *(pendente re-teste com variável chamada `fn`; `sched.dels` usa `entryFn`)*.
  - [x] **`Default(array[N] of T)` sugerido pelo `E0381`:** corrigido no DelSafe e validado em `src\shell\shell.dels` (`Default(array[32] of UInt8)` e `Default(array[128] of UInt8)` nos dois backends; `fpc_zeromem`/`FillChar` adicionados em `src\rtl\system.pas`).
  - [x] **`typedef` duplicado `DelSafeCFn_*` em `--unit --freestanding` (C99):** corrigido no DelSafe — `idt.c` e `kernel.c` compilam no Clang C99 com zero warnings `-Wtypedef-redefinition`.
  - [x] **Diagnóstico de `@align(4096)` em `.bss` no backend Pascal (FPC 3.2.2):** corrigido no DelSafe emitindo aviso explícito sobre o limite de 16 bytes do FPC 3.2.2 (`PmmBitmapStorage` mantém ajuste dinâmico de 4 KB no `pmm.dels`).
  - [x] **Ponto e vírgula faltando em `DelSafeSpanAt`/`DelSafeSubSpan` `--freestanding` (Pascal):** corrigido no DelSafe — `generated\shell.pas` compila normalmente no FPC.
  - [x] **Macro `DELSAFE_BITPACKED` ausente no preâmbulo `.h` (`--unit --freestanding` C99):** corrigido no DelSafe — `generated_c\vmm.h` e `vmm.c` compilam sem erros e passam `VmmVerifyPteLayout()` no Clang C99.
  - [x] **Aliasing cross-unit de tipos sintetizados (`Span<T>`, `CFn`, `Option<T>`, `Result<T,E>`) no emissor Pascal `--unit --freestanding`:** corrigido em `uDelSafeEmitterPascal.pas` — validado passando `Span<UInt8>` e callbacks C-ABI entre `tarfs.pas`, `shell.pas`, `kernel.pas` e `vfs.pas` no FPC 3.2.2.

---

## 4. Ferramentas Locais Detectadas

* **Compilador DelSafe:** `C:\Users\Pichau\Documents\DelSafe\bin\delsafec.exe`
* **Free Pascal Compiler (x86_64):** `C:\lazarus\fpc\3.2.2\bin\x86_64-win64\ppcx64.exe` (e `fpc.exe`)
* **Clang (Cross C99 ELF):** `C:\msys64\ucrt64\bin\clang.exe` (v23.1.5, `--target=x86_64-none-elf`, com detecção opcional de `x86_64-elf-gcc`)
* **QEMU (x86_64):** `C:\msys64\ucrt64\bin\qemu-system-x86_64.exe` (e `qemu-system-i386.exe`)
* **GNU Cross Binutils (`x86_64-elf`):** `x86_64-elf-as.exe`, `x86_64-elf-ld.exe` e `x86_64-elf-objcopy.exe` (MSYS2 / OSDev)
