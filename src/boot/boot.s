/* ==============================================================================
   KERNEL SAFIRA — BOOT.S (GNU Assembler - Sintaxe Intel)
   ==============================================================================
   Ponto de Entrada Inicial (Entry Point) compilado com o GNU Assembler (GAS).

   FLUXO OPERACIONAL:
     1. Cabeçalho Multiboot 1 para validação pelo QEMU.
     2. Configuração da paginação hierárquica de 4 níveis (PML4/PDPT/PD com Huge Page).
     3. Ativação de PAE (CR4), Long Mode (EFER MSR) e Paginação (CR0).
     4. Carga da GDT de 64 bits (lgdt) e salto distante (far jmp).
     5. Configuração da pilha em 64 bits e chamada da função 'kmain' (DelSafe -> FPC).
   ============================================================================== */

.intel_syntax noprefix

/* Constantes do cabeçalho Multiboot 1 */
.set MULTIBOOT_MAGIC,    0x1BADB002
.set MULTIBOOT_FLAGS,    0x00000003
.set MULTIBOOT_CHECKSUM, -(MULTIBOOT_MAGIC + MULTIBOOT_FLAGS)

/* ------------------------------------------------------------------------------
   SEÇÃO MULTIBOOT 1
   ------------------------------------------------------------------------------ */
.section .multiboot
.align 4
.long MULTIBOOT_MAGIC
.long MULTIBOOT_FLAGS
.long MULTIBOOT_CHECKSUM

/* ------------------------------------------------------------------------------
   SEÇÃO BSS (Tabelas de Página e Pilha do Kernel)
   ------------------------------------------------------------------------------ */
.section .bss
.align 4096
pml4_table:
    .skip 4096
pdpt_table:
    .skip 4096
pd_table:
    .skip 4096

.align 16
stack_bottom:
    .skip 16384
stack_top:

.section .data
.align 4
mb_magic:
    .long 0
mb_info_addr:
    .long 0

/* ------------------------------------------------------------------------------
   SEÇÃO RODATA (GDT de 64 bits)
   ------------------------------------------------------------------------------ */
.section .rodata
gdt64:
    .quad 0 /* Descritor Nulo */
.set GDT_CODE, . - gdt64
    /* Descritor de Código 64-bit: Ring 0, Executável, Leitura, Long Mode */
    .quad (1 << 41) | (1 << 43) | (1 << 44) | (1 << 47) | (1 << 53)
.set GDT_DATA, . - gdt64
    /* Descritor de Dados 64-bit: Ring 0, Gravação permitida */
    .quad (1 << 41) | (1 << 44) | (1 << 47)
gdt64_pointer:
    .word . - gdt64 - 1
    .long gdt64

.section .note.GNU-stack,"",@progbits

/* ------------------------------------------------------------------------------
   SEÇÃO TEXT: Execução Inicial (32-bit Protected Mode -> 64-bit Long Mode)
   ------------------------------------------------------------------------------ */
.section .text
.code32
.global _start
_start:
    cli
    mov esp, offset stack_top

    /* Salvar informações Multiboot 1 recebidas em EAX (magic) e EBX (info ptr) */
    mov dword ptr [mb_magic], eax
    mov dword ptr [mb_info_addr], ebx

    /* 1. Configurar Paginação de Identidade para os primeiros 128 MB */
    /* PML4[0] -> aponta para PDPT (bits: Presente=1, Writable=1 -> 0x3) */
    mov eax, offset pdpt_table
    or eax, 0x3
    mov dword ptr [pml4_table], eax

    /* PDPT[0] -> aponta para PD */
    mov eax, offset pd_table
    or eax, 0x3
    mov dword ptr [pdpt_table], eax

    /* PD[0..63] -> mapeia 64 páginas de 2 MB = 128 MB (Presente=1, Writable=1, HugePage=1 -> 0x83) */
    xor ecx, ecx
    mov eax, 0x83
.map_pd_loop:
    mov dword ptr [pd_table + ecx * 8], eax
    mov dword ptr [pd_table + ecx * 8 + 4], 0
    add eax, 0x200000
    inc ecx
    cmp ecx, 64
    jl .map_pd_loop

    /* 2. Habilitar PAE (bit 5 do registrador CR4) */
    mov eax, cr4
    or eax, (1 << 5)
    mov cr4, eax

    /* 3. Carregar CR3 com o endereço físico de PML4 */
    mov eax, offset pml4_table
    mov cr3, eax

    /* 4. Ativar Long Mode no EFER MSR (0xC0000080, bit 8 LME) */
    mov ecx, 0xC0000080
    rdmsr
    or eax, (1 << 8)
    wrmsr

    /* 5. Ativar Paginação no CR0 (bit 31 PG e bit 0 PE) */
    mov eax, cr0
    or eax, ((1 << 31) | 1)
    mov cr0, eax

    /* 6. Carregar a GDT de 64 bits */
    lgdt [gdt64_pointer]

    /* 7. Salto distante (Far Jump) para ativar o modo de 64 bits */
    jmp GDT_CODE:long_mode_entry

/* ------------------------------------------------------------------------------
   CÓDIGO DE 64 BITS (x86_64)
   ------------------------------------------------------------------------------ */
.code64
.extern kmain
long_mode_entry:
    /* Recarregar registradores de segmento com o descritor de dados da GDT */
    mov ax, GDT_DATA
    mov ss, ax
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax

    /* Inicializar pilha de 64 bits */
    movabs rsp, offset stack_top

    /* Passar (mbMagic: UInt32, mbInfoAddr: USize) via SysV AMD64 ABI (edi, rsi) */
    xor edi, edi
    mov edi, dword ptr [mb_magic]
    xor esi, esi
    mov esi, dword ptr [mb_info_addr]

    /* Chamar o kernel principal gerado pelo DelSafe */
    call kmain

1:
    hlt
    jmp 1b
