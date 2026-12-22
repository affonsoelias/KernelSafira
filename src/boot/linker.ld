/* ==============================================================================
   KERNEL SAFIRA — LINKER.LD
   GNU Linker (ld) Script for x86_64
   ==============================================================================
   Defines for the linker:
     1. Where each section is placed in physical RAM.
     2. Which symbol executes first (ENTRY).
     3. How sections are aligned to 4 KB page boundaries.
   ============================================================================== */

/* First symbol executed by the processor */
ENTRY(_start)

SECTIONS
{
    /* ==========================================================================
       MEMORY PLACEMENT (1 MB = 0x00100000)
       Why start at 1 MB instead of 0x00000000?
       The first 1024 KB (1 MB) of RAM is reserved by the IBM-PC architecture
       for legacy hardware:
         * 0x00000000 - 0x000003FF : Real Mode IVT (Interrupt Vector Table)
         * 0x00000400 - 0x000004FF : BDA (BIOS Data Area)
         * 0x000A0000 - 0x000BFFFF : VGA video memory (0xB8000 text mode, etc.)
         * 0x000C0000 - 0x000FFFFF : BIOS ROM and expansion cards
       Starting at 1 MB (0x100000), contiguous RAM is free and safe to use.
       ========================================================================== */
    . = 1M;

    /* --------------------------------------------------------------------------
       .TEXT SECTION: Executable Machine Code
       -------------------------------------------------------------------------- */
    .text : ALIGN(4K)
    {
        /* The Multiboot header MUST sit within the first 8 KB.
           KEEP prevents the linker from discarding this section. */
        KEEP(*(.multiboot))

        /* All remaining Assembly and compiled kernel code */
        *(.text*)
    }

    /* --------------------------------------------------------------------------
       .RODATA SECTION: Read-Only Data
       Constants, string literals, and immutable tables (such as gdt64).
       -------------------------------------------------------------------------- */
    .rodata : ALIGN(4K)
    {
        *(.rodata*)
    }

    /* --------------------------------------------------------------------------
       .DATA SECTION: Initialized Global Variables
       -------------------------------------------------------------------------- */
    .data : ALIGN(4K)
    {
        *(.data*)
    }

    /* --------------------------------------------------------------------------
       .BSS SECTION: Uninitialized Data
       Uninitialized globals, kernel stack, and initial page tables.
       The bootloader zeroes this region when loading the kernel.
       -------------------------------------------------------------------------- */
    .bss : ALIGN(4K)
    {
        *(COMMON)
        *(.bss*)
    }

    /* --------------------------------------------------------------------------
       END-OF-KERNEL MARKER
       '_kernel_end' exports the exact physical address where the kernel image
       ends so the PMM can safely allocate frames above it.
       -------------------------------------------------------------------------- */
    _kernel_end = .;
}
