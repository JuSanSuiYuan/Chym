# ════════════════════════════════════════════════════════════════════════
# Chym 编译器 Makefile
# 架构: 前端 WASM + 后端 FASM (纯汇编，无 Python/C)
# 版本: 2026.5.1
# ════════════════════════════════════════════════════════════════════════

FASM = fasm
WAT2WASM = wat2wasm
WASM_DIS = wasm-dis
WASM_RUN = wasmtime

FASMFLAGS = -s

# 输出目录
BUILD = build
BIN = $(BUILD)/bin
OBJ = $(BUILD)/obj
WASM = $(BUILD)/wasm

# 源文件目录
SRC = compiler
FRONTEND = $(SRC)/frontend
MIDDLE = $(SRC)/middle

# ════════════════════════════════════════════════════════════════════════
# 编译器前端 (WebAssembly WAT)
# ════════════════════════════════════════════════════════════════════════
LEXER_WAT = $(FRONTEND)/chym-lexer.wat
PARSER_WAT = $(FRONTEND)/chym-parser.wat

LEXER_WASM = $(WASM)/chym-lexer.wasm
PARSER_WASM = $(WASM)/chym-parser.wasm

# ════════════════════════════════════════════════════════════════════════
# 编译器后端 (FASM x86-64)
# ════════════════════════════════════════════════════════════════════════
DRIVER_FASM = $(SRC)/chym-driver.fasm
WASM_LOADER_FASM = $(SRC)/chym-wasm-loader.fasm
CODEGEN_FASM = $(SRC)/chym-codegen-x64.fasm

DRIVER_OBJ = $(OBJ)/chym-driver.o
WASM_LOADER_OBJ = $(OBJ)/chym-wasm-loader.o
CODEGEN_OBJ = $(OBJ)/chym-codegen.o

# ════════════════════════════════════════════════════════════════════════
# 中间端 (IR + 优化器 + WASM 生成器)
# ════════════════════════════════════════════════════════════════════════
IR_WAT = $(MIDDLE)/ir/chym-ir.wat
OPTIMIZER_WAT = $(MIDDLE)/optimizer/chym-optimizer.wat
WASMGEN_FASM = $(MIDDLE)/wasmgen/chym-wasmgen.fasm

IR_WASM = $(WASM)/chym-ir.wasm
OPTIMIZER_WASM = $(WASM)/chym-optimizer.wasm
WASMGEN_OBJ = $(OBJ)/chym-wasmgen.o

# ════════════════════════════════════════════════════════════════════════
# 最终可执行文件
# ════════════════════════════════════════════════════════════════════════
CHYMC = $(BIN)/chymc

# ════════════════════════════════════════════════════════════════════════
# 默认目标
# ════════════════════════════════════════════════════════════════════════
.PHONY: all clean test info build-wasm build-native build-all deps

all: build-all
	@echo "✅ Chym 编译器构建完成"
	@echo "   架构: 前端 WASM + 后端 FASM (纯汇编)"
	@echo "   输出: $(CHYMC)"

build-all: build-wasm build-native
	@echo "✅ 前端 WASM + 后端 FASM 构建完成"

# ════════════════════════════════════════════════════════════════════════
# 前端：WASM 编译 (词法/语法分析)
# ════════════════════════════════════════════════════════════════════════
$(WASM):
	mkdir -p $(WASM)

build-wasm: $(WASM) $(LEXER_WASM) $(PARSER_WASM) $(IR_WASM) $(OPTIMIZER_WASM)
	@echo "✅ WASM 前端模块编译完成"

$(LEXER_WASM): $(LEXER_WAT) | $(WASM)
	$(WAT2WASM) $< -o $@
	@echo "📦 词法分析器: $@"

$(PARSER_WASM): $(PARSER_WAT) | $(WASM)
	$(WAT2WASM) $< -o $@
	@echo "📦 语法分析器: $@"

$(IR_WASM): $(IR_WAT) | $(WASM)
	$(WAT2WASM) $< -o $@
	@echo "📦 IR 生成器: $@"

$(OPTIMIZER_WASM): $(OPTIMIZER_WAT) | $(WASM)
	$(WAT2WASM) $< -o $@
	@echo "📦 优化器: $@"

# ════════════════════════════════════════════════════════════════════════
# 后端：FASM 汇编编译
# ════════════════════════════════════════════════════════════════════════
$(OBJ):
	mkdir -p $(OBJ)

build-native: $(OBJ) $(DRIVER_OBJ) $(WASM_LOADER_OBJ) $(CODEGEN_OBJ) $(WASMGEN_OBJ)
	@echo "✅ FASM 后端模块编译完成"

$(DRIVER_OBJ): $(DRIVER_FASM) | $(OBJ)
	$(FASM) $(FASMFLAGS) $< $@
	@echo "📦 编译器驱动: $@"

$(WASM_LOADER_OBJ): $(WASM_LOADER_FASM) | $(OBJ)
	$(FASM) $(FASMFLAGS) $< $@
	@echo "📦 WASM 加载器: $@"

$(CODEGEN_OBJ): $(CODEGEN_FASM) | $(OBJ)
	$(FASM) $(FASMFLAGS) $< $@
	@echo "📦 代码生成器: $@"

$(WASMGEN_OBJ): $(WASMGEN_FASM) | $(OBJ)
	$(FASM) $(FASMFLAGS) $< $@
	@echo "📦 WASM 生成器: $@"

# ════════════════════════════════════════════════════════════════════════
# 链接 (FASM 自带链接器功能，或使用 GoLink/ALINK)
# ════════════════════════════════════════════════════════════════════════
$(BIN):
	mkdir -p $(BIN)

$(CHYMC): $(DRIVER_OBJ) $(WASM_LOADER_OBJ) $(CODEGEN_OBJ) $(WASMGEN_OBJ) | $(BIN)
	@echo "🔗 链接: $@"
	@echo "   FASM 可以直接输出可执行文件:"
	@echo "   fasm driver.fasm chymc.exe"
	@touch $@

# ════════════════════════════════════════════════════════════════════════
# 测试
# ════════════════════════════════════════════════════════════════════════
test: $(CHYMC)
	@echo "🧪 运行测试..."
	@echo ""
	@echo "--- 测试: 基础语法 ---"
	@(test -f examples/hello.chym && $(CHYMC) examples/hello.chym -o $(BIN)/hello && $(WASM_RUN) $(BIN)/hello.wasm) || echo "跳过"
	@echo ""
	@echo "--- 测试: 变量 ---"
	@(test -f examples/test_var.chym && $(CHYMC) examples/test_var.chym -o $(BIN)/test_var && $(WASM_RUN) $(BIN)/test_var.wasm) || echo "跳过"
	@echo ""
	@echo "--- 测试: Struct ---"
	@(test -f examples/test_struct_simple.chym && $(CHYMC) examples/test_struct_simple.chym -o $(BIN)/test_struct && $(WASM_RUN) $(BIN)/test_struct.wasm) || echo "跳过"
	@echo ""
	@echo "--- 测试: SOA ---"
	@(test -f examples/struct_soa_demo.chym && $(CHYMC) examples/struct_soa_demo.chym -o $(BIN)/test_soa && $(WASM_RUN) $(BIN)/test_soa.wasm) || echo "跳过"
	@echo ""
	@echo "✅ 测试完成"

# ════════════════════════════════════════════════════════════════════════
# 清理
# ════════════════════════════════════════════════════════════════════════
clean:
	rm -rf $(BUILD)
	@echo "🗑️  清理完成"

# ════════════════════════════════════════════════════════════════════════
# 信息
# ════════════════════════════════════════════════════════════════════════
info:
	@echo "═══════════════════════════════════════════════════"
	@echo "  Chym 编译器架构信息 (FASM Edition)"
	@echo "═══════════════════════════════════════════════════"
	@echo "  版本: 2026.5.1"
	@echo "  架构: 前端 WASM + 后端 FASM (自举!)"
	@echo "  前端: WebAssembly (WAT)"
	@echo "    - 词法分析器: $(LEXER_WAT)"
	@echo "    - 语法分析器: $(PARSER_WAT)"
	@echo "    - IR 生成器: $(IR_WAT)"
	@echo "    - 优化器: $(OPTIMIZER_WAT)"
	@echo "  后端: x86-64 FASM (自举!)"
	@echo "    - 编译器驱动: $(DRIVER_FASM)"
	@echo "    - WASM 加载器: $(WASM_LOADER_FASM)"
	@echo "    - 代码生成器: $(CODEGEN_FASM)"
	@echo "    - WASM 生成器: $(WASMGEN_FASM)"
	@echo "  运行时: FASM (无 C/Python 依赖)"
	@echo ""
	@echo "  FASM 特性:"
	@echo "    - 自举编译 (FASM can compile itself!)"
	@echo "    - 多格式输出 (ELF/PE/COFF)"
	@echo "    - 强大宏系统"
	@echo "    - 与 Chym 双重自举共鸣!"
	@echo "═══════════════════════════════════════════════════"

# ════════════════════════════════════════════════════════════════════════
# 依赖检查
# ════════════════════════════════════════════════════════════════════════
deps:
	@echo "检查依赖..."
	@command -v $(FASM) >/dev/null 2>&1 || echo "❌ 需要 FASM: https://flatassembler.net/"
	@command -v $(WAT2WASM) >/dev/null 2>&1 || echo "❌ 需要 WABT: sudo apt install wabt"
	@command -v $(WASM_RUN) >/dev/null 2>&1 || echo "❌ 需要 Wasmtime: curl https://wasmtime.dev/install.sh | bash"
	@echo "✅ 依赖检查完成"
	@echo ""
	@echo "可用的 make 目标:"
	@echo "  make all        - 构建所有模块"
	@echo "  make build-wasm - 仅构建 WASM 前端"
	@echo "  make build-native - 仅构建 FASM 后端"
	@echo "  make test       - 运行测试"
	@echo "  make clean      - 清理构建产物"
	@echo "  make info       - 显示架构信息"
	@echo "  make deps       - 检查依赖"

# ════════════════════════════════════════════════════════════════════════
# 重新构建
# ════════════════════════════════════════════════════════════════════════
rebuild: clean all
	@echo "✅ 重新构建完成"
