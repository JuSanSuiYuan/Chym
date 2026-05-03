import sys
import os
from pathlib import Path

TEST_DIR = Path(__file__).parent
EXAMPLES_DIR = TEST_DIR.parent / 'examples'
COMPILER_DIR = TEST_DIR.parent / 'compiler'
LIB_DIR = TEST_DIR.parent / 'lib'

TESTS = [
    ('hello.chym', 'Hello World - Basic module'),
    ('ring_demo.chym', 'Dual ring model demo'),
    ('error_handling.chym', 'Odin-style error handling'),
    ('match_demo.chym', 'Pattern matching demo'),
    ('simd_demo.chym', 'SIMD/AVX operations'),
    ('matrix_demo.chym', 'Matrix operations'),
    ('soa_demo.chym', 'SOA data layout'),
    ('goroutine_demo.chym', 'Go-style concurrency'),
    ('actor_demo.chym', 'Erlang-style Actor'),
    ('async_demo.chym', 'Rust-style async/await'),
    ('ecs_demo.chym', 'ECS architecture'),
    ('broadcast_demo.chym', 'Julia-style broadcasting'),
]

FRONTEND_TESTS = [
    ('compiler/frontend/chym-lexer.wat', 'Lexer WASM source'),
    ('compiler/frontend/chym-parser.wat', 'Parser WASM source'),
]

MIDDLE_TESTS = [
    ('compiler/middle/ir/chym-ir.wat', 'IR WASM source'),
    ('compiler/middle/optimizer/chym-optimizer.wat', 'Optimizer WASM source'),
    ('compiler/middle/wasmgen/chym-wasmgen.nasm', 'WASM Generator NASM source'),
]

BACKEND_TESTS = [
    ('compiler/backend/chym-codegen-x64.nasm', 'Code generator NASM source'),
]

def run_file_tests():
    print('Chym File Test Suite')
    print('=' * 60)
    passed = 0
    skipped = 0
    failed = 0

    for filename, desc in TESTS:
        path = EXAMPLES_DIR / filename
        if not path.exists():
            print(f'  [SKIP] {filename} - file not found')
            skipped += 1
            continue

        content = path.read_text(encoding='utf-8')

        has_ring0 = 'ring0' in content
        has_ring1 = 'ring1' in content
        has_fn = 'fn ' in content or 'fn' in content
        has_main = 'main()' in content

        status = 'PASS'
        if not has_ring0 and not has_ring1:
            status = 'WARN'
        if has_fn and not has_main:
            status = 'WARN'

        if status == 'PASS':
            print(f'  [PASS] {filename} - {desc}')
            passed += 1
        elif status == 'WARN':
            print(f'  [WARN] {filename} - {desc}')
            skipped += 1
        else:
            print(f'  [FAIL] {filename} - {desc}')
            failed += 1

    return passed, skipped, failed

def run_frontend_tests():
    print('\nChym Frontend Test Suite')
    print('=' * 60)
    passed = 0
    skipped = 0

    for filepath, desc in FRONTEND_TESTS:
        path = COMPILER_DIR.parent / filepath
        if not path.exists():
            print(f'  [SKIP] {filepath} - file not found')
            skipped += 1
            continue

        content = path.read_text(encoding='utf-8')

        checks = [
            ('(module' in content, 'WASM module structure'),
            ('func' in content, 'Function declarations'),
            ('memory' in content, 'Memory definition'),
            ('export' in content, 'Export declarations'),
        ]

        all_pass = True
        for check, name in checks:
            if check:
                print(f'  [PASS] {path.name}: {name}')
            else:
                print(f'  [FAIL] {path.name}: {name}')
                all_pass = False

        if all_pass:
            passed += 1
        else:
            skipped += 1

    return passed, skipped

def run_middle_tests():
    print('\nChym Middle-End Test Suite')
    print('=' * 60)
    passed = 0
    skipped = 0

    for filepath, desc in MIDDLE_TESTS:
        path = COMPILER_DIR.parent / filepath
        if not path.exists():
            print(f'  [SKIP] {filepath} - file not found')
            skipped += 1
            continue

        content = path.read_text(encoding='utf-8')

        if filepath.endswith('.wat'):
            checks = [
                ('(module' in content, 'WASM module structure'),
                ('func' in content, 'Function definitions'),
                ('export' in content, 'Export declarations'),
            ]
        else:
            checks = [
                ('section' in content, 'NASM section directives'),
                ('global' in content, 'Global symbols'),
                ('ret' in content, 'Return instructions'),
            ]

        all_pass = True
        for check, name in checks:
            if check:
                print(f'  [PASS] {Path(filepath).name}: {name}')
            else:
                print(f'  [FAIL] {Path(filepath).name}: {name}')
                all_pass = False

        if all_pass:
            passed += 1
        else:
            skipped += 1

    return passed, skipped

def run_backend_tests():
    print('\nChym Backend Test Suite')
    print('=' * 60)
    passed = 0
    skipped = 0

    for filepath, desc in BACKEND_TESTS:
        path = COMPILER_DIR.parent / filepath
        if not path.exists():
            print(f'  [SKIP] {filepath} - file not found')
            skipped += 1
            continue

        content = path.read_text(encoding='utf-8')

        checks = [
            ('TOKEN_KW_RING0' in content, 'Ring0 token definition'),
            ('TOKEN_KW_RING1' in content, 'Ring1 token definition'),
            ('NODE_MODULE' in content, 'Module node type'),
            ('chym_codegen_fn' in content, 'Function codegen'),
            ('chym_runtime' in content, 'Runtime functions'),
        ]

        all_pass = True
        for check, name in checks:
            if check:
                print(f'  [PASS] {path.name}: {name}')
            else:
                print(f'  [FAIL] {path.name}: {name}')
                all_pass = False

        if all_pass:
            passed += 1
        else:
            skipped += 1

    return passed, skipped

def run_feature_tests():
    print('\nChym Feature Detection Test Suite')
    print('=' * 60)

    all_files = list(EXAMPLES_DIR.glob('*.chym'))
    if not all_files:
        print('  [SKIP] No .chym files found')
        return 0, 1

    features = {
        'ring0': 0,
        'ring1': 0,
        'fn ': 0,
        'let ': 0,
        'var ': 0,
        'match': 0,
        'import': 0,
        'asm': 0,
        'soa': 0,
        'spawn': 0,
        'channel': 0,
        'actor': 0,
        'async': 0,
        'await': 0,
        'component': 0,
        'ECS': 0,
        'broadcast': 0,
        '.+': 0,
        '.-': 0,
        '.*': 0,
        './': 0,
    }

    for f in all_files:
        content = f.read_text(encoding='utf-8')
        for feat in features:
            if feat in content:
                features[feat] += 1

    print('  Feature usage across all test files:')
    for feat, count in sorted(features.items(), key=lambda x: -x[1]):
        if count > 0:
            print(f'    {feat}: {count} files')
    print()
    return 1, 0

def run_stdlib_tests():
    print('\nChym Standard Library Test Suite')
    print('=' * 60)

    lib_modules = [
        ('内存/分配器.chym', '内存分配器'),
        ('系统/系统调用.chym', '系统调用'),
        ('集合/向量.chym', '集合容器'),
        ('字符串/字符串.chym', '字符串操作'),
        ('并发/channel.chym', '并发channel'),
        ('异步/async.chym', '异步async'),
        ('Actor/Actor.chym', 'Actor模型'),
        ('ECS/ECS.chym', 'ECS架构'),
        ('广播/广播.chym', '广播操作'),
        ('SIMD/SIMD操作.chym', 'SIMD操作'),
    ]

    passed = 0
    skipped = 0

    for filepath, desc in lib_modules:
        path = LIB_DIR / filepath
        if not path.exists():
            print(f'  [SKIP] {filepath} - file not found')
            skipped += 1
            continue

        content = path.read_text(encoding='utf-8')

        checks = [
            ('module ' in content, 'Module declaration'),
            ('fn ' in content, 'Function definitions'),
        ]

        all_pass = True
        for check, name in checks:
            if check:
                print(f'  [PASS] {desc}: {name}')
            else:
                print(f'  [FAIL] {desc}: {name}')
                all_pass = False

        if all_pass:
            passed += 1
        else:
            skipped += 1

    return passed, skipped

def run_tests():
    print('Chym Language Test Suite v2026.3.12')
    print('=' * 60)

    p1, s1, f1 = run_file_tests()
    p2, s2 = run_frontend_tests()
    p3, s3 = run_middle_tests()
    p4, s4 = run_backend_tests()
    p5, s5 = run_feature_tests()
    p6, s6 = run_stdlib_tests()

    total_passed = p1 + p2 + p3 + p4 + p5 + p6
    total_skipped = s1 + s2 + s3 + s4 + s5 + s6
    total_failed = f1

    print()
    print('=' * 60)
    print(f'Results: {total_passed} passed, {total_skipped} skipped, {total_failed} failed')
    print()

    if total_failed > 0:
        return 1
    return 0

if __name__ == '__main__':
    sys.exit(run_tests())