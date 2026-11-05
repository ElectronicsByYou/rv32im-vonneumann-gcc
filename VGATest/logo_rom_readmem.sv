// ============================================================================
// logo_rom_readmem.sv - ALTERNATIVE to logo_rom.sv: the bitmap is loaded from a file
//
// Use this file INSTEAD of logo_rom.sv (same module name "logo_rom"; never add both
// to the project). It is a test of $readmemh with multi-bit words, the same way the
// CPU RAM and future images are loaded: each word is a 12-bit pixel {R,G,B}.
// logo12.mem: one pixel per line, 3 hex digits (FFF = logo pixel, 000 = background).
// Add logo12.mem to the Vivado sources. After synthesis check the Messages tab for
// "Synth 8-2898" (malformed $readmem) or "Synth 8-3848" (no driver): if present, the
// file was NOT loaded.
// ============================================================================
module logo_rom (
    input  logic [12:0] addr,
    output logic        data
);
    logic [11:0] mem [0:8191];                 // 12-bit words, like an RGB image
    initial $readmemh("logo12.mem", mem);

    assign data = (mem[addr] != 12'h000);      // any non-black pixel belongs to the logo
endmodule
