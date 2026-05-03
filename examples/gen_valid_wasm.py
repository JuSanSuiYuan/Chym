#!/usr/bin/env python3
"""使用 wasm-tools 生成标准 WASM 模块"""
import subprocess
import tempfile

# WAT source for minimal module that returns 42
WAT = """
(module
  (func (result i32)
    (i32.const 42)
  )
)
"""

def main():
    # 写入临时 WAT 文件
    wat_path = 'd:/PROJECT/chym/examples/test.wat'
    with open(wat_path, 'w') as f:
        f.write(WAT)
    print(f"Wrote WAT to {wat_path}")

    # 使用 wasm-tools 转换为 WASM
    wasm_path = 'd:/PROJECT/chym/examples/test_valid.wasm'
    result = subprocess.run(
        ['C:/Users/Administrator/.cargo/bin/wasm-tools.exe', 'parse', wat_path, '-o', wasm_path],
        capture_output=True,
        text=True
    )

    if result.returncode == 0:
        print("✓ wasm-tools 转换成功!")

        # 读取生成的 WASM
        with open(wasm_path, 'rb') as f:
            wasm = f.read()
        print(f"Generated {len(wasm)} bytes")
        print(f"Hex: {wasm.hex()}")

        # 运行 wasmtime
        print("\n运行 WASM:")
        result = subprocess.run(
            ['C:/Program Files/Wasmtime/bin/wasmtime.exe', wasm_path],
            capture_output=True,
            text=True
        )
        print(f"Exit code: {result.returncode}")
        if result.stdout:
            print(f"Output: {result.stdout}")
        if result.stderr:
            print(f"Stderr: {result.stderr}")
    else:
        print("✗ wasm-tools 失败:")
        print(result.stderr)

if __name__ == '__main__':
    main()
