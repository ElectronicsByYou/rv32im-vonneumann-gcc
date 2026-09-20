# ===================================================
# Test MUL
# ===================================================

addi x1, x0, 12        # x1 = 12
addi x2, x0, 8          # x2 = 8
mul  x3, x1, x2          # x3 = 12*8 = 96

# --- Cas negatif (signe) ---
addi x4, x0, -5           # x4 = -5
addi x5, x0, 7             # x5 = 7
mul  x6, x4, x5             # x6 = -5*7 = -35

# --- Deux negatifs ---
addi x7, x0, -6            # x7 = -6
addi x8, x0, -3             # x8 = -3
mul  x9, x7, x8              # x9 = -6*-3 = 18

# --- Zero ---
addi x10, x0, 0               # x10 = 0
addi x11, x0, 999               # x11 = 999
mul  x12, x10, x11               # x12 = 0
