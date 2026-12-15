# Arquitetura do Kernel Safira — Fase 1 (Detalhamento Tcnico)

Este documento explica exatamente como a teoria de Sistemas Operacionais foi traduzida em linhas de cdigo no **Kernel Safira**.

---

## 1. Linha do Tempo da Execuo (Passo a Passo)

Veja o que acontece no processador a cada frao de milissegundo quando voc executa `.\scripts\run.ps1`:

```
               [ 0 ms ] QEMU l 'kernel.elf' do disco
                           │
                           ▼
               [ 1 ms ] QEMU valida o cabealho Multiboot 1 (0x1BADB002)
                           │
                           ▼
               [ 2 ms ] QEMU copia o binrio para a RAM fsica em 1 MB (0x100000)
                           │
                           ▼
               [ 3 ms ] A CPU salta para o smbolo '_start' em boot.asm (32-bit Protected Mode)
                           │
                           ├─► Desativa interrupes de hardware (cli)
                           ├─► Define a pilha provisria (esp = stack_top)
                           ├─► Conecta PML4[0] -> PDPT[0] -> PD[0] (2MB Huge Page em 0x0)
                           ├─► Ativa o bit PAE no registrador CR4
                           ├─► Carrega o endereo da PML4 no registrador CR3
                           ├─► Ativa o bit Long Mode (LME) no registrador MSR EFER (0xC0000080)
                           ├─► Ativa o bit Paging (PG) no registrador CR0
                           ├─► Carrega a GDT de 64 bits (lgdt [gdt64.pointer])
                           └─► Executa Far Jump (jmp 0x08:long_mode_entry)
                           │
                           ▼
               [ 4 ms ] CPU acorda em Long Mode 64-bit real!
                           │
                           ├─► Recarrega registradores de segmento (DS, ES, FS, GS, SS)
                           ├─► Atualiza a pilha para 64 bits (rsp = stack_top)
                           └─► Executa 'call kmain'
                           │
                           ▼
               [ 5 ms ] Funo 'kmain' em Free Pascal assume o controle (kernel.pas)
                           │
                           ├─► SerialInit: Configura a UART 16550 na porta COM1 (0x3F8)
                           ├─► ConsoleInit: Aponta para 0xB8000, pinta tela de Azul e posiciona cursor
                           ├─► SerialWriteLn: Emite logs de diagnstico para o host
                           ├─► ConsoleWriteLn: Desenha o banner Safira e exibe endereos fsicos
                           └─► Retorna para o loop de espera segura da CPU (hlt)
```

---

## 2. O Segredo do Free Pascal em Bare-Metal (`system.pas`)

Por padro, todo compilador Pascal precisa de uma unidade especial chamada `System`. Se voc tentar compilar sem ela, o compilador aborta com um erro fatal:
```text
Fatal: Can't find unit system used by kernel
```

Se voc usar a `System` padro do Lazarus/FPC, ela tentar chamar rotinas de inicializao do Windows (como carregar a `kernel32.dll`) ou do Linux (como inicializar a `glibc`), o que causa falhas imediatas em bare-metal.

### Como o Safira resolve isso:
1. Criamos nossa prpria unit [system.pas](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/rtl/system.pas).
2. Compilamos com a flag `-Us`. A flag `-Us` avisa ao compilador: *"Eu sou o autor da unidade System; compile este arquivo como a raiz de tipos do sistema"*.
3. Usamos a flag `-n`. A flag `-n` diz ao compilador: *"No leia arquivos de configurao globais (`fpc.cfg`) nem busque units prontas do sistema operacional hospedeiro"*.

Isso permite que todo o poder da linguagem Pascal (tipagem forte, `records`, ponteiros, procedimentos, modularidade em `units`) seja utilizado sem nenhuma biblioteca externa!

---

## 3. Conectando Assembly com Pascal: A Conveno de Chamada

No arquivo [boot.s](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/boot/boot.s), executamos:
```gas
.extern kmain
call kmain
```

No arquivo [kernel.pas](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/kernel.pas), declaramos:
```pascal
procedure kmain; cdecl; [public, alias: 'kmain'];
```

### Por que estas diretivas so obrigatrias?
1. **`cdecl`**: Garante que o Free Pascal utilize a conveno padro de chamada da arquitetura (System V / x86_64 ABI), onde os argumentos e o ponteiro de retorno so organizados nos registradores esperados pelo Assembly.
2. **`[public, alias: 'kmain']`**: O Free Pascal normalmente aplica uma tcnica chamada *Name Mangling* (desfigurao de nomes para suportar namespaces e sobrecarga). Em vez de `kmain`, ele geraria um smbolo interno como `KERNEL_$$_KMAIN`. O parmetro `alias: 'kmain'` fora o compilador a exportar o smbolo com o nome literal `kmain`, permitindo que o linker conecte a instruo `call kmain` perfeitamente.

---

## 4. O Truque do Container ELF32 para o Multiboot 1

Existe uma particularidade tcnica muito interessante na especificao do **Multiboot 1**:
* O cabealho Multiboot 1 foi criado na era dos processadores de 32 bits.
* Por causa disso, o carregador Multiboot do QEMU (`qemu -kernel`) espera carregar um binrio no formato de container **ELF32**.
* Se voc passar um arquivo ELF de 64 bits puro (`ELF64`), o QEMU emite a seguinte mensagem de erro:
  `Cannot load x86-64 image, give a 32bit one.`

### A Soluo de Engenharia Adotada:
1. O compilador Free Pascal (`ppcx64`) e o NASM geram objetos nativos de 64 bits (`elf64-x86-64`).
2. O GNU Linker (`x86_64-elf-ld`) junta tudo e cria o binrio de 64 bits `kernel64.elf`.
3. Em seguida, usamos a ferramenta `x86_64-elf-objcopy` com a opo:
   ```powershell
   x86_64-elf-objcopy -O elf32-i386 build/kernel64.elf build/kernel.elf
   ```
4. Essa instruo envolve o nosso cdigo executvel de 64 bits em um cabealho de container ELF de 32 bits que o QEMU aceita com perfeio!
5. Quando o QEMU l o arquivo, ele carrega os bytes em `0x100000`, e o nosso cdigo em `boot.asm` faz a transio de hardware para Long Mode de 64 bits antes de chamar o Pascal!

---

## 5. Mapa da Memria Fsica do Kernel Safira

Abaixo est o layout da memria fsica configurado pelo nosso [linker.ld](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/boot/linker.ld) e pelo [boot.asm](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/boot/boot.asm):

```
+───────────────────────+ 0x00000000 (Incio da Memria RAM)
│   Tabela IVT / BDA    │ (Hardware Legado do PC)
+───────────────────────+ 0x000A0000
│   Memria VGA Grfica │
+───────────────────────+ 0x000B8000
│   Buffer VGA Modo     │ <-- Mapeado pelo driver console.pas
│   Texto 80x25 (4 KB)  │     (Cada caractere usa 2 bytes: ASCII + Cor)
+───────────────────────+ 0x000C0000
│   BIOS ROM / Expanso │
+───────────────────────+ 0x00100000 (1 MB - Ponto de Carga do Kernel)
│   .text (Cdigo)       │ <-- _start (boot.asm), kmain (kernel.pas), drivers
+───────────────────────+
│   .rodata (Constantes)│ <-- Strings literais e GDT de 64 bits
+───────────────────────+
│   .data (Variveis)   │ <-- Variveis globais inicializadas
+───────────────────────+
│   .bss                │ <-- Tabelas de Paginao (PML4, PDPT, PD)
│                       │     Pilha do Kernel (stack_top = 16 KB)
+───────────────────────+ _kernel_end (Fim do Binrio)
│   Memria Livre        │ <-- Ser gerenciada pelo Physical Memory Manager (Fase 4)
+───────────────────────+ 0x00200000 (2 MB - Fim da Huge Page Inicial)
```

---

## 6. Como os Drivers Fsicos Operam

### Driver de Console VGA ([console.pas](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/drivers/console.pas))
* **Endereo base:** `0x000B8000`.
* **Clculo do ndice linear:** `indice = (y * 80) + x`.
* **Composio de cada caractere:**
  ```pascal
  VGA_Buffer[indice] := Word(Byte(c)) or (Word(CurrentColor) shl 8);
  ```
* **Controle de Cursor:** Grava o registrador de ndice na porta `0x3D4` e o valor na porta `0x3D5`.
* **Rolagem (Scrolling):** Ao chegar na linha 25, o driver desloca as linhas 1..24 para cima e limpa a linha 24 com espaos em branco.

### Driver de Comunicao Serial UART ([serial.pas](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/drivers/serial.pas))
* **Porta Base:** `0x03F8` (COM1).
* **Taxa de transmisso (Baud Rate):** 38400 baud.
* **Polling Loop:** Antes de enviar um caractere, a funo `SerialWriteChar` l a porta `0x3FD` (Line Status Register) para verificar se o transmissor fsico da placa terminou de enviar o caractere anterior:
  ```pascal
  while (InPortB(0x3FD) and 0x20) = 0 do begin end;
  OutPortB(0x3F8, Byte(c));
  ```
* Isso garante transmisso sem perda de dados para o terminal da sua mquina.
