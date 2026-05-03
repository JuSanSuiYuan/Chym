"""Iteratively fix NASM compilation errors"""
import subprocess, re, pathlib

nasm = r"C:\Program Files\NASM\nasm.exe"
files = [
    r"D:\Project\chym\compiler\chym-wasm-loader.nasm",
    r"D:\Project\chym\compiler\chym-codegen-x64.nasm",
    r"D:\Project\chym\compiler\middle\wasmgen\chym-wasmgen.nasm",
]

for f in files:
    p = pathlib.Path(f)
    if not p.exists():
        continue
    print(f"\n=== {p.name} ===")
    for iteration in range(30):
        result = subprocess.run([nasm, "-f", "win64", "-o", "NUL", str(p)],
                                capture_output=True, text=True, encoding="utf-8", errors="replace")
        if result.returncode == 0:
            print(f"  OK after {iteration} iterations")
            break
        stderr = result.stderr
        # Only report the first unique error
        first_error = ""
        for line in stderr.splitlines():
            if "error:" in line.lower():
                first_error = line.strip()
                break
        if not first_error:
            print(f"  OK? (no error found in output)")
            break

        # Check for undefined symbol
        m = re.search(r"symbol `([^']+)' not defined", first_error)
        if m:
            sym = m.group(1)
            print(f"  iter {iteration}: undefined symbol '{sym}'")
            # Could auto-add %define if it's a TOKEN_, but for local labels need manual fix
            continue

        # Check for invalid opcode
        if "invalid combination" in first_error:
            print(f"  iter {iteration}: {first_error}")
            continue

        print(f"  iter {iteration}: {first_error}")
    else:
        print(f"  MAX ITERATIONS - remaining errors")
