/* ==============================================================================
   KERNEL SAFIRA — USER/CRT0.S (Freestanding DelSafe Userland Startup & Syscalls)
   ==============================================================================
   Entry point for Ring 3 ELF64 binaries written in DelSafe.
   Calls `user_main()` and passes its return value in EAX to SYS_EXIT (int 0x80).

   int 0x80 ABI:
     1 = SYS_WRITE(rdi = bufAddr, rsi = len) -> rax = bytes written or -1
     2 = SYS_YIELD()                         -> rax = 0
     3 = SYS_EXIT(rdi = exitCode)            -> does not return
     4 = SYS_GETPID()                        -> rax = task ID
     5 = SYS_UPTIME()                        -> rax = PIT ticks (100 Hz)
     6 = SYS_READ(rdi = bufAddr, rsi = len)  -> rax = bytes read or -1
     7 = SYS_SLEEP(rdi = ms)                 -> rax = 0
     8 = SYS_PIPE(rdi = requestedFd)         -> rax = fd or -1
     9 = SYS_READ_FD(rdi = fd, rsi = buf, rdx = len)  -> rax = bytes read or -1
    10 = SYS_WRITE_FD(rdi = fd, rsi = buf, rdx = len) -> rax = bytes written or -1
    11 = SYS_CLOSE_FD(rdi = fd)              -> rax = 0 or -1
    12 = SYS_GET_ARGS(rdi = buf, rsi = maxLen) -> rax = bytes copied or -1
    13 = SYS_FILE_READ(rdi = name, rsi = nLen, rdx = dst, rcx = maxLen) -> rax = bytes read or -1
    14 = SYS_FILE_WRITE(rdi = name, rsi = nLen, rdx = src, rcx = len)   -> rax = bytes written or -1
    15 = SYS_CONSOLE_CTRL(rdi = op, rsi = a1, rdx = a2)                 -> rax = result or -1
    16 = SYS_FB_INFO(rdi = infoAddr)                                    -> rax = 0 or -1
    17 = SYS_FB_BLIT(rdi = xy, rsi = wh, rdx = pixels, rcx = flags)     -> rax = pixels or -1
    18 = SYS_OPEN(rdi = path, rsi = len, rdx = flags)                   -> rax = fd or -1
    19 = SYS_STAT(rdi = path, rsi = len, rdx = statBuf)                 -> rax = 0 or -1
    20 = SYS_WAITPID(rdi = childTid, rsi = exitCodeOut)                 -> rax = childTid or -1
    21 = SYS_SPAWN(rdi = elf, rsi = elfLen, rdx = args, rcx = argsLen)  -> rax = childTid or -1
    22 = SYS_SBRK(rdi = inc)                                            -> rax = oldBreak or -1
    23 = SYS_SYSINFO(rdi = infoAddr)                                    -> rax = 0 or -1
   ============================================================================== */

.intel_syntax noprefix
.code64

.section .text
.extern user_main
.global _start
_start:
    and rsp, -16
    call user_main
    mov edi, eax
    mov eax, 3
    int 0x80
.Lexit_hang:
    jmp .Lexit_hang

/* uint64_t user_sys_write(uintptr_t bufAddr, uintptr_t len) */
.global user_sys_write
user_sys_write:
    mov eax, 1
    int 0x80
    ret

/* void user_sys_yield(void) */
.global user_sys_yield
user_sys_yield:
    mov eax, 2
    int 0x80
    ret

/* void user_sys_exit(int32_t exitCode) */
.global user_sys_exit
user_sys_exit:
    mov eax, 3
    int 0x80
.Lsys_exit_hang:
    jmp .Lsys_exit_hang

/* uint64_t user_sys_getpid(void) */
.global user_sys_getpid
user_sys_getpid:
    mov eax, 4
    int 0x80
    ret

/* uint64_t user_sys_uptime(void) */
.global user_sys_uptime
user_sys_uptime:
    mov eax, 5
    int 0x80
    ret

/* uint64_t user_sys_read(uintptr_t bufAddr, uintptr_t maxLen) */
.global user_sys_read
user_sys_read:
    mov eax, 6
    int 0x80
    ret

/* void user_sys_sleep(uint64_t ms) */
.global user_sys_sleep
user_sys_sleep:
    mov eax, 7
    int 0x80
    ret

/* int32_t user_sys_pipe(int32_t requestedFd) */
.global user_sys_pipe
user_sys_pipe:
    mov eax, 8
    int 0x80
    ret

/* uint64_t user_sys_read_fd(int32_t fd, uintptr_t bufAddr, uintptr_t maxLen) */
.global user_sys_read_fd
user_sys_read_fd:
    mov eax, 9
    int 0x80
    ret

/* uint64_t user_sys_write_fd(int32_t fd, uintptr_t bufAddr, uintptr_t len) */
.global user_sys_write_fd
user_sys_write_fd:
    mov eax, 10
    int 0x80
    ret

/* int32_t user_sys_close_fd(int32_t fd) */
.global user_sys_close_fd
user_sys_close_fd:
    mov eax, 11
    int 0x80
    ret

/* uint64_t user_sys_get_args(uintptr_t bufAddr, uintptr_t maxLen) */
.global user_sys_get_args
user_sys_get_args:
    mov eax, 12
    int 0x80
    ret

/* uint64_t user_sys_file_read(uintptr_t nameAddr, uintptr_t nameLen, uintptr_t dstAddr, uintptr_t maxLen) */
.global user_sys_file_read
user_sys_file_read:
    mov eax, 13
    int 0x80
    ret

/* uint64_t user_sys_file_write(uintptr_t nameAddr, uintptr_t nameLen, uintptr_t srcAddr, uintptr_t len) */
.global user_sys_file_write
user_sys_file_write:
    mov eax, 14
    int 0x80
    ret

/* uint64_t user_sys_console_ctrl(uint64_t op, uint64_t a1, uint64_t a2) */
.global user_sys_console_ctrl
user_sys_console_ctrl:
    mov eax, 15
    int 0x80
    ret

/* uint64_t user_sys_fb_info(uintptr_t infoAddr) */
.global user_sys_fb_info
user_sys_fb_info:
    mov eax, 16
    int 0x80
    ret

/* uint64_t user_sys_fb_blit(uint64_t xy, uint64_t wh, uintptr_t pixelsAddr, uint64_t flags) */
.global user_sys_fb_blit
user_sys_fb_blit:
    mov eax, 17
    int 0x80
    ret

/* int64_t user_sys_open(uintptr_t path, uintptr_t len, uint64_t flags) */
.global user_sys_open
user_sys_open:
    mov eax, 18
    int 0x80
    ret

/* uint64_t user_sys_stat(uintptr_t path, uintptr_t len, uintptr_t statBuf) */
.global user_sys_stat
user_sys_stat:
    mov eax, 19
    int 0x80
    ret

/* int64_t user_sys_waitpid(int32_t childTid, uintptr_t exitOutAddr) */
.global user_sys_waitpid
user_sys_waitpid:
    mov eax, 20
    int 0x80
    ret

/* int64_t user_sys_spawn(uintptr_t elf, uintptr_t elfLen, uintptr_t args, uintptr_t argsLen) */
.global user_sys_spawn
user_sys_spawn:
    mov eax, 21
    int 0x80
    ret

/* uint64_t user_sys_sbrk(uintptr_t inc) */
.global user_sys_sbrk
user_sys_sbrk:
    mov eax, 22
    int 0x80
    ret

/* uint64_t user_sys_sysinfo(uintptr_t infoAddr) */
.global user_sys_sysinfo
user_sys_sysinfo:
    mov eax, 23
    int 0x80
    ret

/* uint64_t user_sys_time(uintptr_t dtAddr) */
.global user_sys_time
user_sys_time:
    mov eax, 24
    int 0x80
    ret

/* uint64_t user_sys_beep(uint64_t freqHz, uint64_t durationMs) */
.global user_sys_beep
user_sys_beep:
    mov eax, 25
    int 0x80
    ret

/* uint64_t user_sys_readdir(uint64_t idx, uintptr_t outAddr) */
.global user_sys_readdir
user_sys_readdir:
    mov eax, 26
    int 0x80
    ret

/* uint64_t user_sys_unlink(uintptr_t pathAddr, uintptr_t pathLen) */
.global user_sys_unlink
user_sys_unlink:
    mov eax, 27
    int 0x80
    ret

/* uint64_t user_sys_rename(uintptr_t oldAddr, uintptr_t oldLen, uintptr_t newAddr, uintptr_t newLen) */
.global user_sys_rename
user_sys_rename:
    mov eax, 28
    int 0x80
    ret

/* uint64_t user_sys_mkdir(uintptr_t pathAddr, uintptr_t pathLen) */
.global user_sys_mkdir
user_sys_mkdir:
    mov eax, 29
    int 0x80
    ret

/* uint64_t user_sys_fw_ctl(uint64_t op, uint64_t a1, uint64_t a2) */
.global user_sys_fw_ctl
user_sys_fw_ctl:
    mov eax, 30
    int 0x80
    ret

/* uint64_t user_sys_net_dns(uintptr_t hostAddr, uintptr_t hostLen, uintptr_t outIpAddr) */
.global user_sys_net_dns
user_sys_net_dns:
    mov eax, 31
    int 0x80
    ret

/* uint64_t user_sys_net_ping(uint64_t ipPacked, uint64_t seq) */
.global user_sys_net_ping
user_sys_net_ping:
    mov eax, 32
    int 0x80
    ret

/* uint64_t user_sys_net_tcp(uintptr_t hostAddr, uintptr_t pathAddr, uintptr_t dstAddr, uint64_t portAndMax) */
.global user_sys_net_tcp
user_sys_net_tcp:
    mov eax, 33
    int 0x80
    ret

/* uint64_t user_sys_mouse_state(uintptr_t outAddr) */
.global user_sys_mouse_state
user_sys_mouse_state:
    mov eax, 34
    int 0x80
    ret

/* uint64_t user_sys_fb_draw(uint64_t op, uint64_t a1, uint64_t a2, uint64_t a3) */
.global user_sys_fb_draw
user_sys_fb_draw:
    mov eax, 35
    int 0x80
    ret

/* uint64_t user_sys_key_poll(void) */
.global user_sys_key_poll
user_sys_key_poll:
    mov eax, 36
    int 0x80
    ret

/* uint64_t user_sys_audio_play(uintptr_t srcAddr, uintptr_t lenOrZero) */
.global user_sys_audio_play
user_sys_audio_play:
    mov eax, 37
    int 0x80
    ret

/* uint64_t user_sys_proc_list(uint64_t slot, uintptr_t outAddr) */
.global user_sys_proc_list
user_sys_proc_list:
    mov eax, 38
    int 0x80
    ret

/* uint64_t user_sys_kill(uint64_t taskId) */
.global user_sys_kill
user_sys_kill:
    mov eax, 39
    int 0x80
    ret

/* uint64_t user_sys_debug(uint64_t op, uint64_t a1, uint64_t a2, uint64_t a3) */
.global user_sys_debug
user_sys_debug:
    mov eax, 40
    int 0x80
    ret

/* uint64_t user_sys_tcp_listen(uint64_t port) */
.global user_sys_tcp_listen
user_sys_tcp_listen:
    mov eax, 41
    int 0x80
    ret

/* uint64_t user_sys_tcp_sock(uint64_t op, uint64_t a1, uint64_t a2, uint64_t a3) */
.global user_sys_tcp_sock
user_sys_tcp_sock:
    mov eax, 42
    int 0x80
    ret

/* uint64_t user_sys_net_sniff(uint64_t op, uint64_t idx, uint64_t outAddr) */
.global user_sys_net_sniff
user_sys_net_sniff:
    mov eax, 43
    int 0x80
    ret

/* uint64_t user_sys_net_craft(uint64_t proto, uint64_t ipPacked, uint64_t a2, uint64_t a3) */
.global user_sys_net_craft
user_sys_net_craft:
    mov eax, 44
    int 0x80
    ret

/* SSE / IEEE 754 Float64 helpers for Ring 3 FXSAVE/FXRSTOR verification */
.global user_sse_add_f64
user_sse_add_f64:
    movsd xmm0, [rdi]
    addsd xmm0, [rsi]
    movsd [rdx], xmm0
    ret

.global user_sse_store_xmm0
user_sse_store_xmm0:
    movq xmm0, rdi
    movq xmm1, rsi
    punpcklqdq xmm0, xmm1
    ret

.global user_sse_read_xmm0_lo
user_sse_read_xmm0_lo:
    movq rax, xmm0
    ret

.global user_sse_read_xmm0_hi
user_sse_read_xmm0_hi:
    movhlps xmm1, xmm0
    movq rax, xmm1
    ret

/* void *memset(void *dst, int val, size_t len) [freestanding Clang/GCC helper] */
.global memset
memset:
    push rdi
    mov eax, esi
    mov rcx, rdx
    cld
    rep stosb
    pop rax
    ret

.section .note.GNU-stack,"",@progbits
