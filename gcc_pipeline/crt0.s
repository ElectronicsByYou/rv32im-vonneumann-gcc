.section .text.startup
.global _start
_start:
    lui  sp, %hi(_stack_top)
    addi sp, sp, %lo(_stack_top)
    andi sp, sp, -16        # aligner sur 16 octets

    lui  gp, %hi(_global_base)
    addi gp, gp, %lo(_global_base)

    # zero BSS
    lui  a0, %hi(_bss_start)
    addi a0, a0, %lo(_bss_start)
    lui  a1, %hi(_bss_end)
    addi a1, a1, %lo(_bss_end)
bss_loop:
    beq  a0, a1, bss_done
    sw   x0, 0(a0)
    addi a0, a0, 4
    jal  x0, bss_loop
bss_done:
    addi a0, x0, 0
    addi a1, x0, 0
    jal  ra, main
_halt:
    jal  x0, _halt