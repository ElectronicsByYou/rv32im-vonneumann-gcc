# ===================================================
# Complete CSR test: all 6 instructions, all 6 registers
# Improved Phase 3 order: SI/CI before WI (better demonstrates
# preservation of the upper bits)
# ===================================================

# --- Phase 1: CSRRW on the 5 writable registers ---
lui  x10, 0x11111
addi x10, x10, 0x111
csrrw x11, mstatus, x10        # mstatus=0x11111111, x11=old value(0)

lui  x12, 0x22222
addi x12, x12, 0x222
csrrw x13, mie, x12              # mie=0x22222222, x13=old(0)

lui  x14, 0x33333
addi x14, x14, 0x333
csrrw x15, mtvec, x14              # mtvec=0x33333333, x15=old(0)

lui  x16, 0x44444
addi x16, x16, 0x444
csrrw x17, mepc, x16                 # mepc=0x44444444, x17=old(0)

lui  x18, 0x55555
addi x18, x18, 0x555
csrrw x19, mcause, x18                 # mcause=0x55555555, x19=old(0)

# --- Phase 2: CSRRS then CSRRC on mstatus ---
lui  x20, 0x0F0F1
addi x20, x20, 0xF0F                     # x20 = 0x0F0F0F0F
csrrs x21, mstatus, x20                   # mstatus|=0x0F0F0F0F -> 0x1F1F1F1F, x21=old(0x11111111)

addi x22, x0, 255
csrrc x23, mstatus, x22                      # mstatus&=~0xFF -> 0x1F1F1F00, x23=old(0x1F1F1F1F)

# --- Phase 3: immediate variants, SI/CI FIRST to prove upper-bit preservation ---
csrrsi x24, mstatus, 12                         # mstatus|=12(bits2+3) -> 0x1F1F1F0C, x24=old(0x1F1F1F00)
csrrci x25, mstatus, 4                             # mstatus&=~4(clear bit2 ONLY) -> 0x1F1F1F08, x25=old(0x1F1F1F0C)
csrrwi x26, mstatus, 21                               # OVERWRITES everything -> mstatus=21, x26=old(0x1F1F1F08)

# --- Phase 4: verify mip is read-only ---
addi x27, x0, -1
csrrw x28, mip, x27                                      # write attempt, must be ignored
csrrs x29, mip, x0                                          # reads mip (with x0, no modification anyway)

end:
    jal x0, end
