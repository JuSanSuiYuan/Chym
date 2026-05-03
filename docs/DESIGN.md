# Chym 语言设计文档

## 版本: 2026.5.1 (FASM 自举 + 双环混合架构)

## FASM 核心优势借鉴

Chym 编译器后端从 NASM 更新为 FASM，获得了以下核心优势：

### 1. 自举一致性 (Self-Hosting Consistency)
- **FASM 自身可自举编译**: 与 Chym 自举哲学形成双重自举共鸣
- **哲学契合**: "用自举的汇编器写自举的编译器"⸺闭环更完整

### 2. 多格式输出 (Multi-Format Output)
- **单二进制多格式**: ELF/PE/COFF/原生二进制，无需额外工具链
- **简化构建流程**: 一个后端覆盖所有原生目标

### 3. 强大宏系统 (Powerful Macro System)
- **编译期元编程**: 支持复杂宏生成，减少运行时开销
- **代码复用**: 宏抽象提高代码复用性

## MoonBit 核心策略借鉴

Chym 从 MoonBit 借鉴了以下四大核心策略：

### 1. 高可靠性 (High Reliability)
- **强类型系统**: 完整的 IR 类型系统 (14种类型)
- **AI友好的错误提示**: 结构化错误代码和位置信息
- **验证函数**: 类型和操作码验证确保IR有效性

### 2. 快速性能 (Fast Performance)
- **多级优化Pass**: 4个优化级别 (none/basic/full/aggressive)
- **9种优化策略**: 常量折叠、死代码消除、函数内联、循环展开、CSE、SIMD向量化等
- **SIMD原生支持**: 并行计算操作码

### 3. 易于阅读 (Easy to Read)
- **清晰的模块结构**: 每个编译器组件都有明确职责
- **一致性命名**: `ir_type_*`, `ir_op_*`, `opt_pass_*` 统一前缀
- **完整注释**: 每个函数都有功能说明

### 4. 结构化并发 (Structured Concurrency)
- **async scope**: 异步任务在scope退出时自动完成
- **Task管理**: spawn/await/channel/select完整支持
- **Actor模型**: 状态封装和消息传递

## 编译器架构

Chym 编译器采用 **FASM + WebAssembly 双环混合架构**：

```
┌─────────────────────────────────────────────────────────┐
│                     前端 (WASM)                          │
│  ┌─────────────────┐  ┌─────────────────┐              │
│  │ chym-lexer.wat  │  │ chym-parser.wat │              │
│  │   词法分析器     │  │   语法分析器     │              │
│  └─────────────────┘  └─────────────────┘              │
└─────────────────────────────────────────────────────────┘
                          ↓
┌─────────────────────────────────────────────────────────┐
│                    中端 (混合)                          │
│  ┌─────────────────┐  ┌─────────────────┐              │
│  │   chym-ir.wat   │  │chym-optimizer.wat│              │
│  │  中间表示(IR)    │  │   跨环优化器     │              │
│  └─────────────────┘  └─────────────────┘              │
│  ┌─────────────────────────────────┐                   │
│  │      chym-wasmgen.fasm          │                   │
│  │        WASM 代码生成器           │                   │
│  └─────────────────────────────────┘                   │
└─────────────────────────────────────────────────────────┘
                          ↓
┌─────────────────────────────────────────────────────────┐
│                    后端 (FASM)                          │
│  ┌─────────────────────────────────┐                   │
│  │    chym-codegen-x64.fasm        │                   │
│  │      x86-64 代码生成器           │                   │
│  └─────────────────────────────────┘                   │
│  ┌─────────────────────────────────┐                   │
│  │       运行时库 (FASM)            │                   │
│  │  SIMD/AVX | 矩阵 | SOA | Actor  │                   │
│  └─────────────────────────────────┘                   │
└─────────────────────────────────────────────────────────┘
```

## 双环混合编译架构

```
┌─────────────────────────────────────────────────────────────┐
│                    Ring1 (接口层 - WASM)                    │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ 业务逻辑：声明式语法、安全沙箱、纯 Markdown 注释       │  │
│  │ 跨平台可移植、与 Chym AI 工具链无缝集成               │  │
│  └──────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────┘
                            │ SOA 零拷贝数据流
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                    Ring0 (实现层 - FASM)                    │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ 系统核心/热点：手写汇编、直接内存访问、零抽象          │  │
│  │ FASM 自举、极致性能、多格式原生输出 (ELF/PE/COFF)    │  │
│  └──────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────┘
```

## .mych 可执行格式

.mych 是 Chym 极简哲学的物理载体：

```
┌──────────────────────────────────────┐
│ 1. Header (UTF-8 Magic: "MyCH")     │
│    - Mode: Native / Hosted           │
│    - Mounts Offset / Markdown Offset  │
├──────────────────────────────────────┤
│ 2. Mount Manifest (Markdown)          │
│    - "/net:tcp" -> required          │
│    - "/dev/gpu" -> optional          │
├──────────────────────────────────────┤
│ 3. Segments (FASM/WASM)             │
│    - __RING0 (FASM/汇编/特权实现)    │
│    - __RING1 (WASM/业务接口)         │
│    - __SOA_SCHEMA (零拷贝类型布局)   │
├──────────────────────────────────────┤
│ 4. Tail Markdown Zone                 │
│    - API 文档、协作规则               │
└──────────────────────────────────────┘
```

## 编译器前端 (WASM)

### 词法分析器 (chym-lexer.wat)

负责将源代码转换为 token 序列。

**MoonBit改进特性:**
- 错误代码追踪 (`get_error_code`, `set_error`)
- 位置追踪 (`advance_line`, `advance_col`)
- 字符分类函数 (`is_whitespace`, `is_digit`, `is_alpha`)
- 词法单元解析 (`tokenize_ident`, `tokenize_number`, `skip_whitespace`)
- 重置功能 (`reset_lexer`)

**支持的 Token 类型:**

| Token | 值 | 说明 |
|-------|---|------|
| `ring0` | 1 | ring0 安全域 |
| `ring1` | 2 | ring1 安全域 |
| `fn` | 3 | 函数声明 |
| `let` | 4 | 不可变绑定 |
| `var` | 5 | 可变绑定 |
| `if` | 6 | 条件语句 |
| `for` | 7 | 循环语句 |
| `while` | 8 | while 循环 |
| `return` | 9 | 返回语句 |
| `match` | 10 | 模式匹配 |
| `import` | 11 | 导入模块 |
| `module` | 12 | 模块声明 |
| `run0` | 13 | ring0 调用 |
| `asm` | 14 | 内联汇编 |
| `defer` | 15 | 延迟执行 |
| `main` | 16 | 主函数 |

### 语法分析器 (chym-parser.wat)

将 token 序列转换为 AST（抽象语法树）。

**MoonBit改进特性:**
- 结构化错误报告 (错误代码 + 行号 + 列号)
- 节点分配器 (`alloc_node`)
- 每个语法构造都有专用解析函数
- 重置和计数功能

**支持的 AST 节点:**

| 节点类型 | 值 | 说明 |
|---------|---|------|
| `NODE_MODULE` | 256 | 模块节点 |
| `NODE_FN_DEF` | 257 | 函数定义 |
| `NODE_LET` | 258 | let 绑定 |
| `NODE_VAR` | 259 | var 绑定 |
| `NODE_IF` | 260 | 条件语句 |
| `NODE_FOR` | 261 | for 循环 |
| `NODE_WHILE` | 262 | while 循环 |
| `NODE_RETURN` | 263 | 返回语句 |
| `NODE_MATCH` | 264 | 模式匹配 |
| `NODE_CALL` | 265 | 函数调用 |
| `NODE_BINARY` | 266 | 二元运算 |
| `NODE_UNARY` | 267 | 一元运算 |
| `NODE_LITERAL` | 268 | 字面量 |
| `NODE_IDENT` | 269 | 标识符 |
| `NODE_RUN0` | 270 | ring0 调用 |
| `NODE_ASM` | 271 | 内联汇编 |
| `NODE_MATCH_BRANCH` | 272 | 匹配分支 |
| `NODE_SOA` | 273 | SOA 数据 |
| `NODE_DEFER` | 274 | 延迟执行 |
| `NODE_SPAWN` | 280 | 协程 spawn |
| `NODE_CHANNEL` | 281 | Channel 创建 |
| `NODE_ASYNC` | 282 | 异步函数 |
| `NODE_AWAIT` | 283 | Await 表达式 |
| `NODE_ACTOR` | 284 | Actor 定义 |
| `NODE_COMPONENT` | 285 | ECS 组件 |
| `NODE_ENTITY` | 286 | ECS 实体 |
| `NODE_SYSTEM` | 287 | ECS 系统 |
| `NODE_BROADCAST` | 288 | 广播操作 |
| `NODE_SELECT` | 289 | Select 语句 |

## 编译器中端 (混合)

### 中间表示 (chym-ir.wat)

定义 Chym 的中间表示，支持 ring0/ring1 双环模型。

**MoonBit改进特性:**
- 完整的类型系统 (14种类型)
- 完整的操作码表 (55种操作)
- 函数和基本块管理
- IR验证函数
- 类型大小查询

**IR 操作码:**

| 操作 | 值 | 说明 |
|-----|---|------|
| `IR_OP_ADD` | 1 | 加法 |
| `IR_OP_SUB` | 2 | 减法 |
| `IR_OP_MUL` | 3 | 乘法 |
| `IR_OP_DIV` | 4 | 除法 |
| `IR_OP_MOD` | 5 | 取模 |
| `IR_OP_NEG` | 6 | 取负 |
| `IR_OP_NOT` | 7 | 逻辑非 |
| `IR_OP_AND` | 8 | 逻辑与 |
| `IR_OP_OR` | 9 | 逻辑或 |
| `IR_OP_XOR` | 10 | 异或 |
| `IR_OP_SHL` | 11 | 左移 |
| `IR_OP_SHR` | 12 | 右移 |
| `IR_OP_EQ` | 13 | 相等 |
| `IR_OP_NE` | 14 | 不等 |
| `IR_OP_LT` | 15 | 小于 |
| `IR_OP_LE` | 16 | 小于等于 |
| `IR_OP_GT` | 17 | 大于 |
| `IR_OP_GE` | 18 | 大于等于 |
| `IR_OP_BR` | 19 | 无条件跳转 |
| `IR_OP_BR_IF` | 20 | 条件跳转 |
| `IR_OP_RETURN` | 21 | 返回 |
| `IR_OP_CALL` | 22 | 函数调用 |
| `IR_OP_TAIL_CALL` | 23 | 尾调用 |
| `IR_OP_SWITCH` | 24 | Switch 语句 |
| `IR_OP_LOAD` | 25 | 内存加载 |
| `IR_OP_STORE` | 26 | 内存存储 |
| `IR_OP_ALLOC` | 27 | 内存分配 |
| `IR_OP_FREE` | 28 | 内存释放 |
| `IR_OP_PTR_CAST` | 29 | 指针转换 |
| `IR_OP_PTR_OFFSET` | 30 | 指针偏移 |
| `IR_OP_SIMD_ADD` | 31 | SIMD 加法 |
| `IR_OP_SIMD_SUB` | 32 | SIMD 减法 |
| `IR_OP_SIMD_MUL` | 33 | SIMD 乘法 |
| `IR_OP_SIMD_DIV` | 34 | SIMD 除法 |
| `IR_OP_SIMD_LOAD` | 35 | SIMD 加载 |
| `IR_OP_SIMD_STORE` | 36 | SIMD 存储 |
| `IR_OP_SPAWN` | 37 | 协程 spawn |
| `IR_OP_CHANNEL_CREATE` | 38 | 创建 Channel |
| `IR_OP_CHANNEL_SEND` | 39 | Channel 发送 |
| `IR_OP_CHANNEL_RECV` | 40 | Channel 接收 |
| `IR_OP_SELECT` | 41 | Select 语句 |
| `IR_OP_AWAIT` | 42 | Await 表达式 |
| `IR_OP_ACTOR_SPAWN` | 43 | Actor spawn |
| `IR_OP_ACTOR_SEND` | 44 | Actor 发送 |
| `IR_OP_ACTOR_RECV` | 45 | Actor 接收 |
| `IR_OP_RING_TRANSITION` | 46 | Ring 转换 |
| `IR_OP_RING_CALL` | 47 | Ring 调用 |
| `IR_OP_BITCAST` | 48 | 位转换 |
| `IR_OP_ZEXT` | 49 | 零扩展 |
| `IR_OP_SEXT` | 50 | 符号扩展 |
| `IR_OP_TRUNC` | 51 | 截断 |
| `IR_OP_FPTOUI` | 52 | 浮点到无符号 |
| `IR_OP_FPTOSI` | 53 | 浮点到有符号 |
| `IR_OP_UITOFP` | 54 | 无符号到浮点 |
| `IR_OP_SITOFP` | 55 | 有符号到浮点 |

**IR 类型:**

| 类型 | 值 | 大小(字节) |
|-----|---|-----------|
| `IR_TYPE_VOID` | 0 | - |
| `IR_TYPE_I8` | 1 | 1 |
| `IR_TYPE_I16` | 2 | 2 |
| `IR_TYPE_I32` | 3 | 4 |
| `IR_TYPE_I64` | 4 | 8 |
| `IR_TYPE_F32` | 5 | 4 |
| `IR_TYPE_F64` | 6 | 8 |
| `IR_TYPE_BOOL` | 7 | 1 |
| `IR_TYPE_PTR` | 8 | 8 |
| `IR_TYPE_ARRAY` | 9 | 可变 |
| `IR_TYPE_STRUCT` | 10 | 可变 |
| `IR_TYPE_FUNC` | 11 | - |
| `IR_TYPE_CHANNEL` | 12 | - |
| `IR_TYPE_ACTOR` | 13 | - |

### 跨环优化器 (chym-optimizer.wat)

支持多种优化策略：

**MoonBit改进特性:**
- 多级优化 (0-3级)
- 独立优化Pass函数
- 优化计数和统计
- 性能预估

**优化级别:**

| 级别 | 值 | 优化 |
|-----|---|-----|
| `OPT_LEVEL_NONE` | 0 | 无优化 |
| `OPT_LEVEL_BASIC` | 1 | 基本优化 (常量折叠、死代码消除) |
| `OPT_LEVEL_FULL` | 2 | 全部优化 (+内联、CSE、循环展开) |
| `OPT_LEVEL_AGGRESSIVE` | 3 | 激进优化 (+SIMD向量化、控制流优化、环转换) |

**优化Pass:**

| Pass | 值 | 说明 |
|-----|---|-----|
| `OPT_PASS_CONST_FOLD` | 1 | 常量折叠 |
| `OPT_PASS_DCE` | 2 | 死代码消除 |
| `OPT_PASS_INLINE` | 3 | 函数内联 |
| `OPT_PASS_LOOP_UNROLL` | 4 | 循环展开 |
| `OPT_PASS_CSE` | 5 | 公共子表达式消除 |
| `OPT_PASS_CF` | 6 | 控制流优化 |
| `OPT_PASS_SIMD` | 7 | SIMD向量化 |
| `OPT_PASS_RING_TRANS` | 8 | 环转换优化 |
| `OPT_PASS_TYPE_PROP` | 9 | 类型传播 |

### WASM 代码生成器 (chym-wasmgen.fasm)

将 IR 转换为 WebAssembly 字节码。

**支持的 WASM 指令:**

| 类别 | 指令 |
|-----|------|
| 控制流 | `block`, `loop`, `if`, `else`, `end`, `br`, `br_if`, `return` |
| 变量 | `local.get`, `local.set`, `local.tee`, `global.get`, `global.set` |
| 运算 | `i32.add`, `i32.sub`, `i32.mul`, `i32.div_s`, `i32.and`, `i32.or`, `i32.xor` |
| 比较 | `i32.eq`, `i32.ne`, `i32.lt_s`, `i32.le_s`, `i32.gt_s`, `i32.ge_s` |
| 内存 | `i32.load`, `i32.store`, `memory.size`, `memory.grow` |
| 扩展 | `ring_transition`, `actor_send`, `actor_receive`, `spawn`, `await` |

## 编译器后端 (FASM)

### x86-64 代码生成器 (chym-codegen-x64.fasm)

将 IR 转换为 x86-64 机器码，支持 FASM 宏系统进行编译期代码生成。

**FASM 特性支持:**
- 宏过程 (`macro` 过程)
- 条件汇编 (`if/else/endif`)
- 重复块 (`rept`, `irp`)
- 结构体 (`struc`)

**运行时支持:**

- 内存分配 (`chym_runtime_malloc`, `chym_runtime_free`)
- 线程管理 (`chym_runtime_spawn`, `chym_runtime_yield`)
- SIMD 操作 (`chym_runtime_avx2_matmul`, `chym_matrix_multiply`)
- SOA 操作 (`chym_soa_create`, `chym_soa_get`, `chym_soa_set`)
- Actor 支持 (`chym_actor_send`, `chym_actor_receive`)
- 错误处理 (`chym_runtime_panic`, `chym_runtime_assert`)

## 语言特性

### 双环安全模型

- **ring0**: 底层控制，直接硬件访问，内联汇编
- **ring1**: 安全模式，内存安全，标准库访问

### Go 风格并发

- `goroutine`: 轻量级线程
- `channel`: 消息传递通道
- `select`: 多通道选择

### Rust 风格异步

- `async`/`await`: 异步函数
- `future`: 未来值
- `spawn`: 任务生成

### Erlang 风格 Actor

- 消息传递并发
- 状态封装
- 监督树

### Julia 风格广播

- `.+`, `.-`, `.*`, `./`: 逐元素运算
- 标量广播
- 条件选择

### ECS 架构

- `component`: 组件定义
- `entity`: 实体创建
- `system`: 系统更新

## MyCH 注册树系统

### 设计理念

MyCH 注册树是借鉴多平台优势融合创新的配置管理系统：

| 借鉴来源 | 特性 |
|---------|------|
| Windows 注册表 | 统一命名空间、层次路径 |
| Linux /proc | 人类可读文本接口 |
| NixOS | 声明式配置、世代管理 |
| iOS Keychain | 敏感数据加密存储 |
| Carchive | 原子更新、版本快照 |
| Android SharedPreferences | 键值存储、跨进程 |
| 数据库 | 事务 ACID 特性 |

### 核心模块

```
lib/MyCH/service/registry/
├── registry_main.chym   # 核心注册表、路径操作、监听
├── schema.chym          # Schema类型系统、验证序列化
├── generation.chym      # 世代管理、回滚、声明式配置
├── transaction.chym     # 事务机制、原子操作、检查点
├── secrets.chym         # 敏感数据加密、Keychain
└── soa_view.chym        # SOA零拷贝视图
```

### 核心 API

```chym
import mych::service::registry

registry::init()

registry::write("/apps/editor/config/theme", "dark".as_bytes(), 0x01)
let theme = registry::read("/apps/editor/config/theme")

let watcher = registry::watch("/apps/editor/config/theme", fn(path, value) {
    println("配置变更: {path}")
})

let tx = registry::begin_transaction("批量更新")
registry::write("/apps/editor/config/font_size", int_to_bytes(16), 0x02)
registry::commit_transaction(&tx)

let gen_id = registry::create_generation("备份点")
registry::rollback_to_generation(gen_id)

registry::store_password("gmail", "user@example.com", "secret123")
let pwd = registry::get_password("gmail", "user@example.com")
```

### Schema 类型系统

```chym
pub trait Schema {
    fn id() -> u64
    fn validate(data: []u8) -> bool
    fn default() -> Self
    fn serialize(value: Self) -> []u8
    fn deserialize(data: []u8) -> !Self
}

registry::register_schema[MyConfig]("my.config")
```

### 世代管理

```chym
let gen_id = registry::create_generation("版本快照")
let generations = registry::list_generations()
registry::rollback_to_generation(gen_id)

let target = TargetState {
    services: [ServiceConfig { name: "httpd", enabled: true }],
    apps: [],
    kernel_params: []
}
registry::apply_target_state(target)
```

### 事务机制

```chym
let tx = registry::begin_transaction("原子更新")
registry::write("/apps/counter/value", int_to_bytes(1), 0x02)
registry::commit_transaction(&tx)

registry::rollback_transaction(&tx)
```

## chymSh 交互式 Shell

### 概述

chymSh 是 MyCH 的默认 Shell，灵感来自 TempleOS 的 HolyC，即时编译执行。

### 核心特性

| 特性 | 说明 |
|-----|------|
| 即时编译 | HolyC风格，代码即时执行 |
| 双环切换 | `ring0`/`ring1` 切换安全模式 |
| WASM 加载 | 动态加载 .wasm 模块 |
| 内联汇编 | `run0 asm { }` 执行汇编 |
| 点阵背景 | 可配置 dot-matrix 视觉效果 |
| Matrix 输入 | Ctrl+Alt+Tab 激活 |

### 命令列表

| 命令 | 说明 |
|-----|------|
| `.help` | 显示帮助 |
| `.quit` | 退出 Shell |
| `.build` | 编译 .chym 文件 |
| `.load` | 加载 .wasm 模块 |
| `.ast` | 显示 AST |
| `.tokens` | 显示 Token |
| `.mem` | 显示内存统计 |
| `ring0` | 切换到 ring0 模式 |
| `ring1` | 切换到 ring1 模式 |
| `run0 asm{}` | 执行内联汇编 |
| `import` | 导入模块 |

### 文件关联

chymSh 与操作系统深度集成，支持 `.chym` 文件右键菜单：

**Windows (注册表)**
```registry
[HKEY_CLASSES_ROOT\.chym]
@="Chym.SourceFile"

[HKEY_CLASSES_ROOT\Chym.SourceFile\shell\run]
@="执⾏"
command = "chym.exe run \"%1\""

[HKEY_CLASSES_ROOT\Chym.SourceFile\shell\edit]
@="编辑"
command = "chymCode.exe \"%1\""
```

**Linux (.desktop)**
```ini
[Desktop Entry]
Exec=chym run %f
MimeType=application/x-chym;
Actions=edit;

[Desktop Action edit]
Exec=chymCode %f
```

### 与 chymSh 联动

| 特性 | chymSh 交互式 | 右键执行 |
|-----|--------------|---------|
| 即时编译 | 代码直接输入即时执行 | 双击或右键即时执行 |
| 无需构建 | 无需编译 | 无需编译 |
| 双环切换 | `/ring0` 自动检测级别 | `.ring0` 自动检测 |

## 构建目标

| 目标 | 输出 | 后端 | 用途 |
|-----|------|------|-----|
| `wasm32-mych` | .wasm | WASM | Web、沙箱、跨平台 |
| `x86_64-mych` | .mych | FASM | OS、驱动、高性能 |
| `hybrid` | .hybrid | WASM + FASM | 桌面、边缘计算、插件 |

## GMSSH 运维集成参考

chymTerm 以 GMSSH 作为运维能力的主要借鉴对象：

- **零侵入架构**: 纯 SSH 隧道，服务端什么都不用装
- **MCP 协议**: AI 通过 MCP 感知服务器实时状态
- **桌面级管理**: 类 Windows 图形化桌面
- **插件架构**: 进程隔离 + UDS 通信

## 许可

木兰宽松许可证 2.0 (MulanPSL v2)

---
Chym 语言开发团队 · 2026年5月1日
(FASM 自举 + 双环混合架构版本)
