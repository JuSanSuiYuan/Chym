import sys; sys.path.insert(0, 'tools')
from chymc import ChymCompiler
c = ChymCompiler()
c.compile('examples/test_var.chym')
from pathlib import Path
wat = Path('examples/temp_output.wat').read_text(encoding='utf-8')
lines = wat.split('\n')
in_func = False
depth = 0
for i, line in enumerate(lines):
    if '$test_var' in line:
        in_func = True
    if in_func:
        print(f'{i+1}: {line}')
        if '(' in line: depth += line.count('(') - line.count(')')
        if in_func and depth <= 0 and line.strip() == ')':
            break
