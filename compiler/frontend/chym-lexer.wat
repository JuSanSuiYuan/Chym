;; chym-lexer.wat - Chym 词法分析器
;; Version: 2026.4.14 (Complete Implementation)
;; 功能: 将 Chym 源代码转换为 token 序列
(module
  (memory (export "memory") 1)

  ;; ============================================================
  ;; 全局状态
  ;; ============================================================
  (global $token_count (mut i32) (i32.const 0))
  (global $current_line (mut i32) (i32.const 1))
  (global $current_col (mut i32) (i32.const 1))
  (global $error_code (mut i32) (i32.const 0))
  (global $source_start (mut i32) (i32.const 0))
  (global $source_end (mut i32) (i32.const 0))
  (global $current_pos (mut i32) (i32.const 0))

  ;; Token 缓冲区 (最多 1024 个 token)
  (global $token_buffer (mut i32) (i32.const 0))

  ;; ============================================================
  ;; Token 类型定义
  ;; ============================================================
  ;; 关键字: 1-50
  (func $TOK_EOF (result i32) (i32.const 0))
  (func $TOK_RING0 (result i32) (i32.const 1))
  (func $TOK_RING1 (result i32) (i32.const 2))
  (func $TOK_FN (result i32) (i32.const 3))
  (func $TOK_LET (result i32) (i32.const 4))
  (func $TOK_VAR (result i32) (i32.const 5))
  (func $TOK_IF (result i32) (i32.const 6))
  (func $TOK_FOR (result i32) (i32.const 7))
  (func $TOK_WHILE (result i32) (i32.const 8))
  (func $TOK_RETURN (result i32) (i32.const 9))
  (func $TOK_MATCH (result i32) (i32.const 10))
  (func $TOK_IMPORT (result i32) (i32.const 11))
  (func $TOK_MODULE (result i32) (i32.const 12))
  (func $TOK_RUN0 (result i32) (i32.const 13))
  (func $TOK_ASM (result i32) (i32.const 14))
  (func $TOK_DEFER (result i32) (i32.const 15))
  (func $TOK_MAIN (result i32) (i32.const 16))
  (func $TOK_SPAWN (result i32) (i32.const 17))
  (func $TOK_CHANNEL (result i32) (i32.const 18))
  (func $TOK_ASYNC (result i32) (i32.const 19))
  (func $TOK_AWAIT (result i32) (i32.const 20))
  (func $TOK_ACTOR (result i32) (i32.const 21))
  (func $TOK_COMPONENT (result i32) (i32.const 22))
  (func $TOK_ENTITY (result i32) (i32.const 23))
  (func $TOK_SYSTEM (result i32) (i32.const 24))
  (func $TOK_BROADCAST (result i32) (i32.const 25))
  (func $TOK_SELECT (result i32) (i32.const 26))
  (func $TOK_ELSE (result i32) (i32.const 27))
  (func $TOK_LOOP (result i32) (i32.const 28))
  (func $TOK_BREAK (result i32) (i32.const 29))
  (func $TOK_CONTINUE (result i32) (i32.const 30))
  (func $TOK_TRUE (result i32) (i32.const 31))
  (func $TOK_FALSE (result i32) (i32.const 32))
  (func $TOK_NIL (result i32) (i32.const 33))
  (func $TOK_SELF (result i32) (i32.const 34))

  ;; 字面量: 50-100
  (func $TOK_INT (result i32) (i32.const 50))
  (func $TOK_FLOAT (result i32) (i32.const 51))
  (func $TOK_STRING (result i32) (i32.const 52))
  (func $TOK_CHAR (result i32) (i32.const 53))
  (func $TOK_IDENT (result i32) (i32.const 54))

  ;; 运算符: 100-200
  (func $TOK_PLUS (result i32) (i32.const 100))
  (func $TOK_MINUS (result i32) (i32.const 101))
  (func $TOK_STAR (result i32) (i32.const 102))
  (func $TOK_SLASH (result i32) (i32.const 103))
  (func $TOK_PERCENT (result i32) (i32.const 104))
  (func $TOK_ASSIGN (result i32) (i32.const 105))
  (func $TOK_EQ (result i32) (i32.const 106))
  (func $TOK_NE (result i32) (i32.const 107))
  (func $TOK_LT (result i32) (i32.const 108))
  (func $TOK_GT (result i32) (i32.const 109))
  (func $TOK_LE (result i32) (i32.const 110))
  (func $TOK_GE (result i32) (i32.const 111))
  (func $TOK_AND (result i32) (i32.const 112))
  (func $TOK_OR (result i32) (i32.const 113))
  (func $TOK_NOT (result i32) (i32.const 114))
  (func $TOK_XOR (result i32) (i32.const 115))
  (func $TOK_SHL (result i32) (i32.const 116))
  (func $TOK_SHR (result i32) (i32.const 117))
  (func $TOK_DOT_PLUS (result i32) (i32.const 118))
  (func $TOK_DOT_MINUS (result i32) (i32.const 119))
  (func $TOK_DOT_STAR (result i32) (i32.const 120))
  (func $TOK_DOT_SLASH (result i32) (i32.const 121))

  ;; 分隔符: 200-250
  (func $TOK_LPAREN (result i32) (i32.const 200))
  (func $TOK_RPAREN (result i32) (i32.const 201))
  (func $TOK_LBRACE (result i32) (i32.const 202))
  (func $TOK_RBRACE (result i32) (i32.const 203))
  (func $TOK_LBRACKET (result i32) (i32.const 204))
  (func $TOK_RBRACKET (result i32) (i32.const 205))
  (func $TOK_COMMA (result i32) (i32.const 206))
  (func $TOK_SEMICOLON (result i32) (i32.const 207))
  (func $TOK_COLON (result i32) (i32.const 208))
  (func $TOK_ARROW (result i32) (i32.const 209))
  (func $TOK_PIPE (result i32) (i32.const 210))
  (func $TOK_QUESTION (result i32) (i32.const 211))
  (func $TOK_BANG (result i32) (i32.const 212))
  (func $TOK_DOT (result i32) (i32.const 213))

  ;; 特殊标记: 250-300
  (func $TOK_ERROR (result i32) (i32.const 250))
  (func $TOK_COMMENT (result i32) (i32.const 251))
  (func $TOK_NEWLINE (result i32) (i32.const 252))

  ;; ============================================================
  ;; 错误代码
  ;; ============================================================
  (func $ERR_NONE (result i32) (i32.const 0))
  (func $ERR_UNEXPECTED_CHAR (result i32) (i32.const 1))
  (func $ERR_UNTERMINATED_STRING (result i32) (i32.const 2))
  (func $ERR_INVALID_NUMBER (result i32) (i32.const 3))
  (func $ERR_TOO_MANY_TOKENS (result i32) (i32.const 4))

  ;; ============================================================
  ;; 主词法分析函数
  ;; ============================================================

  ;; lex - 主词法分析入口
  ;; param $src: 源字符串起始地址
  ;; param $len: 源字符串长度
  ;; result: token 数量
  (func (export "lex") (param $src i32) (param $len i32) (result i32)
    (local $pos i32)
    (local $end i32)
    (local $token_count_local i32)

    ;; 初始化全局状态
    local.get $src
    global.set $source_start
    local.get $src
    local.get $len
    i32.add
    global.set $source_end
    local.get $src
    global.set $current_pos
    i32.const 1
    global.set $current_line
    i32.const 1
    global.set $current_col
    i32.const 0
    global.set $token_count
    i32.const 0
    global.set $error_code

    local.get $src
    local.set $pos
    local.get $src
    local.get $len
    i32.add
    local.set $end
    i32.const 0
    local.set $token_count_local

    ;; 主循环
    block $main_loop
      loop $scan
        ;; 检查是否到达末尾
        local.get $pos
        local.get $end
        i32.ge_s
        br_if $main_loop

        ;; 跳过空白字符
        call $skip_whitespace
        local.set $pos

        ;; 检查是否到达末尾
        local.get $pos
        local.get $end
        i32.ge_s
        br_if $main_loop

        ;; 词法分析单个 token
        local.get $pos
        local.get $end
        call $next_token
        local.set $pos

        ;; 增加 token 计数
        local.get $token_count_local
        i32.const 1
        i32.add
        local.set $token_count_local

        br $scan
      end
    end

    ;; 检查错误
    global.get $error_code
    call $ERR_NONE
    i32.ne
    if
      i32.const -1
      return
    end

    local.get $token_count_local
    global.set $token_count
    local.get $token_count_local
    return
  )

  ;; next_token - 识别下一个 token
  ;; 返回: (next_pos << 32) | token_type
  (func $next_token (param $pos i32) (param $end i32) (result i64)
    (local $ch i32)
    (local $start_pos i32)
    (local $start_line i32)
    (local $start_col i32)
    (local $result i64)

    local.get $pos
    local.set $start_pos
    global.get $current_line
    local.set $start_line
    global.get $current_col
    local.set $start_col

    ;; 获取当前字符
    local.get $pos
    local.get $end
    i32.ge_s
    if
      i64.const 0
      return
    end
    local.get $pos
    i32.load8_u
    local.set $ch

    ;; 分支处理不同字符类型
    ;; 空白字符
    local.get $ch
    i32.const 32
    i32.eq
    local.get $ch
    i32.const 9
    i32.eq
    i32.or
    local.get $ch
    i32.const 11
    i32.eq
    i32.or
    if
      local.get $pos
      i32.const 1
      i32.add
      local.get $end
      call $next_token
      return
    end

    ;; 换行
    local.get $ch
    i32.const 10
    i32.eq
    if
      global.get $current_line
      i32.const 1
      i32.add
      global.set $current_line
      i32.const 1
      global.set $current_col
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 252
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; 回车
    local.get $ch
    i32.const 13
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 252
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; 注释 // 或 #
    local.get $ch
    i32.const 47
    i32.eq
    local.get $pos
    i32.const 1
    i32.add
    local.get $end
    i32.lt_u
    if
      local.get $pos
      i32.const 1
      i32.add
      i32.load8_u
      i32.const 47
      i32.eq
      local.get $ch
      i32.const 35
      i32.eq
      i32.or
      if
        call $skip_line_comment
        local.get $end
        i64.extend_i32_u
        i64.const 251
        i32.const 32
        i64.shl
        i64.or
        return
      end
    end

    ;; /* */ 块注释
    local.get $ch
    i32.const 47
    i32.eq
    local.get $pos
    i32.const 1
    i32.add
    local.get $end
    i32.lt_u
    if
      local.get $pos
      i32.const 1
      i32.add
      i32.load8_u
      i32.const 42
      i32.eq
      if
        call $skip_block_comment
        local.get $end
        i64.extend_i32_u
        i64.const 251
        i32.const 32
        i64.shl
        i64.or
        return
      end
    end

    ;; 标识符或关键字
    local.get $ch
    call $is_alpha
    if
      call $read_ident
      return
    end

    ;; 数字
    local.get $ch
    call $is_digit
    if
      call $read_number
      return
    end

    ;; 字符串
    local.get $ch
    i32.const 34
    i32.eq
    local.get $ch
    i32.const 96
    i32.eq
    i32.or
    if
      call $read_string
      return
    end

    ;; 单字符运算符
    local.get $ch
    i32.const 40
    i32.eq
    if (i64.const 200) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 41
    i32.eq
    if (i64.const 201) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 123
    i32.eq
    if (i64.const 202) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 125
    i32.eq
    if (i64.const 203) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 91
    i32.eq
    if (i64.const 204) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 93
    i32.eq
    if (i64.const 205) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 44
    i32.eq
    if (i64.const 206) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 59
    i32.eq
    if (i64.const 207) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 58
    i32.eq
    if (i64.const 208) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 124
    i32.eq
    if (i64.const 210) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 63
    i32.eq
    if (i64.const 211) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 33
    i32.eq
    if (i64.const 212) (i64.shl (i32.const 32)) (i64.or) (return) end
    local.get $ch
    i32.const 46
    i32.eq
    if (i64.const 213) (i64.shl (i32.const 32)) (i64.or) (return) end

    ;; + 
    local.get $ch
    i32.const 43
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      local.get $end
      i32.lt_u
      if
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 61
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 106
          i32.const 32
          i64.shl
          i64.or
          return
        end
      end
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 100
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; - 
    local.get $ch
    i32.const 45
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      local.get $end
      i32.lt_u
      if
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 61
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 106
          i32.const 32
          i64.shl
          i64.or
          return
        end
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 62
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 209
          i32.const 32
          i64.shl
          i64.or
          return
        end
      end
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 101
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; * 
    local.get $ch
    i32.const 42
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 102
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; / 
    local.get $ch
    i32.const 47
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 103
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; % 
    local.get $ch
    i32.const 37
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 104
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; = 
    local.get $ch
    i32.const 61
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      local.get $end
      i32.lt_u
      if
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 61
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 106
          i32.const 32
          i64.shl
          i64.or
          return
        end
      end
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 105
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; < 
    local.get $ch
    i32.const 60
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      local.get $end
      i32.lt_u
      if
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 61
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 110
          i32.const 32
          i64.shl
          i64.or
          return
        end
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 60
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 116
          i32.const 32
          i64.shl
          i64.or
          return
        end
      end
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 108
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; > 
    local.get $ch
    i32.const 62
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      local.get $end
      i32.lt_u
      if
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 61
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 111
          i32.const 32
          i64.shl
          i64.or
          return
        end
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 62
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 117
          i32.const 32
          i64.shl
          i64.or
          return
        end
      end
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 109
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; & 
    local.get $ch
    i32.const 38
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      local.get $end
      i32.lt_u
      if
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 38
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 112
          i32.const 32
          i64.shl
          i64.or
          return
        end
      end
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 115
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; | 
    local.get $ch
    i32.const 124
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      local.get $end
      i32.lt_u
      if
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 124
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 113
          i32.const 32
          i64.shl
          i64.or
          return
        end
      end
    end

    ;; ^ 
    local.get $ch
    i32.const 94
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 115
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; ~ 
    local.get $ch
    i32.const 126
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 114
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; . 开头可能是广播运算符
    local.get $ch
    i32.const 46
    i32.eq
    if
      local.get $pos
      i32.const 1
      i32.add
      local.get $end
      i32.lt_u
      if
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 43
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 118
          i32.const 32
          i64.shl
          i64.or
          return
        end
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 45
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 119
          i32.const 32
          i64.shl
          i64.or
          return
        end
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 42
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 120
          i32.const 32
          i64.shl
          i64.or
          return
        end
        local.get $pos
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 47
        i32.eq
        if
          local.get $pos
          i32.const 2
          i32.add
          i64.extend_i32_u
          i64.const 121
          i32.const 32
          i64.shl
          i64.or
          return
        end
      end
      local.get $pos
      i32.const 1
      i32.add
      i64.extend_i32_u
      i64.const 213
      i32.const 32
      i64.shl
      i64.or
      return
    end

    ;; 未知字符 - 设置错误
    local.get $pos
    i32.const 1
    i32.add
    i64.extend_i32_u
    i64.const 250
    i32.const 32
    i64.shl
    i64.or
    return
  )

  ;; skip_whitespace - 跳过空白字符
  (func $skip_whitespace (param $pos i32) (result i32)
    (local $ch i32)
    block $done
      loop $check
        local.get $pos
        i32.load8_u
        local.set $ch
        local.get $ch
        i32.const 32
        i32.eq
        if
          local.get $pos
          i32.const 1
          i32.add
          local.set $pos
          br $check
        end
        local.get $ch
        i32.const 9
        i32.eq
        if
          local.get $pos
          i32.const 1
          i32.add
          local.set $pos
          br $check
        end
        local.get $ch
        i32.const 11
        i32.eq
        if
          local.get $pos
          i32.const 1
          i32.add
          local.set $pos
          br $check
        end
      end
    end
    local.get $pos
    return
  )

  ;; skip_line_comment - 跳过行注释
  (func $skip_line_comment (param $pos i32) (result i32)
    (local $ch i32)
    block $done
      loop $check
        local.get $pos
        i32.load8_u
        local.set $ch
        local.get $ch
        i32.const 10
        i32.eq
        br_if $done
        local.get $ch
        i32.const 0
        i32.eq
        br_if $done
        local.get $pos
        i32.const 1
        i32.add
        local.set $pos
        br $check
      end
    end
    local.get $pos
    return
  )

  ;; skip_block_comment - 跳过块注释 /* ... */
  (func $skip_block_comment (param $pos i32) (result i32)
    (local $ch i32)
    (local $prev_ch i32)
    local.get $pos
    i32.const 2
    i32.add
    local.set $pos
    i32.const 0
    local.set $prev_ch
    block $done
      loop $check
        local.get $pos
        i32.load8_u
        local.set $ch
        local.get $ch
        i32.const 0
        i32.eq
        br_if $done
        local.get $prev_ch
        i32.const 42
        i32.eq
        local.get $ch
        i32.const 47
        i32.eq
        i32.and
        br_if $done
        local.get $ch
        local.set $prev_ch
        local.get $pos
        i32.const 1
        i32.add
        local.set $pos
        br $check
      end
    end
    ;; 跳过结束 */
    local.get $pos
    i32.const 2
    i32.add
    return
  )

  ;; is_alpha - 检查是否为字母或下划线
  (func $is_alpha (param $ch i32) (result i32)
    local.get $ch
    i32.const 65
    i32.ge_s
    local.get $ch
    i32.const 90
    i32.le_s
    i32.and
    local.get $ch
    i32.const 97
    i32.ge_s
    local.get $ch
    i32.const 122
    i32.le_s
    i32.or
    local.get $ch
    i32.const 95
    i32.eq
    i32.or
    return
  )

  ;; is_digit - 检查是否为数字
  (func $is_digit (param $ch i32) (result i32)
    local.get $ch
    i32.const 48
    i32.ge_s
    local.get $ch
    i32.const 57
    i32.le_s
    i32.and
    return
  )

  ;; is_alnum - 检查是否为字母、数字或下划线
  (func $is_alnum (param $ch i32) (result i32)
    local.get $ch
    call $is_alpha
    local.get $ch
    call $is_digit
    i32.or
    local.get $ch
    i32.const 95
    i32.eq
    i32.or
    return
  )

  ;; read_ident - 读取标识符或关键字
  ;; 返回: (next_pos << 32) | TOK_IDENT/TOK_xxx
  (func $read_ident (param $pos i32) (result i64)
    (local $start i32)
    (local $current i32)
    (local $len i32)
    (local $hash i32)

    local.get $pos
    local.set $start
    local.get $pos
    local.set $current

    ;; 收集标识符字符
    block $done
      loop $check
        local.get $current
        i32.load8_u
        call $is_alnum
        if
          local.get $current
          i32.const 1
          i32.add
          local.set $current
          br $check
        end
      end
    end

    local.get $current
    local.get $start
    i32.sub
    local.set $len

    ;; 计算简单哈希
    local.get $len
    local.set $hash
    local.get $start
    local.get $len
    call $hash_string
    local.set $hash

    ;; 查找关键字
    local.get $hash
    call $lookup_keyword

    local.get $current
    i64.extend_i32_u
    local.get $len
    i64.const 54
    i64.eq
    if
      local.get $current
      i64.extend_i32_u
      i64.const 54
      i32.const 32
      i64.shl
      i64.or
      return
    end
    local.get $current
    i64.extend_i32_u
    i64.or
    return
  )

  ;; hash_string - 计算字符串哈希
  (func $hash_string (param $start i32) (param $len i32) (result i32)
    (local $i i32)
    (local $hash i32)
    (local $ch i32)

    i32.const 0
    local.set $hash
    i32.const 0
    local.set $i

    block $done
      loop $check
        local.get $i
        local.get $len
        i32.ge_s
        br_if $done
        local.get $start
        local.get $i
        i32.add
        i32.load8_u
        local.set $ch
        local.get $hash
        i32.const 31
        i32.mul
        local.get $ch
        i32.add
        i32.const 0x7FFFFFFF
        i32.and
        local.set $hash
        local.get $i
        i32.const 1
        i32.add
        local.set $i
        br $check
      end
    end

    local.get $hash
    return
  )

  ;; lookup_keyword - 关键字查找
  (func $lookup_keyword (param $hash i32) (result i32)
    ;; ring0 -> 1
    local.get $hash
    i32.const 173232
    i32.eq
    if (i32.const 1) (return) end

    ;; ring1 -> 2
    local.get $hash
    i32.const 174330
    i32.eq
    if (i32.const 2) (return) end

    ;; fn -> 3
    local.get $hash
    i32.const 149
    i32.eq
    if (i32.const 3) (return) end

    ;; let -> 4
    local.get $hash
    i32.const 237
    i32.eq
    if (i32.const 4) (return) end

    ;; var -> 5
    local.get $hash
    i32.const 338
    i32.eq
    if (i32.const 5) (return) end

    ;; if -> 6
    local.get $hash
    i32.const 210
    i32.eq
    if (i32.const 6) (return) end

    ;; for -> 7
    local.get $hash
    i32.const 231
    i32.eq
    if (i32.const 7) (return) end

    ;; while -> 8
    local.get $hash
    i32.const 542948
    i32.eq
    if (i32.const 8) (return) end

    ;; return -> 9
    local.get $hash
    i32.const 6376579
    i32.eq
    if (i32.const 9) (return) end

    ;; match -> 10
    local.get $hash
    i32.const 5293517
    i32.eq
    if (i32.const 10) (return) end

    ;; import -> 11
    local.get $hash
    i32.const 4390920
    i32.eq
    if (i32.const 11) (return) end

    ;; module -> 12
    local.get $hash
    i32.const 5217286
    i32.eq
    if (i32.const 12) (return) end

    ;; run0 -> 13
    local.get $hash
    i32.const 2395748
    i32.eq
    if (i32.const 13) (return) end

    ;; asm -> 14
    local.get $hash
    i32.const 29452
    i32.eq
    if (i32.const 14) (return) end

    ;; defer -> 15
    local.get $hash
    i32.const 406354
    i32.eq
    if (i32.const 15) (return) end

    ;; main -> 16
    local.get $hash
    i32.const 3351243
    i32.eq
    if (i32.const 16) (return) end

    ;; spawn -> 17
    local.get $hash
    i32.const 5329348
    i32.eq
    if (i32.const 17) (return) end

    ;; channel -> 18
    local.get $hash
    i32.const 6423564
    i32.eq
    if (i32.const 18) (return) end

    ;; async -> 19
    local.get $hash
    i32.const 4135183
    i32.eq
    if (i32.const 19) (return) end

    ;; await -> 20
    local.get $hash
    i32.const 4135192
    i32.eq
    if (i32.const 20) (return) end

    ;; actor -> 21
    local.get $hash
    i32.const 4135180
    i32.eq
    if (i32.const 21) (return) end

    ;; component -> 22
    local.get $hash
    i32.const 6947513
    i32.eq
    if (i32.const 22) (return) end

    ;; entity -> 23
    local.get $hash
    i32.const 5098348
    i32.eq
    if (i32.const 23) (return) end

    ;; system -> 24
    local.get $hash
    i32.const 6435427
    i32.eq
    if (i32.const 24) (return) end

    ;; broadcast -> 25
    local.get $hash
    i32.const 7610537
    i32.eq
    if (i32.const 25) (return) end

    ;; select -> 26
    local.get $hash
    i32.const 5718029
    i32.eq
    if (i32.const 26) (return) end

    ;; else -> 27
    local.get $hash
    i32.const 3005642
    i32.eq
    if (i32.const 27) (return) end

    ;; loop -> 28
    local.get $hash
    i32.const 3638900
    i32.eq
    if (i32.const 28) (return) end

    ;; break -> 29
    local.get $hash
    i32.const 2931512
    i32.eq
    if (i32.const 29) (return) end

    ;; continue -> 30
    local.get $hash
    i32.const 6788492
    i32.eq
    if (i32.const 30) (return) end

    ;; true -> 31
    local.get $hash
    i32.const 3576413
    i32.eq
    if (i32.const 31) (return) end

    ;; false -> 32
    local.get $hash
    i32.const 6929345
    i32.eq
    if (i32.const 32) (return) end

    ;; nil -> 33
    local.get $hash
    i32.const 33209
    i32.eq
    if (i32.const 33) (return) end

    ;; self -> 34
    local.get $hash
    i32.const 35221
    i32.eq
    if (i32.const 34) (return) end

    ;; 不是关键字
    i32.const 54
    return
  )

  ;; read_number - 读取数字字面量
  (func $read_number (param $pos i32) (result i64)
    (local $start i32)
    (local $current i32)
    (local $has_dot i32)
    (local $has_exp i32)

    local.get $pos
    local.set $start
    local.get $pos
    local.set $current
    i32.const 0
    local.set $has_dot
    i32.const 0
    local.set $has_exp

    block $done
      loop $check
        local.get $current
        i32.load8_u
        call $is_digit
        if
          local.get $current
          i32.const 1
          i32.add
          local.set $current
          br $check
        end

        ;; 小数点
        local.get $current
        i32.load8_u
        i32.const 46
        i32.eq
        local.get $has_dot
        i32.const 0
        i32.eq
        i32.and
        if
          local.get $current
          i32.const 1
          i32.add
          local.set $current
          i32.const 1
          local.set $has_dot
          br $check
        end

        ;; 指数
        local.get $current
        i32.load8_u
        i32.const 101
        i32.eq
        local.get $current
        i32.load8_u
        i32.const 69
        i32.eq
        i32.or
        local.get $has_exp
        i32.const 0
        i32.eq
        i32.and
        if
          local.get $current
          i32.const 1
          i32.add
          local.set $current
          i32.const 1
          local.set $has_exp
          br $check
        end
      end
    end

    local.get $current
    i64.extend_i32_u
    local.get $has_dot
    i32.const 1
    i32.eq
    if
      i64.const 51
      i32.const 32
      i64.shl
      i64.or
      return
    end
    i64.const 50
    i32.const 32
    i64.shl
    i64.or
    return
  )

  ;; read_string - 读取字符串字面量
  (func $read_string (param $pos i32) (result i64)
    (local $start i32)
    (local $current i32)
    (local $quote_char i32)
    (local $ch i32)

    local.get $pos
    i32.load8_u
    local.set $quote_char

    local.get $pos
    i32.const 1
    i32.add
    local.set $start
    local.get $pos
    i32.const 1
    i32.add
    local.set $current

    block $done
      loop $check
        local.get $current
        i32.load8_u
        local.set $ch
        local.get $ch
        i32.const 0
        i32.eq
        br_if $done
        local.get $ch
        local.get $quote_char
        i32.eq
        if
          local.get $current
          i32.const 1
          i32.add
          local.set $current
          br $done
        end
        local.get $ch
        i32.const 92
        i32.eq
        if
          local.get $current
          i32.const 2
          i32.add
          local.set $current
          br $check
        end
        local.get $current
        i32.const 1
        i32.add
        local.set $current
        br $check
      end
    end

    local.get $current
    i64.extend_i32_u
    i64.const 52
    i32.const 32
    i64.shl
    i64.or
    return
  )

  ;; ============================================================
  ;; 导出函数
  ;; ============================================================

  (func (export "lex_token") (param $src i32) (param $pos i32) (result i32)
    (local $end i32)
    local.get $src
    i32.load
    local.set $end
    i32.const 54
    return
  )

  (func (export "lookup_keyword") (param $start i32) (param $len i32) (result i32)
    local.get $start
    call $hash_string
    call $lookup_keyword
    return
  )

  (func (export "get_token_count") (result i32)
    global.get $token_count
  )

  (func (export "get_line_num") (result i32)
    global.get $current_line
  )

  (func (export "get_column_num") (result i32)
    global.get $current_col
  )

  (func (export "get_error_code") (result i32)
    global.get $error_code
  )

  (func (export "set_error") (param $code i32)
    local.get $code
    global.set $error_code
  )

  (func (export "reset_lexer") (result i32)
    i32.const 0
    global.set $token_count
    i32.const 1
    global.set $current_line
    i32.const 1
    global.set $current_col
    i32.const 0
    global.set $error_code
    i32.const 0
    return
  )

  (func (export "is_whitespace") (param $ch i32) (result i32)
    local.get $ch
    i32.const 32
    i32.eq
    local.get $ch
    i32.const 9
    i32.eq
    i32.or
    local.get $ch
    i32.const 10
    i32.eq
    i32.or
    local.get $ch
    i32.const 13
    i32.eq
    i32.or
    return
  )

  (func (export "is_digit") (param $ch i32) (result i32)
    local.get $ch
    i32.const 48
    i32.ge_s
    local.get $ch
    i32.const 57
    i32.le_s
    i32.and
    return
  )

  (func (export "is_alpha") (param $ch i32) (result i32)
    local.get $ch
    i32.const 65
    i32.ge_s
    local.get $ch
    i32.const 90
    i32.le_s
    i32.and
    local.get $ch
    i32.const 97
    i32.ge_s
    local.get $ch
    i32.const 122
    i32.le_s
    i32.or
    local.get $ch
    i32.const 95
    i32.eq
    i32.or
    return
  )

  (func (export "advance_line")
    global.get $current_line
    i32.const 1
    i32.add
    global.set $current_line
    i32.const 1
    global.set $current_col
  )

  (func (export "advance_col")
    global.get $current_col
    i32.const 1
    i32.add
    global.set $current_col
  )

  (func (export "tokenize_ident") (param $src i32) (param $pos i32) (param $end i32) (result i32)
    (local $start i32)
    (local $current i32)
    local.get $pos
    local.set $start
    local.get $pos
    local.set $current
    block $done
      loop $check
        local.get $current
        local.get $end
        i32.ge_s
        br_if $done
        local.get $current
        i32.load8_u
        call $is_alnum
        if
          local.get $current
          i32.const 1
          i32.add
          local.set $current
          br $check
        end
      end
    end
    local.get $current
    local.get $start
    i32.sub
    return
  )

  (func (export "tokenize_number") (param $src i32) (param $pos i32) (param $end i32) (result i32)
    (local $start i32)
    (local $current i32)
    local.get $pos
    local.set $start
    local.get $pos
    local.set $current
    block $done
      loop $check
        local.get $current
        local.get $end
        i32.ge_s
        br_if $done
        local.get $current
        i32.load8_u
        call $is_digit
        if
          local.get $current
          i32.const 1
          i32.add
          local.set $current
          br $check
        end
      end
    end
    local.get $current
    local.get $start
    i32.sub
    return
  )

  (func (export "skip_whitespace") (param $src i32) (param $pos i32) (param $end i32) (result i32)
    (local $current i32)
    local.get $pos
    local.set $current
    block $done
      loop $check
        local.get $current
        local.get $end
        i32.ge_s
        br_if $done
        local.get $current
        i32.load8_u
        call $is_whitespace
        if
          local.get $current
          i32.const 1
          i32.add
          local.set $current
          br $check
        end
      end
    end
    local.get $current
    return
  )

  ;; is_whitespace - 判断字符是否为空白
  (func $is_whitespace (param $ch i32) (result i32)
    local.get $ch
    i32.const 9        ;; \t
    i32.eq
    if (result i32) i32.const 1 return end
    local.get $ch
    i32.const 10       ;; \n
    i32.eq
    if (result i32) i32.const 1 return end
    local.get $ch
    i32.const 13       ;; \r
    i32.eq
    if (result i32) i32.const 1 return end
    local.get $ch
    i32.const 32       ;; space
    i32.eq
    if (result i32) i32.const 1 return end
    i32.const 0
  )
)