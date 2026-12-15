# Teoria de Sistemas Operacionais — Do Silcio ao Kernel

Este documento serve como referncia terica completa para entender como um computador funciona em nvel de mquina e o que um **Sistema Operacional** realmente faz nos bastidores.

---

## 1. O que  um Sistema Operacional?

Em termos simples, um Sistema Operacional (SO)  o primeiro programa que assume o controle total do computador aps a inicializao e atua como uma **ponte entre o hardware e os programas**.

Sem um SO, cada software precisaria:
* Escrever comandos diretos para os circuitos do disco rgido ou SSD para gravar arquivos.
* Conversar diretamente com a placa de vdeo para desenhar pixels ou caracteres.
* Controlar cada pulso eltrico do teclado ou placa de rede.

O ncleo do SO  chamado de **Kernel**. O kernel gerencia:
1. **Processador (CPU):** Escalonamento de tarefas, diviso de tempo, mudana de contexto.
2. **Memria RAM:** Alocao fsica, memria virtual e isolamento entre programas.
3. **Dispositivos de Entrada/Sada (I/O):** Drivers para teclado, vdeo, discos, redes.
4. **Segurana e Privilgios:** Proteo de memria para que um aplicativo no conserte ou trave outro.

---

## 2. O que significa "Bare-Metal"?

Desenvolver em **Bare-Metal** ("metal puro") significa escrever cdigo que roda **diretamente sobre os circuitos da CPU e da placa-me**, sem:
* Nenhum sistema operacional hospedeiro por baixo (sem Windows, sem Linux).
* Nenhuma biblioteca padro convencional (sem a `libc` do C, sem as DLLs do Windows, sem a RTL tradicional do Pascal).
* Nenhuma funo de alto nvel pronta como `writeln` convencional ou `malloc`/`GetMem` prontos.

No mundo Bare-Metal, se voc quer que uma letra aparea na tela, voc precisa colocar os bytes na memria de vdeo ou enviar pulsos para a controladora de tela.

---

## 3. Modos de Operao da CPU x86 / x86_64

Os processadores modernos da famlia Intel e AMD so projetados com compatibilidade retroativa com o chip original Intel 8086 de 1978. Por causa disso, a CPU passa por trs "eras" ou modos operacionais:

```
                Ligar o Computador (Power On)
                             │
                             ▼
                ┌──────────────────────────┐
                │        Real Mode         │  (16 bits, limite de 1 MB,
                │         (16-bit)         │   sem proteo de memria)
                └────────────┬─────────────┘
                             │ Ativao do Bit PE no CR0
                             ▼
                ┌──────────────────────────┐
                │      Protected Mode      │  (32 bits, limite de 4 GB,
                │         (32-bit)         │   GDT, paginao bsica)
                └────────────┬─────────────┘
                             │ Ativao de PAE, EFER.LME e Paginao
                             ▼
                ┌──────────────────────────┐
                │        Long Mode         │  (64 bits, registradores RAX-R15,
                │         (64-bit)         │   espaos gigantes de memria)
                └──────────────────────────┘
```

### A. Real Mode (Modo Real - 16 bits)
* Quando o computador liga, a CPU comea em Modo Real por compatibilidade histrica.
* S consegue acessar at **1 MB de RAM** (usando o esquema de segmentos `segmento * 16 + offset`).
* No h proteo de memria: qualquer instruo pode acessar e sobrescrever qualquer parte do computador.

### B. Protected Mode (Modo Protegido - 32 bits)
* Introduzido com o Intel 80386 em 1985.
* Registradores de 32 bits (`EAX`, `EBX`, `ESP`, etc.) e barramento de 32 bits (at **4 GB de RAM**).
* Introduz a **GDT (Global Descriptor Table)** e anis de privilgio (Ring 0 a Ring 3).
* Quando o bootloader **Multiboot** (como o GRUB ou o prprio QEMU) carrega o nosso kernel, a CPU j est neste modo!

### C. Long Mode (Modo Longo - 64 bits)
* Introduzido pela AMD com o AMD64 (x86_64).
* Registradores expandidos para 64 bits (`RAX`, `RBX`, `RSP`, `RBP`, etc.) e novos registradores gerais (`R8` a `R15`).
* Espao de endereamento terico de at 16 Exabytes (18 bilhes de GB).
* A **paginao de 4 nveis (PML4)**  **obrigatria**. No  possvel desativar a paginao em 64 bits.

---

## 4. Nveis de Privilgio: Os Anis da CPU (Rings)

A arquitetura x86 possui 4 nveis de privilgio de execuo chamados de "Rings":

```
               ┌─────────────────────────────┐
               │    Ring 3: Aplicaes        │  (Navegador, Jogos, Editor)
               │   ┌───────────────────────┐ │
               │   │    Ring 1 e 2:        │ │  (Raramente usados hoje)
               │   │   ┌─────────────────┐ │ │
               │   │   │ Ring 0: Kernel  │ │ │  (Controle Total do Hardware)
               │   │   └─────────────────┘ │ │
               │   └───────────────────────┘ │
               └─────────────────────────────┘
```

* **Ring 0 (Modo Kernel / Supervisor):** Possui autoridade total. Pode executar qualquer instruo de mquina (como `cli`, `sti`, `hlt`, `in`, `out`), alterar registradores de controle (`CR0`, `CR3`, `CR4`) e ler/gravar em qualquer endereo fsico.
* **Ring 3 (Modo Usurio / User Mode):** Executa aplicaes comuns. Se uma aplicao tentar executar uma instruo privilegiada (como desativar interrupes com `cli`), a CPU interrompe o programa imediatamente com uma exceo de proteo geral (**General Protection Fault**).
* **O Kernel Safira opera em Ring 0**, tendo total soberania sobre a mquina.

---

## 5. Como o Kernel conversa com o Hardware?

Existem duas formas fsicas principais pelas quais o processador troca dados com circuitos da placa-me:

### 1. Memory-Mapped I/O (MMIO - Entrada/Sada Mapeada em Memria)
O hardware mapeia seus registradores ou memria interna para endereos especficos da memria RAM.
* Quando voc l ou grava naquele endereo da RAM, na verdade voc est conversando diretamente com a placa de hardware!
* **Exemplo real no Safira:** A placa de vdeo VGA mapeia o modo texto no endereo fsico `0x000B8000`. Gravar o nmero `0x1F41` l faz a letra 'A' branca sobre fundo azul aparecer na tela instantaneamente!

### 2. Port-Mapped I/O (PMIO - Entrada/Sada por Portas)
A arquitetura x86 possui um barramento de comunicao separado chamado "espao de portas I/O" (com endereos de `0x0000` a `0xFFFF`).
* O acesso no  feito com instrues de memria normais (`mov`), mas sim com instrues de mquina exclusivas:
  * `in al, dx` : L um byte da porta apontada por `DX`.
  * `out dx, al` : Escreve o byte contido em `AL` na porta apontada por `DX`.
* **Exemplo real no Safira:**
  * Porta `0x03F8`: Porta serial UART COM1 (para transmitir bytes de log para o host).
  * Portas `0x03D4` e `0x03D5`: Controladora CRTC da VGA (para mover a posio do cursor piscante na tela).

---

## 6. Paginao e Memria Virtual (Paging)

A paginao  o mecanismo pelo qual a CPU traduz um **Endereo Virtual** (o que o programa enxerga) em um **Endereo Fsico** (onde a informao realmente est gravada na placa de memria RAM).

```
   Endereo Virtual (Visto pelo Cdigo)
                  │
                  ▼
   [ MMU - Unidade de Gerenciamento de Memria ]
   Consulta as Tabelas de Pgina apontadas por CR3
                  │
                  ▼
   Endereo Fsico (Local real na memria RAM)
```

### A Estrutura de 4 Nveis do x86_64
Para traduzir um endereo de 64 bits, o processador consulta uma rvore de 4 tabelas hierrquicas:

1. **PML4 (Page Map Level 4):** A raiz da rvore (apontada pelo registrador `CR3`).
2. **PDPT (Page Directory Pointer Table):** Tabela de nvel 3.
3. **PD (Page Directory):** Tabela de nvel 2.
4. **PT (Page Table):** Tabela de nvel 1 (para pginas pequenas de 4 KB).

### O que  uma "Huge Page" de 2 MB?
Normalmente, cada pgina na memria RAM tem 4 KB (4096 bytes).
Porm, a arquitetura x86_64 permite que uma entrada da tabela **PD** aponte diretamente para um bloco gigante contguo de **2 MB** (2097152 bytes) ativando o bit 7 (*Page Size* = 1).
Isso dispensa a necessidade de criar a tabela PT de nvel 1, economizando memria e simplificando muito a inicializao do nosso kernel!

### O que  "Identity Mapping" (Mapeamento de Identidade)?
Quando o kernel est acordando, configuramos as tabelas para que:
* Endereo Virtual `0x00100000` aponte exatamente para o Endereo Fsico `0x00100000`.
* Isso  chamado de **Mapeamento 1:1 ou Identidade**. Ele garante que o ponteiro de instruo da CPU (`EIP`/`RIP`) continue apontando para a prxima instruo vlida assim que a paginao for ligada, evitando falhas catastrficas (*Triple Faults*).
