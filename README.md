# Kernel Safira (x86_64)

O **Kernel Safira** é um sistema operacional didático e autônomo (bare-metal) escrito em **DelSafe** (transpilado para **Object Pascal / Free Pascal** ou **C99 via Clang/GCC ELF** em modo `--freestanding`) e **Assembly x86_64 (GAS com sintaxe Intel)**, inspirado no [Toro Kernel](https://github.com/torokernel/torokernel).

Ele foi construído para rodar diretamente sobre o emulador **QEMU**, sem nenhuma dependência de bibliotecas de sistemas hospedeiros (como Windows ou Linux libc).

---

## Estrutura do Projeto

```
Kernel_Safira/
├── delsafe.json                 # Manifesto do projeto DelSafe ("profile": "freestanding", "as_unit": true)
├── src/
│   ├── boot/
│   │   ├── boot.s               # Multiboot 1 (32-bit) e transição para 64-bit Long Mode (GAS - sintaxe Intel)
│   │   └── linker.ld            # Script de linkagem posicionado em 1 MB (0x100000)
│   ├── rtl/
│   │   └── system.pas           # Unidade System bare-metal mínima do Free Pascal
│   ├── arch/
│   │   └── ports.dels           # Acesso a portas de I/O (in/out) e instruções cli/hlt em DelSafe + asm Intel
│   ├── drivers/
│   │   ├── console.dels         # Driver de vídeo VGA em modo texto (0xB8000) com contratos e unsafe
│   │   └── serial.dels          # Driver UART (COM1 0x3F8) para logs no terminal
│   └── kernel.dels              # Ponto de entrada do kernel (kmain) e manipulador DelSafePanic
├── generated/                   # Units Pascal geradas pelo delsafec (versionadas para revisão)
├── generated_c/                 # Headers/fontes C99 (.h/.c) gerados pelo delsafec -Backend c
├── tests/
│   └── expected_serial.log      # Baseline da saída serial para regressão automatizada
├── build/                       # Binários compilados (.o, .ppu, kernel.elf)
├── scripts/
│   ├── build.ps1                # Script PowerShell (-Backend pascal|c): GAS Intel + delsafec + FPC/Clang + LD
│   └── run.ps1                  # Script PowerShell para QEMU (suporta -Test para regressão headless)
├── doc/
│   ├── 01_TEORIA_SISTEMAS_OPERACIONAIS.md
│   ├── 02_ARQUITETURA_DO_SAFIRA_FASE1.md
│   └── 03_GUIA_DE_EXPERIMENTOS_E_ESTUDO.md
├── PLANO_SAFIRA.md              # Roadmap de desenvolvimento em 5 fases
└── README.md
```

---

## Como Compilar e Executar

### 1. Compilar o Kernel
No terminal PowerShell, vá até a pasta do projeto e execute:
```powershell
# Padrão (Free Pascal bare-metal):
.\scripts\build.ps1

# Opcional (C99 bare-metal via Clang --target=x86_64-none-elf ou x86_64-elf-gcc):
.\scripts\build.ps1 -Backend c
```
Esse script executa o pipeline completo:
1. Monta `src\boot\boot.s` com o **GNU Assembler (`x86_64-elf-as`)** em sintaxe Intel (`.intel_syntax noprefix`) gerando `build\boot.o`.
2. Transpila os módulos `.dels` (`ports`, `serial`, `console`, `kernel`) com `--unit --freestanding`:
   - Em `-Backend pascal`: gera `generated\*.pas` e compila `src\rtl\system.pas` (`-Us`) + units com `ppcx64`.
   - Em `-Backend c`: gera `generated_c\*.h` e `generated_c\*.c` (sem `libc`, com `DelSafePanic` e `asm` Intel traduzido) e compila com `clang --target=x86_64-none-elf -std=c99 -ffreestanding -masm=intel` (ou `x86_64-elf-gcc` se instalado).
3. Linka tudo com `x86_64-elf-ld` no arquivo `build\kernel64.elf`.
4. Converte o executável para o container `build\kernel.elf` compatível com o Multiboot 1 do QEMU.

### 2. Rodar no QEMU e Validar Regressão
```powershell
# Execução interativa com janela VGA + serial no terminal:
.\scripts\run.ps1

# Teste automatizado headless comparando saída serial com tests\expected_serial.log:
.\scripts\run.ps1 -Test
```

---

## Arquitetura e Fluxo de Inicialização

```
[QEMU -kernel]
      │
      ▼
1. src/boot/boot.s (_start em 32-bit Protected Mode, GAS Intel)
      │
      ├─► Configura tabelas de paginação (PML4 -> PDPT -> PD com página de 2MB)
      ├─► Ativa o bit PAE (Physical Address Extension) no registrador CR4
      ├─► Carrega a raiz da página no CR3
      ├─► Habilita o bit Long Mode no EFER MSR (0xC0000080)
      ├─► Ativa a Paginação no registrador CR0
      ├─► Carrega a GDT de 64 bits (lgdt)
      └─► Salto distante (jmp GDT_CODE:long_mode_entry)
      │
      ▼
2. long_mode_entry (64-bit Long Mode)
      │
      ├─► Configura pilha (movabs rsp, offset stack_top)
      └─► Chama o símbolo exportado 'kmain' (cdecl; public name 'kmain')
      │
      ▼
3. src/kernel.dels -> generated/kernel.pas (kmain)
      │
      ├─► Inicializa UART Serial (COM1 0x3F8) e Console VGA (0xB8000 via PtrFromAddr<UInt16>)
      ├─► Valida contratos em tempo de execução via DelSafePanic
      ├─► Imprime banner de boas-vindas e endereços (as USize / AddrOf)
      └─► Retorna para o loop de espera seguro (HLT)
```

---

## Próximos Passos (Fase 2 e 3)
* **GDT & TSS em DelSafe (`packed record`)**: Criar descritores dinâmicos de código e dados.
* **IDT & Interrupções (`extern asm`)**: Tratar exceções da CPU (divisão por zero, Page Faults).
* **Controlador PIC 8259A**: Habilitar o timer do sistema (PIT) e teclado PS/2.
