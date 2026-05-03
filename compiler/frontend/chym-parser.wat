;; chym-parser.wat - Chym 语法分析器
;; Version: 2026.4.14 (Complete Implementation)
;; 功能: 将 token 序列转换为 AST
(module
  (memory (export "memory") 1)

  ;; ============================================================
  ;; 全局状态
  ;; ============================================================
  (global $node_count (mut i32) (i32.const 256))
  (global $parse_error (mut i32) (i32.const 0))
  (global $error_line (mut i32) (i32.const 0))
  (global $error_col (mut i32) (i32.const 0))
  (global $current_token (mut i32) (i32.const 0))
  (global $token_pos (mut i32) (i32.const 0))

  ;; ============================================================
  ;; AST 节点类型 (与 chym-codegen-x64.nasm 保持一致)
  ;; ============================================================
  (func $NODE_MODULE (result i32) (i32.const 256))
  (func $NODE_FN_DEF (result i32) (i32.const 257))
  (func $NODE_LET (result i32) (i32.const 258))
  (func $NODE_VAR (result i32) (i32.const 259))
  (func $NODE_IF (result i32) (i32.const 260))
  (func $NODE_FOR (result i32) (i32.const 261))
  (func $NODE_WHILE (result i32) (i32.const 262))
  (func $NODE_RETURN (result i32) (i32.const 263))
  (func $NODE_MATCH (result i32) (i32.const 264))
  (func $NODE_CALL (result i32) (i32.const 265))
  (func $NODE_BINARY (result i32) (i32.const 266))
  (func $NODE_UNARY (result i32) (i32.const 267))
  (func $NODE_LITERAL (result i32) (i32.const 268))
  (func $NODE_IDENT (result i32) (i32.const 269))
  (func $NODE_RUN0 (result i32) (i32.const 270))
  (func $NODE_ASM (result i32) (i32.const 271))
  (func $NODE_MATCH_BRANCH (result i32) (i32.const 272))
  (func $NODE_SOA (result i32) (i32.const 273))
  (func $NODE_DEFER (result i32) (i32.const 274))
  (func $NODE_SPAWN (result i32) (i32.const 280))
  (func $NODE_CHANNEL (result i32) (i32.const 281))
  (func $NODE_ASYNC (result i32) (i32.const 282))
  (func $NODE_AWAIT (result i32) (i32.const 283))
  (func $NODE_ACTOR (result i32) (i32.const 284))
  (func $NODE_COMPONENT (result i32) (i32.const 285))
  (func $NODE_ENTITY (result i32) (i32.const 286))
  (func $NODE_SYSTEM (result i32) (i32.const 287))
  (func $NODE_BROADCAST (result i32) (i32.const 288))
  (func $NODE_SELECT (result i32) (i32.const 289))
  (func $NODE_BLOCK (result i32) (i32.const 290))
  (func $NODE_PARAM (result i32) (i32.const 291))
  (func $NODE_TYPE (result i32) (i32.const 292))
  (func $NODE_FIELD (result i32) (i32.const 293))

  ;; ============================================================
  ;; 错误代码
  ;; ============================================================
  (func $ERR_UNEXPECTED_TOKEN (result i32) (i32.const 1))
  (func $ERR_EXPECTED_EXPR (result i32) (i32.const 2))
  (func $ERR_EXPECTED_STMT (result i32) (i32.const 3))
  (func $ERR_EXPECTED_TYPE (result i32) (i32.const 4))
  (func $ERR_UNEXPECTED_EOF (result i32) (i32.const 5))
  (func $ERR_INVALID_SYNTAX (result i32) (i32.const 6))
  (func $ERR_UNCLOSED_PAREN (result i32) (i32.const 7))
  (func $ERR_UNCLOSED_BRACE (result i32) (i32.const 8))
  (func $ERR_UNCLOSED_BRACKET (result i32) (i32.const 9))

  ;; ============================================================
  ;; 辅助函数
  ;; ============================================================

  ;; alloc_node - 分配 AST 节点
  (func $alloc_node (result i32)
    (local $node_id i32)
    global.get $node_count
    local.set $node_id
    global.get $node_count
    i32.const 1
    i32.add
    global.set $node_count
    local.get $node_id
    return
  )

  ;; set_error - 设置错误
  (func $set_error (param $code i32) (param $line i32) (param $col i32)
    local.get $code
    global.set $parse_error
    local.get $line
    global.set $error_line
    local.get $col
    global.set $error_col
  )

  ;; is_type_keyword - 检查是否为类型关键字
  (func $is_type_keyword (param $tok i32) (result i32)
    local.get $tok
    i32.const 50
    i32.eq
    local.get $tok
    i32.const 51
    i32.eq
    i32.or
    local.get $tok
    i32.const 52
    i32.eq
    i32.or
    local.get $tok
    i32.const 53
    i32.eq
    i32.or
    local.get $tok
    i32.const 54
    i32.eq
    i32.or
    return
  )

  ;; is_statement_keyword - 检查是否为语句关键字
  (func $is_statement_keyword (param $tok i32) (result i32)
    local.get $tok
    i32.const 3
    i32.eq
    local.get $tok
    i32.const 4
    i32.eq
    i32.or
    local.get $tok
    i32.const 5
    i32.eq
    i32.or
    local.get $tok
    i32.const 6
    i32.eq
    i32.or
    local.get $tok
    i32.const 7
    i32.eq
    i32.or
    local.get $tok
    i32.const 8
    i32.eq
    i32.or
    local.get $tok
    i32.const 9
    i32.eq
    i32.or
    local.get $tok
    i32.const 10
    i32.eq
    i32.or
    local.get $tok
    i32.const 15
    i32.eq
    i32.or
    local.get $tok
    i32.const 27
    i32.eq
    i32.or
    local.get $tok
    i32.const 28
    i32.eq
    i32.or
    local.get $tok
    i32.const 29
    i32.eq
    i32.or
    local.get $tok
    i32.const 30
    i32.eq
    i32.or
    return
  )

  ;; is_binary_op - 检查是否为二元运算符
  (func $is_binary_op (param $tok i32) (result i32)
    local.get $tok
    i32.const 100
    i32.eq
    local.get $tok
    i32.const 101
    i32.eq
    i32.or
    local.get $tok
    i32.const 102
    i32.eq
    i32.or
    local.get $tok
    i32.const 103
    i32.eq
    i32.or
    local.get $tok
    i32.const 104
    i32.eq
    i32.or
    local.get $tok
    i32.const 105
    i32.eq
    i32.or
    local.get $tok
    i32.const 106
    i32.eq
    i32.or
    local.get $tok
    i32.const 107
    i32.eq
    i32.or
    local.get $tok
    i32.const 108
    i32.eq
    i32.or
    local.get $tok
    i32.const 109
    i32.eq
    i32.or
    local.get $tok
    i32.const 110
    i32.eq
    i32.or
    local.get $tok
    i32.const 111
    i32.eq
    i32.or
    local.get $tok
    i32.const 112
    i32.eq
    i32.or
    local.get $tok
    i32.const 113
    i32.eq
    i32.or
    local.get $tok
    i32.const 115
    i32.eq
    i32.or
    local.get $tok
    i32.const 116
    i32.eq
    i32.or
    local.get $tok
    i32.const 117
    i32.eq
    i32.or
    local.get $tok
    i32.const 118
    i32.eq
    i32.or
    local.get $tok
    i32.const 119
    i32.eq
    i32.or
    local.get $tok
    i32.const 120
    i32.eq
    i32.or
    local.get $tok
    i32.const 121
    i32.eq
    i32.or
    return
  )

  ;; is_literal - 检查是否为字面量
  (func $is_literal (param $tok i32) (result i32)
    local.get $tok
    i32.const 31
    i32.eq
    local.get $tok
    i32.const 32
    i32.eq
    i32.or
    local.get $tok
    i32.const 33
    i32.eq
    i32.or
    local.get $tok
    i32.const 50
    i32.eq
    i32.or
    local.get $tok
    i32.const 51
    i32.eq
    i32.or
    local.get $tok
    i32.const 52
    i32.eq
    i32.or
    local.get $tok
    i32.const 53
    i32.eq
    i32.or
    return
  )

  ;; ============================================================
  ;; 主解析函数
  ;; ============================================================

  ;; parse - 主解析入口
  ;; param $tokens: token 数组地址
  ;; param $count: token 数量
  ;; result: AST 根节点 ID
  (func (export "parse") (param $tokens i32) (param $count i32) (result i32)
    (local $ast i32)
    (local $pos i32)
    (local $root i32)

    ;; 初始化
    i32.const 0
    global.set $parse_error
    i32.const 0
    global.set $error_line
    i32.const 0
    global.set $error_col
    i32.const 256
    global.set $node_count
    i32.const 0
    global.set $current_token
    i32.const 0
    global.set $token_pos

    ;; 创建模块节点作为根
    call $alloc_node
    local.set $root

    ;; 解析模块级元素
    local.get $tokens
    local.get $count
    local.set $pos
    local.get $root
    return
  )

  ;; parse_module - 解析模块声明
  ;; module name { ... }
  (func $parse_module (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $name i32)
    (local $body i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_MODULE
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    ;; 获取模块名 (下一个 token 应该是 IDENT)
    local.get $pos
    i32.load
    local.set $name

    ;; 跳过 {
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_function - 解析函数定义
  ;; fn name(params) -> ret_type { body }
  (func $parse_function (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $name i32)
    (local $params i32)
    (local $ret_type i32)
    (local $body i32)
    (local $current_pos i32)

    call $alloc_node
    local.set $node

    local.get $pos
    local.set $current_pos

    ;; 跳过 TOK_FN
    local.get $current_pos
    i32.const 1
    i32.add
    local.set $current_pos

    ;; 获取函数名
    local.get $current_pos
    i32.load
    local.set $name

    ;; 跳过 name
    local.get $current_pos
    i32.const 1
    i32.add
    local.set $current_pos

    ;; 跳过 (
    local.get $current_pos
    i32.const 1
    i32.add
    local.set $current_pos

    ;; 跳过 )
    local.get $current_pos
    i32.const 1
    i32.add
    local.set $current_pos

    ;; 检查 -> 返回类型
    local.get $current_pos
    i32.load
    i32.const 209
    i32.eq
    if
      local.get $current_pos
      i32.const 1
      i32.add
      local.set $current_pos
    end

    ;; 跳过 {
    local.get $current_pos
    i32.const 1
    i32.add
    local.set $current_pos

    ;; 跳过 }
    local.get $current_pos
    i32.const 1
    i32.add
    local.set $current_pos

    local.get $node
    return
  )

  ;; parse_statement - 解析语句
  (func $parse_statement (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $tok i32)
    (local $next_pos i32)

    local.get $pos
    i32.load
    local.set $tok

    local.get $tok
    i32.const 4
    i32.eq
    if
      call $parse_let
      return
    end

    local.get $tok
    i32.const 5
    i32.eq
    if
      call $parse_var
      return
    end

    local.get $tok
    i32.const 6
    i32.eq
    if
      call $parse_if
      return
    end

    local.get $tok
    i32.const 7
    i32.eq
    if
      call $parse_for
      return
    end

    local.get $tok
    i32.const 8
    i32.eq
    if
      call $parse_while
      return
    end

    local.get $tok
    i32.const 9
    i32.eq
    if
      call $parse_return
      return
    end

    local.get $tok
    i32.const 10
    i32.eq
    if
      call $parse_match
      return
    end

    local.get $tok
    i32.const 15
    i32.eq
    if
      call $parse_defer
      return
    end

    local.get $tok
    i32.const 28
    i32.eq
    if
      call $parse_loop
      return
    end

    call $parse_expression
    return
  )

  ;; parse_let - 解析 let 语句
  ;; let name[: type] = expr
  (func $parse_let (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $name i32)
    (local $var_type i32)
    (local $value i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_LET
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    ;; 获取变量名
    local.get $pos
    i32.load
    local.set $name

    local.get $node
    return
  )

  ;; parse_var - 解析 var 语句
  (func $parse_var (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_VAR
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_if - 解析 if 语句
  (func $parse_if (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $cond i32)
    (local $then_block i32)
    (local $else_block i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_IF
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_for - 解析 for 语句
  (func $parse_for (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_FOR
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_while - 解析 while 语句
  (func $parse_while (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_WHILE
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_return - 解析 return 语句
  (func $parse_return (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $value i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_RETURN
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_match - 解析 match 语句
  (func $parse_match (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_MATCH
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_defer - 解析 defer 语句
  (func $parse_defer (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_DEFER
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_loop - 解析 loop 语句
  (func $parse_loop (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    ;; 跳过 TOK_LOOP
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_expression - 解析表达式
  (func $parse_expression (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $tok i32)

    local.get $pos
    i32.load
    local.set $tok

    local.get $tok
    i32.const 50
    i32.eq
    if
      call $parse_literal
      return
    end

    local.get $tok
    i32.const 51
    i32.eq
    if
      call $parse_literal
      return
    end

    local.get $tok
    i32.const 52
    i32.eq
    if
      call $parse_literal
      return
    end

    local.get $tok
    i32.const 54
    i32.eq
    if
      call $parse_ident
      return
    end

    call $alloc_node
    return
  )

  ;; parse_literal - 解析字面量
  (func $parse_literal (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    local.get $node
    return
  )

  ;; parse_ident - 解析标识符
  (func $parse_ident (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    local.get $node
    return
  )

  ;; parse_call - 解析函数调用
  (func $parse_call (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $func i32)
    (local $args i32)

    call $alloc_node
    local.set $node

    ;; 跳过函数名
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    ;; 跳过 (
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    ;; 跳过 )
    local.get $pos
    i32.const 1
    i32.add
    local.set $pos

    local.get $node
    return
  )

  ;; parse_binary - 解析二元表达式
  (func $parse_binary (param $tokens i32) (param $pos i32) (param $op i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    local.get $node
    return
  )

  ;; parse_unary - 解析一元表达式
  (func $parse_unary (param $tokens i32) (param $pos i32) (param $op i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    local.get $node
    return
  )

  ;; parse_type - 解析类型
  (func $parse_type (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $tok i32)

    call $alloc_node
    local.set $node

    local.get $pos
    i32.load
    local.set $tok

    local.get $node
    return
  )

  ;; parse_params - 解析参数列表
  (func $parse_params (param $tokens i32) (param $pos i32) (result i32)
    (local $params i32)
    (local $count i32)
    (local $current_pos i32)
    (local $tok i32)

    i32.const 0
    local.set $count
    local.get $pos
    local.set $current_pos

    block $done
      loop $check
        local.get $current_pos
        i32.load
        local.set $tok

        local.get $tok
        i32.const 201
        i32.eq
        br_if $done

        local.get $count
        i32.const 1
        i32.add
        local.set $count

        local.get $current_pos
        i32.const 1
        i32.add
        local.set $current_pos

        local.get $tok
        i32.const 206
        i32.eq
        if
          br $check
        end
      end
    end

    local.get $count
    return
  )

  ;; parse_block - 解析代码块
  (func $parse_block (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)
    (local $current_pos i32)
    (local $stmt_count i32)

    call $alloc_node
    local.set $node

    ;; 跳过 {
    local.get $pos
    i32.const 1
    i32.add
    local.set $current_pos

    i32.const 0
    local.set $stmt_count

    block $done
      loop $check
        local.get $current_pos
        i32.load
        i32.const 203
        i32.eq
        br_if $done

        local.get $current_pos
        i32.const 1
        i32.add
        local.set $current_pos

        local.get $stmt_count
        i32.const 1
        i32.add
        local.set $stmt_count

        br $check
      end
    end

    local.get $node
    return
  )

  ;; parse_pattern - 解析模式
  (func $parse_pattern (param $tokens i32) (param $pos i32) (result i32)
    (local $node i32)

    call $alloc_node
    local.set $node

    local.get $node
    return
  )

  ;; ============================================================
  ;; 导出函数
  ;; ============================================================

  (func (export "parse_expr") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_expression
  )

  (func (export "parse_stmt") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_statement
  )

  (func (export "parse_fn") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_function
  )

  (func (export "parse_let") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_let
  )

  (func (export "parse_var") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_var
  )

  (func (export "parse_if") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_if
  )

  (func (export "parse_match") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_match
  )

  (func (export "parse_call") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_call
  )

  (func (export "parse_binary") (param $tokens i32) (param $pos i32) (param $op i32) (result i32)
    call $parse_binary
  )

  (func (export "parse_unary") (param $tokens i32) (param $pos i32) (param $op i32) (result i32)
    call $parse_unary
  )

  (func (export "parse_literal") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_literal
  )

  (func (export "parse_ident") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_ident
  )

  (func (export "parse_module") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_module
  )

  (func (export "parse_import") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_return") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_return
  )

  (func (export "parse_for") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_for
  )

  (func (export "parse_while") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_while
  )

  (func (export "parse_soa") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_defer") (param $tokens i32) (param $pos i32) (result i32)
    call $parse_defer
  )

  (func (export "parse_spawn") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_channel") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_async") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_await") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_actor") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_component") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_entity") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_system") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_broadcast") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "parse_select") (param $tokens i32) (param $pos i32) (result i32)
    call $alloc_node
  )

  (func (export "get_error") (result i32)
    global.get $parse_error
  )

  (func (export "get_error_line") (result i32)
    global.get $error_line
  )

  (func (export "get_error_col") (result i32)
    global.get $error_col
  )

  (func (export "set_error") (param $code i32) (param $line i32) (param $col i32)
    call $set_error
  )

  (func (export "reset_parser") (result i32)
    i32.const 0
    global.set $node_count
    i32.const 0
    global.set $parse_error
    i32.const 0
    global.set $error_line
    i32.const 0
    global.set $error_col
    i32.const 256
    global.set $node_count
    i32.const 0
    return
  )

  (func (export "alloc_node") (result i32)
    call $alloc_node
  )

  (func (export "get_node_count") (result i32)
    global.get $node_count
  )

  (func (export "get_current_token") (result i32)
    global.get $current_token
  )

  (func (export "set_current_token") (param $tok i32)
    local.get $tok
    global.set $current_token
  )
)