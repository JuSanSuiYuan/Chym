"""Fix NASM files: add DEFAULT REL, fix implicit ABS warnings"""
import pathlib, sys

nasm = r"C:\Program Files\NASM\nasm.exe"  # or wherever

files = [
    r"D:\Project\chym\compiler\chym-driver.nasm",
    r"D:\Project\chym\compiler\chym-wasm-loader.nasm",
    r"D:\Project\chym\compiler\chym-codegen-x64.nasm",
    r"D:\Project\chym\compiler\middle\wasmgen\chym-wasmgen.nasm",
]

for f in files:
    p = pathlib.Path(f)
    if not p.exists():
        print(f"SKIP: {f}")
        continue
    content = p.read_text(encoding="utf-8")
    original = content

    # Add DEFAULT REL after section .text if not already present
    # Strategy: add it right before the first 'section .text' line
    lines = content.split("\n")
    new_lines = []
    has_default_rel = False
    for line in lines:
        if "DEFAULT REL" in line:
            has_default_rel = True
        new_lines.append(line)

    if not has_default_rel:
        for i, line in enumerate(new_lines):
            if line.strip().startswith("section .text"):
                # Insert DEFAULT REL before it
                new_lines.insert(i, "DEFAULT REL")
                break
        content = "\n".join(new_lines)
        p.write_text(content, encoding="utf-8")
        print(f"FIXED: Added DEFAULT REL to {p.name}")
    else:
        print(f"OK: {p.name} already has DEFAULT REL")
