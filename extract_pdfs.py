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
    print(f"\n{'='*80}")
    print(f"FILE: {pdf_file}")
    print('='*80)

    with pdfplumber.open(pdf_path) as pdf:
        print(f"Total pages: {len(pdf.pages)}")
        for i, page in enumerate(pdf.pages):
            text = page.extract_text()
            if text:
                print(f"\n--- Page {i+1} ---")
                print(text)