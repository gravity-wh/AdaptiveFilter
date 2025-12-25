# Adaptive Filter — Debug & Change Log (Verilog Refactor & Test Notes)

This file summarizes the useful debugging information, code changes, test runs, and follow-ups performed while refactoring the RTL and testbenches to be Verilog-2001-compliant (array -> flattened vector interfaces), exporting VCDs, and verifying behavior with unit tests.

## Goals
- Replace non-standard Verilog array port syntax with packed/flattened vectors compatible with Verilog-2001.
- Update all testbenches to connect to the new flattened RTL ports while keeping internal arrays for ease of test writing.
- Verify correctness by compiling and running the existing testbenches using Icarus Verilog.
- Add and fix VCD-to-CSV helper scripts and MATLAB plotting utilities used earlier for waveform comparisons.

---

## Summary of Code Changes

### RTL (changed to flattened vector ports)
- `rtl/complex_mac.v` — changed to use `x_real_flat`, `x_imag_flat`, `w_real_flat`, `w_imag_flat` as inputs and unpacked internally using generate/assign statements.
- `rtl/delay_line.v` — removed legacy `tap_out` array port; outputs now provided as `taps_flat` and can be unpacked in TBs.
- `rtl/fir_filter.v` — weights/outputs use `w_real_flat`, `w_imag_flat`, `x_tap_real_flat`, `x_tap_imag_flat`.
- `rtl/lms_update.v` — all vector ports (x_real_flat, x_imag_flat, w_old_real_flat, w_old_imag_flat, w_new_real_flat, w_new_imag_flat).
- `rtl/lms_filter.v` — uses `w_real_dbg_flat` and `w_imag_dbg_flat` for debug weights output.
- `rtl/complex_mult.v` — no changes (already scalar ports).

Notes:
- Internal arrays are still used inside these RTL modules (for computations), but all external ports are packed flat vectors.
- Unpacking pattern used in RTL: `assign x_real[g] = x_real_flat[16*g +: 16];` (for 16-bit signals). Use `g` as the genvar.

### Testbenches (TBs) — port connections adapted
- `tb/tb_complex_mac.v` — added `wire [16*NUM_TAPS-1:0] x_real_flat; ...` and `generate` block to pack `x_real[]` into `x_real_flat` etc; DUT changed to `x_real_flat` port names.
- `tb/tb_delay_line.v` — `tap_out` array removed from DUT; added `assign` generate block to unpack `taps_flat` into `tap_out[gi]` for verification.
- `tb/tb_fir_filter.v` — added `w_real_flat`/`w_imag_flat` and `x_tap_*_flat` pack/unpack to connect to DUT. Internal arrays `w_real[]` kept for convenience.
- `tb/tb_lms_update.v` — added full pack/unpack for `x_real_flat`,`x_imag_flat`,`w_old_real_flat`,`w_old_imag_flat`, and to read `w_new_real_flat`/`w_new_imag_flat`.
- `tb/tb_lms_filter.v`, `tb/tb_lms_boundary.v`, `tb/tb_lms_long_run.v`, `tb/tb_lms_matlab_compare.v` — changed weights debug connections to `w_real_dbg_flat`, `w_imag_dbg_flat` and unpacked into `w_real_dbg[i]` for convenience.
- `tb/tb_complex_mult.v` — no changes (already uses scalar ports).

Pattern used in TBs:
- Keep `reg [15:0] arr [0:L-1]` style arrays for easy test initialization.
- Pack arrays into flat wires for DUT input: `assign x_real_flat[16*gi +: 16] = x_real[gi];` inside a generate block.
- Unpack DUT flat outputs into arrays to verify content: `assign tap_out[gi] = taps_flat[WIDTH*gi +: WIDTH];`.

---

## Important Notes / Debugging Findings

1. vcdvcd library usage (Python `vcd_to_csv.py`):
	- `signals` in newer vcdvcd versions is a list; earlier code treated it as dict. Use `vcd.references_to_ids` mapping or handle `signals` as a list of objects.
	- `sig.size` might be returned as a string; convert with `int(sig.size)` before use.
	- To export a specific set of signals, get `vcd.references_to_ids` and map those IDs to values in the `vcd.get_var_value()` loops.

2. MATLAB helper `plot_vcd_compare.m`:
	- Renamed/cleaned duplicate functions; removed redundant definitions to enable execution.
	- Plotted `ref` vs `dut` using the extracted CSV from the vcd script for easy visual verification.

3. RTL/TB refactor pattern:
	- Converting to flattened vectors keeps the code Verilog-2001 compatible and more synthesis-friendly while keeping test code readable.
	- The generate pack/unpack blocks prevent modifying an entire testbench logic—internal arrays still allow easy test vectors.

4. Fixed-point format consistency:
	- Data values use Q1.14 (16-bit signed, 1 sign bit, 1 integer bit, 14 fractional bits).
	- Step size μ uses Q0.15 (0 <= μ <= 0.99997 approx).
	- Intermediate multiply results use higher widths (ex: Q2.28) and are truncated/rounded back to Q1.14 with added rounding constant (e.g., +4096 or +8192 before right shift).

5. Timescale warnings during Icarus compilation:
	- Warnings were observed: "Some modules have no timescale" — timescale in some RTL files is missing. This is a warning (not error) but can lead to confusing simulation timing. Consider adding `\`timescale 1ns / 1ps` at top of RTL modules for deterministic test results.

6. Tests and results summary (Icarus Verilog):
	- `tb_complex_mac.v` — PASS
	- `tb_delay_line.v` — PASS
	- `tb_fir_filter.v` — PASS
	- `tb_lms_filter.v` — PASS (system ID convergence verified; final weights match target)
	- `tb_lms_update.v` — updated and syntax-checked; run was attempted and included in test sequence
	- All tests compiled and ran with `iverilog` and `vvp` during the refactor steps.

7. Common Pitfalls & Fixes:
	- Mismatched port names: ensure TB uses `*_flat` names when connecting to refactored modules.
	- Avoid old `tap_out` or array ports in DUT instantiation. Use `taps_flat` & unpack in TB.
	- Keep `reg` arrays for test data to preserve readability and maintainable test code.

---

## How to run tests locally (Icarus Verilog)

Use the following commands in the `e:\AdaptiveFilter\fpga` folder to compile & run a single testbench:

```powershell
cd "E:\AdaptiveFilter\fpga"
iverilog -o sim/test_complex_mac.vvp rtl/*.v tb/tb_complex_mac.v
vvp sim/test_complex_mac.vvp
```

To compile multiple TBs at once (examples used during validation):

```powershell
cd "E:\AdaptiveFilter\fpga"
iverilog -o sim/test_delay_line.vvp rtl/delay_line.v tb/tb_delay_line.v
vvp sim/test_delay_line.vvp

iverilog -o sim/test_lms_filter.vvp rtl/*.v tb/tb_lms_filter.v
vvp sim/test_lms_filter.vvp
```

### Common error: Invalid argument / No top-level module

- Symptom: Running iverilog with `rtl/*.v tb/tb_complex_mac.v` from `E:\AdaptiveFilter` returns:
	- "rtl/*.v: Invalid argument"
	- "No top level modules, and no -s option."
	- "sim/test_complex_mac.vvp: Unable to open input file."

- Cause: Paths passed to iverilog are relative and the current working directory doesn't contain `rtl` or `tb` directories. The compiler didn't receive any source files, so it found no top-level modules to compile.

- Fix (recommended): Run iverilog from the `fpga` directory, or supply absolute paths to the RTL/TB files.

Examples:

```powershell
# Option A: cd to fpga directory and run
cd "E:\AdaptiveFilter\fpga"
iverilog -o sim/test_complex_mac.vvp rtl/*.v tb/tb_complex_mac.v
vvp sim/test_complex_mac.vvp

# Option B: Use absolute paths from project root
iverilog -o sim/test_complex_mac.vvp E:\AdaptiveFilter\fpga\rtl\*.v E:\AdaptiveFilter\fpga\tb\tb_complex_mac.v
vvp sim/test_complex_mac.vvp

# Option C: Specify top-level module explicitly with -s if needed (rare)
iverilog -o sim/test_complex_mac.vvp -s tb_complex_mac E:\AdaptiveFilter\fpga\rtl\*.v E:\AdaptiveFilter\fpga\tb\tb_complex_mac.v
vvp sim/test_complex_mac.vvp
```

### Helper script (PowerShell) for running TBs

You can run simulations reliably from any working directory using the script `fpga/scripts/run_tb.ps1`.

Usage (from project root):
```powershell
cd "E:\AdaptiveFilter\fpga"
.\scripts\run_tb.ps1 -tb tb_complex_mac.v
```

The script will:
- Resolve the `fpga` folder as the project root (based on the script location).
- Compile all RTL files under `rtl/` and the requested TB under `tb/`.
- Place the `vvp` output under `fpga/sim/` and run it with `vvp`.

Note: TBs now write VCD files into the `sim/` directory (e.g., `sim/lms_filter_wave.vcd`).
You can open the VCD after running the simulation using the optional `-OpenVcd` switch:

```powershell
.\scripts\run_tb.ps1 -tb tb_lms_filter.v -OpenVcd
```

This starts GTKWave pointing at the TB's VCD if it can find one under `sim/`.


Notes:
- Timescale warnings are not fatal, but add `\`timescale` to RTL or testbench files for consistent simulation.
- If you get "module not found" or module port mismatch errors, double-check TB to RTL port names (look for `*_flat` differences).

---

## Helper Tools & Scripts
- `fpga/tools/vcd_to_csv.py` — Python script to export selected VCD signals into CSV. Key details:
  - Ensure `vcdvcd` API is used properly depending on installed version.
  - Convert sizes to `int()` when required.
  - Use `references_to_ids` and `signals` accordingly.

- `fpga/tools/plot_vcd_compare.m` — MATLAB script to plot results and compare waveform data exported from VCD.

---

## Verilog Port Mapping Cheat Sheet (before → after)
- `x_real[]` → `x_real_flat[16*L-1:0]` (TB packs array to flat) and `assign` at RTL unpacks to `x_real[g]`.
- `x_imag[]` → `x_imag_flat[16*L-1:0]`
- `w_real[]` → `w_real_flat[16*L-1:0]`
- `w_imag[]` → `w_imag_flat[16*L-1:0]`
- `taps_flat[WIDTH*DEPTH-1:0]` → TB unpacks to `tap_out[k] = taps_flat[WIDTH*k +: WIDTH]`

---

## Recommended Next Steps / Cleanups
1. Add `\`timescale 1ns / 1ps` to all RTL files to remove runtime warnings and to guarantee consistent timing behavior among simulations.
2. Add a short CONTRIBUTING or README in `fpga/tools/` explaining how to run the VCD export and MATLAB plotting utility.
3. Consider replacing repeated `generate` blocks in TBs with a small include file or a common `tb_utils.vh` header for packing/unpacking to reduce copy-paste.
4. Add a CI test that runs the main TBs (`tb_complex_mac`, `tb_delay_line`, `tb_lms_filter`) using Icarus as a smoke test on commits.

---

## Raw Test Commands Used During Debugging
- Syntax check / compile:
```powershell
cd "E:\AdaptiveFilter\fpga"
iverilog -t null -Wall rtl/*.v tb/tb_complex_mac.v
```
- Run test:
```powershell
vvp sim/test_complex_mac.vvp
```

---

End of log — keep this `prompt.md` updated when more tests or refactors are done.

