#!/usr/bin/env python3
"""
vcd_to_csv.py

Extract named 16-bit fixed-point signals from a VCD and export to CSV.

Usage:
  python vcd_to_csv.py --vcd ../sim/lms_matlab_compare_wave.vcd --out lms_matlab_compare.csv \
        --signals x_real_in d_real_in y_real_out e_real_out --qfrac 15

This script finds signals by suffix (match final identifier), aligns waveform changes
on the union of times, converts 2's-complement 16-bit values to signed ints and
scales by 2^-qfrac to produce floating values.
"""
import argparse
import csv
import sys
from vcdvcd import VCDVCD


def parse_args():
    p = argparse.ArgumentParser()
    p.add_argument("--vcd", required=True, help="Path to VCD file")
    p.add_argument("--out", required=True, help="Output CSV file path")
    p.add_argument("--signals", nargs='+', required=True,
                   help="List of signal base names to extract (e.g. x_real_in d_real_in)")
    p.add_argument("--qfrac", type=int, default=15, help="Number of fractional bits (Q format)")
    return p.parse_args()


def match_reference_name(reference, basename):
    # strip bit range suffix
    ref_no_slice = reference.split('[')[0]
    tail = ref_no_slice.split('.')[-1].split('/')[-1]
    return tail == basename


def find_signal_info(vcd, basename):
    refs = [r for r in vcd.references_to_ids.keys() if match_reference_name(r, basename)]
    if not refs:
        refs = [r for r in vcd.references_to_ids.keys() if basename in r]
    if not refs:
        return None
    if len(refs) > 1:
        print(f"Warning: multiple candidates for '{basename}': choosing first: {refs[0]}")
    ref = refs[0]
    id_code = vcd.references_to_ids[ref]
    sig = vcd.data[id_code]
    return {
        'basename': basename,
        'reference': ref,
        'id_code': id_code,
        'size': int(sig.size) if sig.size is not None else len(sig.tv[0][1]) if sig.tv else 0,
        'tv': sig.tv,
    }


def binstr_to_signed_int(s, width):
    # s is bitstring like '1010' or decimal string
    if s is None:
        return None
    sval = s.decode() if isinstance(s, bytes) else str(s)
    sval = sval.strip()
    if sval.lower() in {'z', 'x'}:
        return None
    if sval.startswith('b'):
        sval = sval[1:]
    if all(c in '01' for c in sval):
        sval = sval.zfill(width)
        ival = int(sval, 2)
        if width > 0 and (ival & (1 << (width - 1))):
            ival -= (1 << width)
        return ival
    # not a plain binary string; try parsing as int
    try:
        return int(sval, 0)
    except Exception:
        try:
            return int(sval)
        except Exception:
            return None


def align_and_extract(signal_infos, qfrac):
    # Collect all times
    time_sets = []
    for info in signal_infos:
        time_sets.append([t for t, _ in info['tv']])

    times = sorted({t for sub in time_sets for t in sub})

    idx_map = {info['reference']: 0 for info in signal_infos}
    last_values = {info['reference']: None for info in signal_infos}

    rows = []
    for sample_idx, t in enumerate(times):
        row = {'sample': sample_idx, 'time': t}
        for info in signal_infos:
            ref = info['reference']
            tv = info['tv']
            # advance pointer while next change time <= t
            while idx_map[ref] < len(tv) and tv[idx_map[ref]][0] <= t:
                last_values[ref] = tv[idx_map[ref]][1]
                idx_map[ref] += 1
            ival = binstr_to_signed_int(last_values[ref], info['size'])
            if ival is None:
                row[info['basename']] = ''
            else:
                row[info['basename']] = ival / (2 ** qfrac)
        rows.append(row)
    return rows


def main():
    args = parse_args()
    vcd = VCDVCD(args.vcd, store_tvs=True)

    infos = []
    for s in args.signals:
        info = find_signal_info(vcd, s)
        if info is None:
            print(f"ERROR: signal '{s}' not found in VCD.")
            print("Available signals (sample):", list(vcd.references_to_ids.keys())[:10])
            sys.exit(1)
        infos.append(info)
        print(f"Found {s} -> {info['reference']} (id {info['id_code']}, width {info['size']})")

    rows = align_and_extract(infos, args.qfrac)

    # Write CSV: header time + basenames
    header = ['sample', 'time'] + args.signals
    with open(args.out, 'w', newline='') as f:
        w = csv.writer(f)
        w.writerow(header)
        for r in rows:
            line = [r['sample'], r['time']] + [r.get(name, '') for name in args.signals]
            w.writerow(line)

    print(f"Wrote {len(rows)} rows to {args.out}")


if __name__ == '__main__':
    main()
