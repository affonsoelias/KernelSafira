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

.section .note.GNU-stack,"",@progbits
