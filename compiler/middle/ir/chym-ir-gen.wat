;; chym-ir-gen.wat - Chym AST 到 IR 转换器
;; Version: 2026.4.14
;; 功能: 将 AST 转换为 IR (SSA 形式)
(module
  (memory (export "memory") 1)

  ;; ============================================================
  ;; 全局状态
  ;; ============================================================
  (global $ir_func_count (mut i32) (i32.const 0))
  (global $ir_block_count (mut i32) (i32.const 0))
  (global $ir_inst_count (mut i32) (i32.const 0))
  (global $current_func (mut i32) (i32.const 0))
  (global $current_block (mut i32) (i32.const 0))
  (global $ir_error (mut i32) (i32.const 0))

  ;; ============================================================
  ;; IR 操作码 (与 chym-ir.wat 保持一致)
  ;; ============================================================
  (func $OP_ADD (result i32) (i32.const 1))
  (func $OP_SUB (result i32) (i32.const 2))
  (func $OP_MUL (result i32) (i32.const 3))
  (func $OP_DIV (result i32) (i32.const 4))
  (func $OP_EQ (result i32) (i32.const 13))
  (func $OP_NE (result i32) (i32.const 14))
  (func $OP_LT (result i32) (i32.const 15))
  (func $OP_LE (result i32) (i32.const 16))
  (func $OP_GT (result i32) (i32.const 17))
  (func $OP_GE (result i32) (i32.const 18))
  (func $OP_BR (result i32) (i32.const 19))
  (func $OP_BR_IF (result i32) (i32.const 20))
  (func $OP_RETURN (result i32) (i32.const 21))
  (func $OP_CALL (result i32) (i32.const 22))
  (func $OP_LOAD (result i32) (i32.const 25))
  (func $OP_STORE (result i32) (i32.const 26))
  (func $OP_ALLOC (result i32) (i32.const 27))
  (func $OP_I32CONST (result i32) (i32.const 100))
  (func $OP_I64CONST (result i32) (i32.const 101))
  (func $OP_F32CONST (result i32) (i32.const 102))
  (func $OP_F64CONST (result i32) (i32.const 103))
  (func $OP_LOCAL_GET (result i32) (i32.const 110))
  (func $OP_LOCAL_SET (result i32) (i32.const 111))
  (func $OP_LOCAL_TEE (result i32) (i32.const 112))

  ;; ============================================================
  ;; 类型码
  ;; ============================================================
  (func $TYPE_VOID (result i32) (i32.const 0))
  (func $TYPE_I32 (result i32) (i32.const 3))
  (func $TYPE_I64 (result i32) (i32.const 4))
  (func $TYPE_F32 (result i32) (i32.const 5))
  (func $TYPE_F64 (result i32) (i32.const 6))
  (func $TYPE_PTR (result i32) (i32.const 8))

  ;; ============================================================
  ;; AST 节点类型
  ;; ============================================================
  (func $NODE_MODULE (result i32) (i32.const 256))
  (func $NODE_FN_DEF (result i32) (i32.const 257))
  (func $NODE_LET (result i32) (i32.const 258))
  (func $NODE_VAR (result i32) (i32.const 259))
  (func $NODE_IF (result i32) (i32.const 260))
  (func $NODE_FOR (result i32) (i32.const 261))
  (func $NODE_RETURN (result i32) (i32.const 263))
  (func $NODE_CALL (result i32) (i32.const 265))
  (func $NODE_BINARY (result i32) (i32.const 266))
  (func $NODE_UNARY (result i32) (i32.const 267))
  (func $NODE_LITERAL (result i32) (i32.const 268))
  (func $NODE_IDENT (result i32) (i32.const 269))

  ;; ============================================================
  ;; 主转换函数
  ;; ============================================================

  ;; ast_to_ir - 将 AST 转换为 IR
  ;; param $ast: AST 根节点
  ;; result: IR 模块指针
  (func (export "ast_to_ir") (param $ast i32) (result i32)
    (local $ir_module i32)

    ;; 初始化 IR 状态
    call $init_ir

    ;; 创建 IR 模块
    i32.const 1024
    call $ir_alloc
    local.set $ir_module

    ;; 遍历 AST 转换
    local.get $ast
    call $convert_module

    local.get $ir_module
    return
  )

  ;; init_ir - 初始化 IR 状态
  (func $init_ir
    i32.const 0
    global.set $ir_func_count
    i32.const 0
    global.set $ir_block_count
    i32.const 0
    global.set $ir_inst_count
    i32.const 0
    global.set $current_func
    i32.const 0
    global.set $current_block
    i32.const 0
    global.set $ir_error
  )

  ;; convert_module - 转换模块节点
  (func $convert_module (param $ast i32)
    ;; 遍历子节点
    local.get $ast
    call $convert_children
  )

  ;; convert_children - 转换子节点
  (func $convert_children (param $ast i32)
    (local $child i32)
    (local $child_type i32)

    local.get $ast
    i32.load
    local.set $child

    block $done
      loop $check
        local.get $child
        i32.const 0
        i32.eq
        br_if $done

        local.get $child
        call $get_node_type
        local.set $child_type

        local.get $child_type
        call $NODE_FN_DEF
        i32.eq
        if
          local.get $child
          call $convert_function
        end

        local.get $child
        i32.const 4
        i32.add
        local.set $child

        br $check
      end
    end
  )

  ;; get_node_type - 获取节点类型
  (func $get_node_type (param $node i32) (result i32)
    local.get $node
    i32.load offset=0
    return
  )

  ;; convert_function - 转换函数定义
  (func $convert_function (param $ast i32)
    (local $func_id i32)
    (local $entry_block i32)

    ;; 分配函数 ID
    global.get $ir_func_count
    local.set $func_id
    global.get $ir_func_count
    i32.const 1
    i32.add
    global.set $ir_func_count

    ;; 设置当前函数
    local.get $func_id
    global.set $current_func

    ;; 创建入口块
    call $create_block
    local.set $entry_block

    ;; 设置为当前块
    local.get $entry_block
    global.set $current_block

    ;; 转换函数体
    local.get $ast
    call $convert_block
  )

  ;; convert_block - 转换代码块
  (func $convert_block (param $ast i32)
    (local $stmt i32)

    local.get $ast
    i32.load offset=4
    local.set $stmt

    block $done
      loop $check
        local.get $stmt
        i32.const 0
        i32.eq
        br_if $done

        local.get $stmt
        call $convert_statement

        local.get $stmt
        i32.const 4
        i32.add
        local.set $stmt

        br $check
      end
    end
  )

  ;; convert_statement - 转换语句
  (func $convert_statement (param $ast i32)
    (local $node_type i32)

    local.get $ast
    call $get_node_type
    local.set $node_type

    local.get $node_type
    call $NODE_LET
    i32.eq
    if
      local.get $ast
      call $convert_let
      return
    end

    local.get $node_type
    call $NODE_VAR
    i32.eq
    if
      local.get $ast
      call $convert_var
      return
    end

    local.get $node_type
    call $NODE_IF
    i32.eq
    if
      local.get $ast
      call $convert_if
      return
    end

    local.get $node_type
    call $NODE_RETURN
    i32.eq
    if
      local.get $ast
      call $convert_return
      return
    end

    local.get $node_type
    call $NODE_CALL
    i32.eq
    if
      local.get $ast
      call $convert_call
      return
    end

    local.get $node_type
    call $NODE_BINARY
    i32.eq
    if
      local.get $ast
      call $convert_binary
      return
    end
  )

  ;; convert_let - 转换 let 语句
  ;; let name = expr → local.set name, expr
  (func $convert_let (param $ast i32)
    (local $name i32)
    (local $value i32)
    (local $result i32)

    local.get $ast
    i32.load offset=4
    local.set $name

    local.get $ast
    i32.load offset=8
    local.set $value

    local.get $value
    call $convert_expr
    local.set $result

    local.get $name
    call $emit_local_set
  )

  ;; convert_var - 转换 var 语句
  (func $convert_var (param $ast i32)
    (local $name i32)

    local.get $ast
    i32.load offset=4
    local.set $name

    local.get $name
    call $emit_local_set
  )

  ;; convert_if - 转换 if 语句
  (func $convert_if (param $ast i32)
    (local $cond i32)
    (local $then_block i32)
    (local $else_block i32)
    (local $merge_block i32)
    (local $cond_result i32)

    ;; 转换条件
    local.get $ast
    i32.load offset=4
    local.set $cond

    local.get $cond
    call $convert_expr
    local.set $cond_result

    ;; 创建基本块
    call $create_block
    local.set $then_block

    call $create_block
    local.set $else_block

    call $create_block
    local.set $merge_block

    ;; 发出条件跳转
    local.get $cond_result
    local.get $then_block
    local.get $else_block
    call $emit_br_if

    ;; 转换 then 块
    local.get $then_block
    global.set $current_block

    local.get $ast
    i32.load offset=8
    call $convert_block

    ;; 跳过 else 块直接到 merge
    local.get $merge_block
    call $emit_br

    ;; 转换 else 块
    local.get $else_block
    global.set $current_block

    local.get $ast
    i32.load offset=12
    call $convert_block

    ;; merge 块
    local.get $merge_block
    global.set $current_block
  )

  ;; convert_return - 转换 return 语句
  (func $convert_return (param $ast i32)
    (local $value i32)
    (local $result i32)

    local.get $ast
    i32.load offset=4
    local.set $value

    local.get $value
    call $convert_expr
    local.set $result

    local.get $result
    call $emit_return
  )

  ;; convert_call - 转换函数调用
  (func $convert_call (param $ast i32)
    (local $func_name i32)
    (local $args i32)
    (local $result i32)

    local.get $ast
    i32.load offset=4
    local.set $func_name

    local.get $ast
    i32.load offset=8
    local.set $args

    local.get $func_name
    local.get $args
    call $emit_call
    local.set $result
  )

  ;; convert_binary - 转换二元表达式
  (func $convert_binary (param $ast i32)
    (local $op i32)
    (local $left i32)
    (local $right i32)
    (local $left_result i32)
    (local $right_result i32)
    (local $result i32)

    local.get $ast
    i32.load offset=4
    local.set $op

    local.get $ast
    i32.load offset=8
    local.set $left

    local.get $ast
    i32.load offset=12
    local.set $right

    local.get $left
    call $convert_expr
    local.set $left_result

    local.get $right
    call $convert_expr
    local.set $right_result

    local.get $op
    local.get $left_result
    local.get $right_result
    call $emit_binary
    local.set $result
  )

  ;; convert_expr - 转换表达式
  (func $convert_expr (param $ast i32) (result i32)
    (local $node_type i32)
    (local $result i32)

    local.get $ast
    i32.const 0
    i32.eq
    if
      i32.const 0
      return
    end

    local.get $ast
    call $get_node_type
    local.set $node_type

    local.get $node_type
    call $NODE_LITERAL
    i32.eq
    if
      local.get $ast
      call $convert_literal
      return
    end

    local.get $node_type
    call $NODE_IDENT
    i32.eq
    if
      local.get $ast
      call $convert_ident
      return
    end

    local.get $node_type
    call $NODE_CALL
    i32.eq
    if
      local.get $ast
      call $convert_call
      return
    end

    local.get $node_type
    call $NODE_BINARY
    i32.eq
    if
      local.get $ast
      call $convert_binary
      return
    end

    i32.const 0
    return
  )

  ;; convert_literal - 转换字面量
  (func $convert_literal (param $ast i32) (result i32)
    (local $value i32)
    (local $lit_type i32)

    local.get $ast
    i32.load offset=4
    local.set $value

    local.get $ast
    i32.load offset=8
    local.set $lit_type

    local.get $lit_type
    call $TYPE_I32
    i32.eq
    if
      local.get $value
      call $emit_i32_const
      return
    end

    i32.const 0
    return
  )

  ;; convert_ident - 转换标识符
  (func $convert_ident (param $ast i32) (result i32)
    (local $name i32)

    local.get $ast
    i32.load offset=4
    local.set $name

    local.get $name
    call $emit_local_get
  )

  ;; ============================================================
  ;; IR 发射函数
  ;; ============================================================

  ;; create_block - 创建基本块
  (func $create_block (result i32)
    (local $block_id i32)

    global.get $ir_block_count
    local.set $block_id
    global.get $ir_block_count
    i32.const 1
    i32.add
    global.set $ir_block_count

    local.get $block_id
    return
  )

  ;; emit_local_get - 发射 local.get
  (func $emit_local_get (param $idx i32) (result i32)
    (local $inst_id i32)

    global.get $ir_inst_count
    local.set $inst_id
    global.get $ir_inst_count
    i32.const 1
    i32.add
    global.set $ir_inst_count

    local.get $inst_id
    return
  )

  ;; emit_local_set - 发射 local.set
  (func $emit_local_set (param $idx i32) (result i32)
    (local $inst_id i32)

    global.get $ir_inst_count
    local.set $inst_id
    global.get $ir_inst_count
    i32.const 1
    i32.add
    global.set $ir_inst_count

    local.get $inst_id
    return
  )

  ;; emit_i32_const - 发射 i32 常量
  (func $emit_i32_const (param $value i32) (result i32)
    (local $inst_id i32)

    global.get $ir_inst_count
    local.set $inst_id
    global.get $ir_inst_count
    i32.const 1
    i32.add
    global.set $ir_inst_count

    local.get $inst_id
    return
  )

  ;; emit_binary - 发射二元运算
  (func $emit_binary (param $op i32) (param $left i32) (param $right i32) (result i32)
    (local $inst_id i32)

    global.get $ir_inst_count
    local.set $inst_id
    global.get $ir_inst_count
    i32.const 1
    i32.add
    global.set $ir_inst_count

    local.get $inst_id
    return
  )

  ;; emit_call - 发射函数调用
  (func $emit_call (param $func i32) (param $args i32) (result i32)
    (local $inst_id i32)

    global.get $ir_inst_count
    local.set $inst_id
    global.get $ir_inst_count
    i32.const 1
    i32.add
    global.set $ir_inst_count

    local.get $inst_id
    return
  )

  ;; emit_br - 发射无条件跳转
  (func $emit_br (param $target i32)
    global.get $ir_inst_count
    i32.const 1
    i32.add
    global.set $ir_inst_count
  )

  ;; emit_br_if - 发射条件跳转
  (func $emit_br_if (param $cond i32) (param $then i32) (param $else i32)
    global.get $ir_inst_count
    i32.const 1
    i32.add
    global.set $ir_inst_count
  )

  ;; emit_return - 发射返回
  (func $emit_return (param $value i32)
    global.get $ir_inst_count
    i32.const 1
    i32.add
    global.set $ir_inst_count
  )

  ;; ============================================================
  ;; 辅助函数
  ;; ============================================================

  ;; ir_alloc - IR 内存分配
  (func $ir_alloc (param $size i32) (result i32)
    (local $ptr i32)

    i32.const 65536
    i32.add
    local.set $ptr

    local.get $ptr
    return
  )

  ;; get_func_count - 获取函数数量
  (func (export "get_func_count") (result i32)
    global.get $ir_func_count
  )

  ;; get_block_count - 获取基本块数量
  (func (export "get_block_count") (result i32)
    global.get $ir_block_count
  )

  ;; get_inst_count - 获取指令数量
  (func (export "get_inst_count") (result i32)
    global.get $ir_inst_count
  )

  ;; reset_ir - 重置 IR 状态
  (func (export "reset_ir")
    call $init_ir
  )
)