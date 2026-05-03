import pdfplumber
import os

pdf_dir = r"d:\Project\chym\docs"

pdf_files = [
    "Chym 家族全景介绍（终版）.pdf",
    "HVML 对 Chym 的借鉴意义.pdf",
    "确认架构更新：NASM → FASM.pdf",
    "GMSSH 更适合作为 Chym 生态的集成参考与借鉴对象.pdf"
]

for pdf_file in pdf_files:
    pdf_path = os.path.join(pdf_dir, pdf_file)
    output_file = os.path.join(pdf_dir, pdf_file.replace('.pdf', '.txt'))

    print(f"Processing: {pdf_file}")

    with pdfplumber.open(pdf_path) as pdf:
        with open(output_file, 'w', encoding='utf-8') as f:
            f.write(f"FILE: {pdf_file}\n")
            f.write(f"Total pages: {len(pdf.pages)}\n")
            f.write("="*80 + "\n\n")

            for i, page in enumerate(pdf.pages):
                text = page.extract_text()
                if text:
                    f.write(f"--- Page {i+1} ---\n")
                    f.write(text)
                    f.write("\n\n")

    print(f"  -> Saved to: {output_file}")

print("\nDone!")