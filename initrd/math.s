; Intel x86_64 Assembly module linked with mix.dels via slink.elf!
; Demonstrates DelSafe -> ASM -> DelSafe bidirectional calls!
; Try:
;   safira> compile mix.dels mix.sobj
;   safira> sasm math.s math.sobj
;   safira> slink mix.sobj math.sobj mix.elf
;   safira> exec mix.elf

global SomaEChama
extern DobroDelSafe

SomaEChama:
    push rbp
    mov rbp, rsp
    mov rax, [rbp + 16]   ; second arg (b)
    add rax, [rbp + 24]   ; first arg (a)
    push rax
    call DobroDelSafe     ; call exported DelSafe function!
    add rsp, 8
    pop rbp
    ret
