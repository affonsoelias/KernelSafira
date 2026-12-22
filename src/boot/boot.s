/* ==============================================================================
   KERNEL SAFIRA — BOOT.S (GNU Assembler - Intel Syntax)
   ==============================================================================
   Initial Entry Point compiled with GNU Assembler (GAS).

   BOOT FLOW:
     1. Multiboot 1 header validated by QEMU.
     2. 4-level identity paging setup (PML4/PDPT/PD with 2 MB Huge Pages).
     3. Enable PAE (CR4), Long Mode (EFER MSR), and Paging (CR0).
     4. Load the 64-bit GDT (lgdt) and perform a far jump to 64-bit mode.
     5. Initialize the 64-bit stack and call 'kmain' (DelSafe -> FPC / Clang C99).
   ============================================================================== */

.intel_syntax noprefix

/* Multiboot 1 header constants */
.set MULTIBOOT_MAGIC,    0x1BADB002
.set MULTIBOOT_FLAGS,    0x00000003
.set MULTIBOOT_CHECKSUM, -(MULTIBOOT_MAGIC + MULTIBOOT_FLAGS)

/* ------------------------------------------------------------------------------
   MULTIBOOT 1 SECTION
   ------------------------------------------------------------------------------ */
.section .multiboot
.align 4
.long MULTIBOOT_MAGIC
.long MULTIBOOT_FLAGS
.long MULTIBOOT_CHECKSUM

/* ------------------------------------------------------------------------------
   BSS SECTION (Page Tables and Kernel Stack)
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
   RODATA SECTION (64-bit Bootstrap GDT)
   ------------------------------------------------------------------------------ */
.section .rodata
gdt64:
    .quad 0 /* Null descriptor */
.set GDT_CODE, . - gdt64
    /* 64-bit Code Descriptor: Ring 0, Executable, Readable, Long Mode */
    .quad (1 << 41) | (1 << 43) | (1 << 44) | (1 << 47) | (1 << 53)
.set GDT_DATA, . - gdt64
    /* 64-bit Data Descriptor: Ring 0, Writable */
    .quad (1 << 41) | (1 << 44) | (1 << 47)
gdt64_pointer:
    .word . - gdt64 - 1
    .long gdt64

.section .note.GNU-stack,"",@progbits

/* ------------------------------------------------------------------------------
   TEXT SECTION: Initial Execution (32-bit Protected Mode -> 64-bit Long Mode)
   ------------------------------------------------------------------------------ */
.section .text
.code32
.global _start
_start:
    cli
    mov esp, offset stack_top

    /* Save Multiboot 1 info passed in EAX (magic) and EBX (info pointer) */
    mov dword ptr [mb_magic], eax
    mov dword ptr [mb_info_addr], ebx

    /* 1. Set up identity paging for the first 128 MB */
    /* PML4[0] -> points to PDPT (Present=1, Writable=1 -> 0x3) */
    mov eax, offset pdpt_table
    or eax, 0x3
    mov dword ptr [pml4_table], eax

    /* PDPT[0] -> points to PD */
    mov eax, offset pd_table
    or eax, 0x3
    mov dword ptr [pdpt_table], eax

    /* PD[0..63] -> maps 64 pages of 2 MB = 128 MB (Present=1, Writable=1, HugePage=1 -> 0x83) */
    xor ecx, ecx
    mov eax, 0x83
.map_pd_loop:
    mov dword ptr [pd_table + ecx * 8], eax
    mov dword ptr [pd_table + ecx * 8 + 4], 0
    add eax, 0x200000
    inc ecx
    cmp ecx, 64
    jl .map_pd_loop

    /* 2. Enable PAE (bit 5 of CR4) */
    mov eax, cr4
    or eax, (1 << 5)
    mov cr4, eax

    /* 3. Load CR3 with the physical address of PML4 */
    mov eax, offset pml4_table
    mov cr3, eax

    /* 4. Enable Long Mode in EFER MSR (0xC0000080, bit 8 LME) */
    mov ecx, 0xC0000080
    rdmsr
    or eax, (1 << 8)
    wrmsr

    /* 5. Enable Paging in CR0 (bit 31 PG and bit 0 PE) */
    mov eax, cr0
    or eax, ((1 << 31) | 1)
    mov cr0, eax

    /* 6. Load the 64-bit GDT */
    lgdt [gdt64_pointer]

    /* 7. Far jump to enter 64-bit Long Mode */
    jmp GDT_CODE:long_mode_entry

/* ------------------------------------------------------------------------------
   64-BIT CODE (x86_64)
   ------------------------------------------------------------------------------ */
.code64
.extern kmain
long_mode_entry:
    /* Reload segment registers with the GDT data descriptor */
    mov ax, GDT_DATA
    mov ss, ax
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax

    /* Initialize 64-bit stack */
    movabs rsp, offset stack_top

    /* Pass (mbMagic: UInt32, mbInfoAddr: USize) via SysV AMD64 ABI (edi, rsi) */
    xor edi, edi
    mov edi, dword ptr [mb_magic]
    xor esi, esi
    mov esi, dword ptr [mb_info_addr]

    /* Call the DelSafe kernel entry point */
    call kmain

1:
    hlt
    jmp 1b
