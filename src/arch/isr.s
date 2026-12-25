/* ==============================================================================
   KERNEL SAFIRA — ISR.S (GNU Assembler - Intel Syntax x86_64)
   ==============================================================================
   Low-level Assembly routines for loading GDT/IDT/TSS and ISR stubs
   (Interrupt Service Routines) compatible with System V AMD64 ABI (`IsrDispatch`).
   ============================================================================== */

.intel_syntax noprefix
.code64

.section .text

/* ------------------------------------------------------------------------------
   void gdt_load(uintptr_t gdt_ptr_addr)  [rdi = pointer to GdtPointer]
   ------------------------------------------------------------------------------ */
.global gdt_load
gdt_load:
    lgdt [rdi]
    push 0x08
    lea rax, [rip + .gdt_reload_cs]
    push rax
    retfq
.gdt_reload_cs:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    ret

/* ------------------------------------------------------------------------------
   void idt_load(uintptr_t idt_ptr_addr)  [rdi = pointer to IdtPointer]
   ------------------------------------------------------------------------------ */
.global idt_load
idt_load:
    lidt [rdi]
    ret

/* ------------------------------------------------------------------------------
   void sched_yield_int(void) -> triggers software interrupt 0x30 (vector 48)
   uintptr_t irq_save_disable(void) -> returns RFLAGS and disables IRQs
   void irq_restore(uintptr_t flags) -> restores RFLAGS [rdi = flags]
   ------------------------------------------------------------------------------ */
.global sched_yield_int
sched_yield_int:
    int 0x30
    ret

.global irq_save_disable
irq_save_disable:
    pushfq
    pop rax
    cli
    ret

.global irq_restore
irq_restore:
    push rdi
    popfq
    ret

/* ------------------------------------------------------------------------------
   x86_64 paging control routines (CR3 / CR2 / INVLPG)
   ------------------------------------------------------------------------------ */
.global vmm_load_cr3
vmm_load_cr3:
    mov cr3, rdi
    ret

.global vmm_read_cr3
vmm_read_cr3:
    mov rax, cr3
    ret

.global vmm_read_cr2
vmm_read_cr2:
    mov rax, cr2
    ret

.global vmm_invlpg
vmm_invlpg:
    invlpg [rdi]
    ret

/* ------------------------------------------------------------------------------
   MSR and GS-base per-CPU helpers (SysV AMD64 ABI)
   ------------------------------------------------------------------------------ */
.global cpu_wrmsr
cpu_wrmsr:
    mov ecx, edi
    mov eax, esi
    mov rdx, rsi
    shr rdx, 32
    wrmsr
    ret

.global cpu_rdmsr
cpu_rdmsr:
    mov ecx, edi
    rdmsr
    shl rdx, 32
    or rax, rdx
    ret

.global cpu_read_gs_u32
cpu_read_gs_u32:
    mov eax, dword ptr gs:[rdi]
    ret

.global cpu_read_gs_u64
cpu_read_gs_u64:
    mov rax, qword ptr gs:[rdi]
    ret

/* ------------------------------------------------------------------------------
   void tss_load(uint16_t selector) [di = 0x28]
   ------------------------------------------------------------------------------ */
.global tss_load
tss_load:
    mov ax, di
    ltr ax
    ret

/* ------------------------------------------------------------------------------
   uintptr_t isr_get_syscall_stub(void) -> int 0x80 stub (vector 128)
   uintptr_t user_demo_addr(void) / uintptr_t user_demo_size(void)
   ------------------------------------------------------------------------------ */
.global isr_get_syscall_stub
isr_get_syscall_stub:
    lea rax, [rip + isr_stub_128]
    ret

.global isr_get_apic_timer_stub
isr_get_apic_timer_stub:
    lea rax, [rip + isr_stub_64]
    ret

.global isr_get_ipi_stub
isr_get_ipi_stub:
    lea rax, [rip + isr_stub_65]
    ret

.global isr_get_spurious_stub
isr_get_spurious_stub:
    lea rax, [rip + isr_stub_255]
    ret

.global user_demo_addr
user_demo_addr:
    lea rax, [rip + user_demo_start]
    ret

.global user_demo_size
user_demo_size:
    lea rax, [rip + user_demo_end]
    lea rcx, [rip + user_demo_start]
    sub rax, rcx
    ret

/* ------------------------------------------------------------------------------
   16-bit and 32-bit Port I/O helpers (SysV AMD64 ABI: di=port, si/esi=val)
   ------------------------------------------------------------------------------ */
.global io_inw
io_inw:
    mov dx, di
    xor eax, eax
    in ax, dx
    ret

.global io_outw
io_outw:
    mov dx, di
    mov ax, si
    out dx, ax
    ret

.global io_inl
io_inl:
    mov dx, di
    in eax, dx
    ret

.global io_outl
io_outl:
    mov dx, di
    mov eax, esi
    out dx, eax
    ret

/* ------------------------------------------------------------------------------
   uintptr_t kernel_end_addr(void) -> returns address of _kernel_end (linker.ld)
   ------------------------------------------------------------------------------ */
.extern _kernel_end
.global kernel_end_addr
kernel_end_addr:
    lea rax, [rip + _kernel_end]
    ret

/* ------------------------------------------------------------------------------
   void *memset(void *dst, int val, size_t len)  [SysV AMD64 ABI]
   Required by freestanding Clang/GCC for large zero-initializations (`= {0}`).
   ------------------------------------------------------------------------------ */
.global memset
memset:
    push rdi
    mov eax, esi
    mov rcx, rdx
    cld
    rep stosb
    pop rax
    ret

/* ------------------------------------------------------------------------------
   void fb_memcpy64(uintptr_t dst, uintptr_t src, size_t qwordCount) [SysV AMD64]
   Fast 64-bit bulk copy used by double-buffered framebuffer presentation.
   ------------------------------------------------------------------------------ */
.global fb_memcpy64
fb_memcpy64:
    mov rcx, rdx
    cld
    rep movsq
    ret

/* ------------------------------------------------------------------------------
   FPU / SSE hardware control helpers (FXSAVE / FXRSTOR, 16-byte aligned buffer)
   ------------------------------------------------------------------------------ */
.global fpu_init
fpu_init:
    mov rax, cr0
    and rax, ~(1 << 2)            /* Clear EM (bit 2) */
    and rax, ~(1 << 3)            /* Clear TS (bit 3) */
    or  rax, (1 << 1) | (1 << 5)  /* Set MP (bit 1) + NE (bit 5) */
    mov cr0, rax
    mov rax, cr4
    or  rax, (1 << 9) | (1 << 10) /* Set OSFXSR (bit 9) + OSXMMEXCPT (bit 10) */
    mov cr4, rax
    fninit
    ret

.global fpu_save
fpu_save:
    fxsave [rdi]
    ret

.global fpu_restore
fpu_restore:
    fxrstor [rdi]
    ret

/* ------------------------------------------------------------------------------
   Common interrupt stub -> calls `IsrDispatch(InterruptFrame* frame)`
   Stack layout on entry to `IsrDispatch` (rdi = rsp):
     r15, r14, r13, r12, r11, r10, r9, r8, rbp, rdi, rsi, rdx, rcx, rbx, rax,
     vector, err_code, rip, cs, rflags, rsp, ss
   x86_64 alignment: CPU pushes 5*8 (40B) + stub 2*8 (16B) + regs 15*8 (120B) = 176B (11 * 16B).
   ------------------------------------------------------------------------------ */
.extern IsrDispatch
isr_common_stub:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15

    mov rdi, rsp
    cld
    call IsrDispatch
    mov rsp, rax

    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rbp
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax

    add rsp, 16
    iretq

/* Macros for stubs 0..47 (vectors with and without CPU error code) */
.macro ISR_NOERR vec
.global isr_stub_\vec
isr_stub_\vec:
    push 0
    push \vec
    jmp isr_common_stub
.endm

.macro ISR_ERR vec
.global isr_stub_\vec
isr_stub_\vec:
    push \vec
    jmp isr_common_stub
.endm

/* CPU exceptions (0..31) */
ISR_NOERR 0
ISR_NOERR 1
ISR_NOERR 2
ISR_NOERR 3
ISR_NOERR 4
ISR_NOERR 5
ISR_NOERR 6
ISR_NOERR 7
ISR_ERR   8
ISR_NOERR 9
ISR_ERR   10
ISR_ERR   11
ISR_ERR   12
ISR_ERR   13
ISR_ERR   14
ISR_NOERR 15
ISR_NOERR 16
ISR_ERR   17
ISR_NOERR 18
ISR_NOERR 19
ISR_NOERR 20
ISR_ERR   21
ISR_NOERR 22
ISR_NOERR 23
ISR_NOERR 24
ISR_NOERR 25
ISR_NOERR 26
ISR_NOERR 27
ISR_NOERR 28
ISR_ERR   29
ISR_ERR   30
ISR_NOERR 31

/* Remapped PIC 8259A IRQs (32..47) */
ISR_NOERR 32
ISR_NOERR 33
ISR_NOERR 34
ISR_NOERR 35
ISR_NOERR 36
ISR_NOERR 37
ISR_NOERR 38
ISR_NOERR 39
ISR_NOERR 40
ISR_NOERR 41
ISR_NOERR 42
ISR_NOERR 43
ISR_NOERR 44
ISR_NOERR 45
ISR_NOERR 46
ISR_NOERR 47
ISR_NOERR 48
ISR_NOERR 64
ISR_NOERR 65
ISR_NOERR 128
ISR_NOERR 255

/* ------------------------------------------------------------------------------
   uintptr_t isr_get_stub(uint32_t vec)  [edi = vector 0..48]
   ------------------------------------------------------------------------------ */
.global isr_get_stub
isr_get_stub:
    mov eax, edi
    lea rcx, [rip + isr_stub_table]
    mov rax, [rcx + rax * 8]
    ret

.section .rodata
.align 8
.macro ISR_TABLE_ENTRY vec
    .quad isr_stub_\vec
.endm

isr_stub_table:
    ISR_TABLE_ENTRY 0
    ISR_TABLE_ENTRY 1
    ISR_TABLE_ENTRY 2
    ISR_TABLE_ENTRY 3
    ISR_TABLE_ENTRY 4
    ISR_TABLE_ENTRY 5
    ISR_TABLE_ENTRY 6
    ISR_TABLE_ENTRY 7
    ISR_TABLE_ENTRY 8
    ISR_TABLE_ENTRY 9
    ISR_TABLE_ENTRY 10
    ISR_TABLE_ENTRY 11
    ISR_TABLE_ENTRY 12
    ISR_TABLE_ENTRY 13
    ISR_TABLE_ENTRY 14
    ISR_TABLE_ENTRY 15
    ISR_TABLE_ENTRY 16
    ISR_TABLE_ENTRY 17
    ISR_TABLE_ENTRY 18
    ISR_TABLE_ENTRY 19
    ISR_TABLE_ENTRY 20
    ISR_TABLE_ENTRY 21
    ISR_TABLE_ENTRY 22
    ISR_TABLE_ENTRY 23
    ISR_TABLE_ENTRY 24
    ISR_TABLE_ENTRY 25
    ISR_TABLE_ENTRY 26
    ISR_TABLE_ENTRY 27
    ISR_TABLE_ENTRY 28
    ISR_TABLE_ENTRY 29
    ISR_TABLE_ENTRY 30
    ISR_TABLE_ENTRY 31
    ISR_TABLE_ENTRY 32
    ISR_TABLE_ENTRY 33
    ISR_TABLE_ENTRY 34
    ISR_TABLE_ENTRY 35
    ISR_TABLE_ENTRY 36
    ISR_TABLE_ENTRY 37
    ISR_TABLE_ENTRY 38
    ISR_TABLE_ENTRY 39
    ISR_TABLE_ENTRY 40
    ISR_TABLE_ENTRY 41
    ISR_TABLE_ENTRY 42
    ISR_TABLE_ENTRY 43
    ISR_TABLE_ENTRY 44
    ISR_TABLE_ENTRY 45
    ISR_TABLE_ENTRY 46
    ISR_TABLE_ENTRY 47
    ISR_TABLE_ENTRY 48

/* ------------------------------------------------------------------------------
   Ring 3 demo program (User Mode, PIC code copied to 0x40000000)
   Syscalls via int 0x80: 1=SYS_WRITE, 2=SYS_YIELD, 3=SYS_EXIT, 4=SYS_GETPID
   ------------------------------------------------------------------------------ */
.section .rodata
.align 16
.global user_demo_start
user_demo_start:
    mov eax, 4
    int 0x80

    mov eax, 1
    lea rdi, [rip + .Luser_msg]
    mov esi, (.Luser_msg_end - .Luser_msg)
    int 0x80

    mov eax, 2
    int 0x80

    mov eax, 3
    mov edi, 42
    int 0x80

.Luser_hang:
    jmp .Luser_hang

.Luser_msg:
    .ascii "[RING3] Hello from User Mode via int 0x80 (sys_write)!\n"
.Luser_msg_end:
.global user_demo_end
user_demo_end:

.section .note.GNU-stack,"",@progbits
