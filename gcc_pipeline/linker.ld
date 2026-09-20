MEMORY {
    RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 64K
}

SECTIONS {
    .text : { *(.text.startup) *(.text) *(.rodata) } > RAM
    .data : { *(.data) } > RAM
    .bss  : { *(.bss) *(COMMON) } > RAM

    _stack_top   = ORIGIN(RAM) + LENGTH(RAM) - 4;
    _global_base = ADDR(.data);
    _bss_start   = ADDR(.bss);
    _bss_end     = ADDR(.bss) + SIZEOF(.bss);
}