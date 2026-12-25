/* ==============================================================================
   KERNEL SAFIRA — AP_TRAMPOLINE.S (GNU Assembler - Intel Syntax)
   ==============================================================================
   16-bit Real Mode -> 32-bit Protected Mode -> 64-bit Long Mode trampoline
   copied to physical address 0x8000 (SIPI vector 0x08).

   Mailbox at physical 0x8F00:
     +0  (8 B): pml4Phys    (Kernel PML4 physical address for CR3)
     +8  (8 B): apStackTop  (16-byte aligned 64-bit stack top)
     +16 (8 B): apEntryAddr (Address of ApMain(apicId: UInt64))
     +24 (8 B): apId        (Target Local APIC ID)
   ============================================================================== */

.intel_syntax noprefix

.set AP_BASE,    0x8000
.set AP_MAILBOX, 0x8F00

.section .text
.code64
.global ap_trampoline_addr
ap_trampoline_addr:
    lea rax, [rip + ap_trampoline_start]
    ret

.global ap_trampoline_size
ap_trampoline_size:
    lea rax, [rip + ap_trampoline_end]
    lea rcx, [rip + ap_trampoline_start]
    sub rax, rcx
    ret

.section .rodata
.align 16
.global ap_trampoline_start
ap_trampoline_start:
.code16
    cli
    cld
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov bx, AP_BASE + (ap_gdt32_ptr - ap_trampoline_start)
    lgdt [bx]
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    .byte 0x66, 0xEA
    .long AP_BASE + (ap_pm32 - ap_trampoline_start)
    .word 0x0008

.align 16
.code32
ap_pm32:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov fs, ax
    mov gs, ax

    /* Enable PAE (CR4.PAE = bit 5) */
    mov eax, cr4
    or eax, (1 << 5)
    mov cr4, eax

    /* Load CR3 with kernel PML4 physical address from mailbox */
    mov eax, dword ptr [AP_MAILBOX + 0]
    mov cr3, eax

    /* Enable Long Mode (EFER.LME = bit 8) */
    mov ecx, 0xC0000080
    rdmsr
    or eax, (1 << 8)
    wrmsr

    /* Enable Paging (CR0.PG = bit 31) */
    mov eax, cr0
    or eax, (1 << 31)
    mov cr0, eax

    /* Load 64-bit GDT and far jump to Long Mode */
    mov eax, AP_BASE + (ap_gdt64_ptr - ap_trampoline_start)
    lgdt [eax]
    .byte 0xEA
    .long AP_BASE + (ap_lm64 - ap_trampoline_start)
    .word 0x0008

.align 16
.code64
ap_lm64:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov fs, ax
    mov gs, ax

    mov ebx, AP_MAILBOX
    mov rsp, qword ptr [rbx + 8]
    mov rdi, qword ptr [rbx + 24]
    mov rax, qword ptr [rbx + 16]
    xor rbp, rbp
    call rax

.ap_halt_loop:
    cli
    hlt
    jmp .ap_halt_loop

.align 8
ap_gdt32:
    .quad 0
    .quad 0x00CF9A000000FFFF
    .quad 0x00CF92000000FFFF
ap_gdt32_ptr:
    .word ap_gdt32_ptr - ap_gdt32 - 1
    .long AP_BASE + (ap_gdt32 - ap_trampoline_start)

.align 8
ap_gdt64:
    .quad 0
    .quad (1 << 41) | (1 << 43) | (1 << 44) | (1 << 47) | (1 << 53)
    .quad (1 << 41) | (1 << 44) | (1 << 47)
ap_gdt64_ptr:
    .word ap_gdt64_ptr - ap_gdt64 - 1
    .long AP_BASE + (ap_gdt64 - ap_trampoline_start)

.global ap_trampoline_end
ap_trampoline_end:

.section .note.GNU-stack,"",@progbits
