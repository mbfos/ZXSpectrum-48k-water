# Project: ZX Spectrum Z80 Assembly



## Coding rules

- Output ONLY complete, ready-to-assemble .asm files. Never snippets unless asked.

- Do not narrate reasoning. No "First I need to...", no "Let me think about...".

- Do not ask clarifying questions. Make a decision and write the code.

- When fixing a bug, add ONE comment line explaining it, then fix it. No prose.

- Never write pseudocode. Write real Z80 assembly (sjasmplus syntax).

- If something is uncertain, pick the simpler option and implement it.

- For any complex math (sine tables, cosine tables, fixed-point scaling,
  screen address calculations, etc.) write a Python script to compute the
  values. build.ps1 runs it, and the .asm files include the result.
  Do not calculate by hand or approximate.



## Python table workflow

- tools/liquid/make_liquid_tables.py writes the tables to src/gen.
  To regenerate everything: powershell -ExecutionPolicy Bypass -File build.ps1

- Follow PEP 8. Use the math module or NumPy

- Round with math.floor(x + 0.5) for nearest-integer rounding

- Clamp values to byte range: max(0, min(255, v))

- Output format: 16 values per DEFB line with a comment showing the index range



## Project context

- Assembler: sjasmplus

- Target: ZX Spectrum 48K

- Entry point: ORG 0x8000 (main.asm)

- Output: SAVEBIN "builds/water-tank.bin", Image, High_End - Image, which
  tools/tape/pack.py packs and src/unpack.asm unpacks at 0x5C00-0xE060

- Interrupt mode: IM 2 (counts frames); an update every 2 frames, with HALT

- Screen base: 0x4000, attributes: 0x5800

- Stack: 0xFDF0 (0xFDFD-0xFF00 holds the interrupt jump and table)



## Known working patterns

- RowTable formula: 0x4000 | ((y&7)<<8) | (((y>>3)&7)<<5) | ((y>>6)<<11)

- Sine lookup: LD HL,SineTable / LD E,index / LD D,0 / ADD HL,DE / LD A,(HL)

- Page-aligned tables (the HIGH SineTable trick) are allowed only at a fixed
  address or with an ASSERT, so the build stops if code growth moves them

- Do NOT use EXX to pass parameters into subroutines — it swaps them away

- Preserve outer loop state with PUSH/POP, not EXX
