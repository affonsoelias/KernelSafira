/* ==============================================================================
   KERNEL SAFIRA — LINKER.LD
   Script de Linkagem do GNU Linker (ld) para a arquitetura x86_64
   ==============================================================================
   O script de linkagem ensina ao compilador e ao linker exatamente:
     1. Onde colocar cada seo do cdigo na memria RAM fsica.
     2. Qual funo deve ser executada primeiro (Ponto de Entrada - ENTRY).
     3. Como alinhar o cdigo em mltiplos de pginas de memria (4 KB).
   ============================================================================== */

/* Define o smbolo que ser o primeiro a ser executado pelo processador */
ENTRY(_start)

SECTIONS
{
    /* ==========================================================================
       POSICIONAMENTO DA MEMRIA (1 MB = 0x00100000)
       Por que comear em 1 MB e no em 0x00000000?
       Os primeiros 1024 KB (1 MB) da memria RAM so reservados pela arquitetura
       IBM-PC para perifricos legados:
         * 0x00000000 - 0x000003FF : IVT (Interrupt Vector Table do Modo Real)
         * 0x00000400 - 0x000004FF : BDA (BIOS Data Area)
         * 0x000A0000 - 0x000BFFFF : Memria de vdeo VGA (0xB8000 texto, etc.)
         * 0x000C0000 - 0x000FFFFF : ROM da BIOS e placas de expanso
       A partir de 1 MB (0x100000), temos memria RAM contgua livre e segura!
       ========================================================================== */
    . = 1M;

    /* --------------------------------------------------------------------------
       SEO .TEXT: Cdigo de Mquina Executvel
       -------------------------------------------------------------------------- */
    .text : ALIGN(4K)
    {
        /* O cabealho Multiboot DEVE estar no incio dos primeiros 8 KB.
           O comando KEEP garante que o linker no descarte esta seo. */
        KEEP(*(.multiboot))

        /* Todo o restante do cdigo em Assembly e Pascal */
        *(.text*)
    }

    /* --------------------------------------------------------------------------
       SEO .RODATA: Read-Only Data (Dados Somente Leitura)
       Contm constantes, strings literais ("Kernel Safira") e tabelas fixas (GDT).
       -------------------------------------------------------------------------- */
    .rodata : ALIGN(4K)
    {
        *(.rodata*)
    }

    /* --------------------------------------------------------------------------
       SEO .DATA: Dados Inicializados com Valores Globais
       Variveis globais que j possuem um valor inicial diferente de zero.
       -------------------------------------------------------------------------- */
    .data : ALIGN(4K)
    {
        *(.data*)
    }

    /* --------------------------------------------------------------------------
       SEO .BSS: Block Started by Symbol (Dados No-Inicializados)
       Variveis globais no-inicializadas, pilha do kernel e tabelas de pgina.
       O bootloader preenche esta rea inteira com zeros ao carregar o kernel.
       -------------------------------------------------------------------------- */
    .bss : ALIGN(4K)
    {
        *(COMMON)
        *(.bss*)
    }

    /* --------------------------------------------------------------------------
       MARCADOR DE FIM DO KERNEL
       Este smbolo '_kernel_end' exporta o endereo fsico exato onde o binrio
       termina. Isso ser fundamental na Fase 4 (Gerenciador de Memria) para saber
       a partir de onde podemos alocar memria dinamicamente (Heap)!
       -------------------------------------------------------------------------- */
    _kernel_end = .;
}
