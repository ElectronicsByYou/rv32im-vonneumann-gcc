# Interrupt Mechanism Test

Hand-assembled minimal test validating the complete `trap → ISR → MRET` cycle triggered
by an external hardware interrupt (button press).

## interrupt_minimal

```
Configuration : mtvec = ISR address, mie.MEIE = 1, mstatus.MIE = 1
Main loop     : infinite JAL to itself (jal x0, loop), waiting for the interrupt
ISR           : lights then immediately extinguishes an LED (2-cycle visual proof
                the ISR actually ran), then MRET
```

**How to test**: load, run until the CPU is looping at `0x1C`, press the button, then
verify (single-stepping is recommended for this test):
1. `PC` jumps from `0x1C` to `0x20` (the ISR) shortly after the press
2. The LED briefly lights up then turns off (the ISR body executing)
3. `PC` returns to `0x1C` after `MRET`, and the loop resumes normally

## Bugs found and fixed via this test

1. **Missing `mip` (Machine Interrupt Pending) register.** The raw `irq_ext` pulse
   is only 1 cycle wide; if the button press didn't coincide with `isState0`, the
   interrupt was silently lost. Fixed by adding a `mip` register (with `MEIP`/`MTIP`
   bits) that latches on the edge-detected pulse and is only cleared when the trap
   is actually taken.

2. **`RESET_CTR` didn't include `trap`.** When `trap` fired, the instruction that had
   just been (incidentally) fetched at the old `PC` would still run through states 1-4
   as if it were a real instruction — and if that instruction was itself a `JAL`
   (as in the infinite loop here), its own State 4 PC redirect would silently overwrite
   the trap's redirect toward `mtvec`. Fixed by adding `trap` as a `RESET_CTR` term,
   forcing an immediate re-fetch (now from the redirected `PC`) instead of letting the
   incidentally-fetched instruction complete.

3. **Binary encoding error in `PCSrc` for `MRET`.** The original design put `isMRET`
   into both `PCSrc[1]` and `PCSrc[2]`, producing binary `110` (decimal 6, an
   unconnected/grounded mux entry) instead of the intended `101` (decimal 5, the
   `mepc_out` entry). Fixed by moving `isMRET`'s contribution from `PCSrc[1]` to
   `PCSrc[0]`.

Also relevant: `mcause`'s selection mux (choosing between the external-interrupt and
timer-interrupt cause constants) must be driven by `mip.Q[7]` (the latched `MTIP` bit),
not the raw `irq_timer` pulse — same class of bug as #1, discovered later while testing
combined button+timer game logic.
