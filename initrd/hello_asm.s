; Pure Intel x86_64 Assembly program assembled inside Kernel Safira by sasm.elf!
; Try:
;   safira> sasm hello_asm.s hello_asm.elf
;   safira> exec hello_asm.elf

global _start

_start:
    lea rdi, msg
    mov rsi, 41
    mov eax, 1        ; SYS_WRITE
    int $80

    mov rdi, 77
    mov eax, 3        ; SYS_EXIT(77)
    int $80

msg:
    db "[SASM] Hello from pure x86_64 Intel ASM!", 10
