/* ==============================================================================
   KERNEL SAFIRA — USER/HELLO.S (ELF64 User-Mode Program in Ring 3)
   Executed via `exec hello.elf` from InitRD (TarFS).
   int 0x80 syscalls: 1=SYS_WRITE, 2=SYS_YIELD, 3=SYS_EXIT, 4=SYS_GETPID
   ============================================================================== */

.intel_syntax noprefix
.code64

.section .text
.global _start
_start:
    /* Verify .bss was zeroed automatically by the ELF64 loader */
    mov rax, qword ptr [rip + user_bss_var]
    test rax, rax
    jnz .Lfail_bss
    mov qword ptr [rip + user_bss_var], 0x55AA
    mov rax, qword ptr [rip + user_bss_var]
    cmp rax, 0x55AA
    jne .Lfail_bss

    /* SYS_GETPID (4) */
    mov eax, 4
    int 0x80

    /* SYS_WRITE (1) */
    mov eax, 1
    lea rdi, [rip + msg_hello]
    mov esi, (msg_hello_end - msg_hello)
    int 0x80

    /* SYS_YIELD (2) */
    mov eax, 2
    int 0x80

    /* SYS_WRITE (1) after resuming from sys_yield */
    mov eax, 1
    lea rdi, [rip + msg_after]
    mov esi, (msg_after_end - msg_after)
    int 0x80

    /* SYS_EXIT (3) with exit code 77 */
    mov eax, 3
    mov edi, 77
    int 0x80

.Lfail_bss:
    mov eax, 3
    mov edi, 99
    int 0x80

.Lhang:
    jmp .Lhang

.section .rodata
msg_hello:
    .ascii "[ELF64] Hello from hello.elf loaded from TarFS in Ring 3!\n"
msg_hello_end:

msg_after:
    .ascii "[ELF64] Resumed after sys_yield and exiting with code 77.\n"
msg_after_end:

.section .bss
.align 8
user_bss_var:
    .quad 0
