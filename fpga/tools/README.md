VCD -> CSV -> MATLAB helper

Files:
- `vcd_to_csv.py`: Python script that extracts named 16-bit fixed-point signals from a VCD and writes a CSV scaled to floating-point (Q format).
- `plot_vcd_compare.m`: MATLAB batch plot script that uses sample index (0-based) and saves PNGs for `x_real_in`, `d_real_in`, `y_real_out`, `e_real_out`.

Quick steps (PowerShell):

1. Install dependency for Python:
```powershell
python -m pip install vcdvcd
```

2. Run extractor (example):
```powershell
cd e:\AdaptiveFilter\fpga\tools
python .\vcd_to_csv.py --vcd ..\sim\lms_matlab_compare_wave.vcd --out ..\sim\lms_matlab_compare.csv --signals x_real_in d_real_in y_real_out e_real_out --qfrac 15
```

3. In MATLAB, run the batch plot script (adjust paths/output dir as needed):
```matlab
cd('e:/AdaptiveFilter/fpga/tools')
plot_vcd_compare({'..\sim\lms_matlab_compare.csv'}, '..\sim')
```
Outputs will be saved as `..\sim\<basename>_compare.png`. Pass a cell array to process multiple CSVs at once.

Notes:
- The script searches for signals by matching the final identifier (e.g. any signal ending with `.x_real_in`). If multiple matches are found, it picks the first and warns.
- `--qfrac 15` assumes Q1.15 fixed-point format (16-bit signed with 15 fractional bits). Adjust `--qfrac` as needed.
- MATLAB plots use sample index on the x-axis and export PNGs at 150 DPI. Missing signals will be flagged in the subplot title.
