# ===================================================
# Minimal interrupt test: infinite loop + visual ISR
# LED off at start, lights up DURING the ISR, turns off before MRET
# ===================================================

addi x1, x0, 32            # x1 = 0x20 = ISR address (computed ahead of time)
csrrw x0, mtvec, x1          # mtvec = ISR address

addi x2, x0, 1                 # x2 = 1
slli x2, x2, 11                   # x2 = 1<<11 = 0x800 (bit 11 = MEIE)
csrrs x0, mie, x2                    # enable MEIE

addi x3, x0, 8                          # bit 3 = MIE
csrrs x0, mstatus, x3                      # enable MIE (global interrupts)

loop:
    jal x0, loop                             # infinite loop, waits for the interrupt

ISR:
    lui  x4, 0x10                              # x4 = 0x00010000
    addi x4, x4, 4                               # x4 = 0x00010004 (LED_COL0)
    addi x5, x0, 1
    sw   x5, 0(x4)                                 # turn the pixel on (bit 0)
    sw   x0, 0(x4)                                   # turn the pixel off
    mret                                                # return to loop
