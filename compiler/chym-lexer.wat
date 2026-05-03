;; ════════════════════════════════════════════════════════════════
;; chym-lexer.wat - Chym 词法分析器 (WASM 前端)
;; ════════════════════════════════════════════════════════════════
;; 将 Chym 源代码转换为 token 序列
;; ════════════════════════════════════════════════════════════════

(module
  ;; ─── Token 类型常量 ──────────────────────────────────────────────
  (global $TOKEN_EOF     i32 (i32.const 0))
  (global $TOKEN_IDENT   i32 (i32.const 1))
  (global $TOKEN_INT     i32 (i32.const 2))
  (global $TOKEN_STRING  i32 (i32.const 3))
  (global $TOKEN_LPAREN  i32 (i32.const 4))
  (global $TOKEN_RPAREN  i32 (i32.const 5))
  (global $TOKEN_LBRACE  i32 (i32.const 6))
  (global $TOKEN_RBRACE  i32 (i32.const 7))
  (global $TOKEN_LBRACKET i32 (i32.const 8))
  (global $TOKEN_RBRACKET i32 (i32.const 9))
  (global $TOKEN_COLON   i32 (i32.const 10))
  (global $TOKEN_SEMI    i32 (i32.const 11))
  (global $TOKEN_COMMA   i32 (i32.const 12))
  (global $TOKEN_DOT     i32 (i32.const 13))
  (global $TOKEN_ASSIGN  i32 (i32.const 14))
  (global $TOKEN_EQ      i32 (i32.const 15))
  (global $TOKEN_NE      i32 (i32.const 16))
  (global $TOKEN_LT      i32 (i32.const 17))
  (global $TOKEN_LE      i32 (i32.const 18))
  (global $TOKEN_GT      i32 (i32.const 19))
  (global $TOKEN_GE      i32 (i32.const 20))
  (global $TOKEN_PLUS    i32 (i32.const 21))
  (global $TOKEN_MINUS   i32 (i32.const 22))
  (global $TOKEN_STAR    i32 (i32.const 23))
  (global $TOKEN_SLASH   i32 (i32.const 24))
  (global $TOKEN_PERCENT i32 (i32.const 25))
  (global $TOKEN_PIPE2   i32 (i32.const 26))
  (global $TOKEN_AND     i32 (i32.const 27))
  (global $TOKEN_BITAND  i32 (i32.const 28))
  (global $TOKEN_OR      i32 (i32.const 29))
  (global $TOKEN_NOT     i32 (i32.const 30))
  (global $TOKEN_TRY     i32 (i32.const 31))

  (global $TOKEN_RING0   i32 (i32.const 40))
  (global $TOKEN_RING1   i32 (i32.const 41))
  (global $TOKEN_FN      i32 (i32.const 42))
  (global $TOKEN_LET     i32 (i32.const 43))
  (global $TOKEN_VAR     i32 (i32.const 44))
  (global $TOKEN_IF      i32 (i32.const 45))
  (global $TOKEN_ELIF    i32 (i32.const 46))
  (global $TOKEN_ELSE    i32 (i32.const 47))
  (global $TOKEN_FOR     i32 (i32.const 48))
  (global $TOKEN_WHILE   i32 (i32.const 49))
  (global $TOKEN_LOOP    i32 (i32.const 50))
  (global $TOKEN_RETURN  i32 (i32.const 51))
  (global $TOKEN_MATCH   i32 (i32.const 52))
  (global $TOKEN_IMPORT  i32 (i32.const 53))
  (global $TOKEN_MODULE  i32 (i32.const 54))
  (global $TOKEN_RUN0    i32 (i32.const 55))
  (global $TOKEN_ASM     i32 (i32.const 56))
  (global $TOKEN_STRUCT  i32 (i32.const 57))
  (global $TOKEN_SOA     i32 (i32.const 58))
  (global $TOKEN_TRUE    i32 (i32.const 59))
  (global $TOKEN_FALSE   i32 (i32.const 60))
  (global $TOKEN_BREAK   i32 (i32.const 61))
  (global $TOKEN_OK      i32 (i32.const 62))
  (global $TOKEN_ERR     i32 (i32.const 63))
  (global $TOKEN_EXPORT  i32 (i32.const 64))
  (global $TOKEN_DEFER   i32 (i32.const 65))

  ;; ─── Token 存储 ──────────────────────────────────────────────────
  ;; 每个 token: [type(4), value_ptr(4), value_len(4), line(4)] = 16 bytes
  ;; 最多 10000 tokens
  (memory (export "memory") 4)
  (global $TOKEN_BASE  i32 (i32.const 8192))    ;; 8KB 起始地址
  (global $TOKEN_COUNT i32 (i32.const 0))
  
  ;; ─── 输入缓冲区 ─────────────────────────────────────────────────
  ;; 最大源代码: 1MB
  (global $SRC_BASE    i32 (i32.const 65536))   ;; 64KB 起始
  (global $SRC_LEN     i32 (i32.const 0))
  
  ;; ─── 当前位置 ───────────────────────────────────────────────────
  (global $LEX_POS     i32 (i32.const 0))
  (global $LEX_LINE    i32 (i32.const 1))
  (global $LEX_COL     i32 (i32.const 0))

  ;; ─── 错误状态 ───────────────────────────────────────────────────
  (global $LEX_ERROR_CODE i32 (i32.const 0))
  (global $LEX_ERROR_LINE i32 (i32.const 0))

  ;; ════════════════════════════════════════════════════════════════
  ;; 工具函数
  ;; ════════════════════════════════════════════════════════════════

  ;; 设置错误
  (func $set_error (param $code i32) (param $line i32)
    (global.set $LEX_ERROR_CODE (local.get $code))
    (global.set $LEX_ERROR_LINE (local.get $line)))

  ;; 获取错误代码
  (func $get_error_code (result i32)
    (global.get $LEX_ERROR_CODE))

  ;; 获取错误行号
  (func $get_error_line (result i32)
    (global.get $LEX_ERROR_LINE))

  ;; 判断空白字符
  (func $is_whitespace (param $ch i32) (result i32)
    (if (result i32)
      (i32.eq (local.get $ch) (i32.const 32))  ;; space
      (then (i32.const 1))
      (else
        (if (result i32)
          (i32.eq (local.get $ch) (i32.const 9))  ;; tab
          (then (i32.const 1))
          (else
            (if (result i32)
              (i32.eq (local.get $ch) (i32.const 13))  ;; CR
              (then (i32.const 1))
              (else (i32.const 0)))))))))

  ;; 判断数字
  (func $is_digit (param $ch i32) (result i32)
    (i32.and
      (i32.ge_s (local.get $ch) (i32.const 48))
      (i32.le_s (local.get $ch) (i32.const 57))))

  ;; 判断字母或下划线
  (func $is_alpha (param $ch i32) (result i32)
    (i32.or
      (i32.or
        (i32.and
          (i32.ge_s (local.get $ch) (i32.const 97))
          (i32.le_s (local.get $ch) (i32.const 122)))
        (i32.and
          (i32.ge_s (local.get $ch) (i32.const 65))
          (i32.le_s (local.get $ch) (i32.const 90))))
      (i32.eq (local.get $ch) (i32.const 95))))

  ;; 判断字母或数字
  (func $is_alnum (param $ch i32) (result i32)
    (i32.or
      (call $is_alpha (local.get $ch))
      (call $is_digit (local.get $ch))))

  ;; 读取源文件字节
  (func $src_byte (param $idx i32) (result i32)
    (i32.load8_u (i32.add (global.get $SRC_BASE) (local.get $idx))))

  ;; 存储 token
  (func $emit_token (param $type i32) (param $start i32) (param $len i32)
    (local $pos i32)
    (local $token_off i32)
    (local.set $pos (global.get $LEX_POS))
    (local.set $token_off
      (i32.add (global.get $TOKEN_BASE)
        (i32.mul (global.get $TOKEN_COUNT) (i32.const 16))))

    ;; type
    (i32.store (local.get $token_off) (local.get $type))
    ;; value_ptr (存储为相对于 SRC_BASE 的偏移)
    (i32.store (i32.add (local.get $token_off) (i32.const 4))
      (local.get $start))
    ;; value_len
    (i32.store (i32.add (local.get $token_off) (i32.const 8))
      (local.get $len))
    ;; line
    (i32.store (i32.add (local.get $token_off) (i32.const 12))
      (global.get $LEX_LINE))

    ;; TOKEN_COUNT++
    (global.set $TOKEN_COUNT
      (i32.add (global.get $TOKEN_COUNT) (i32.const 1))))

  ;; ════════════════════════════════════════════════════════════════
  ;; 关键字查找 (使用字符串匹配)
  ;; ════════════════════════════════════════════════════════════════
  (func $keyword_type (param $start i32) (param $len i32) (result i32)
    (local $i i32)
    (local $ch i32)
    (local $match i32)

    ;; 逐个字符比较
    ;; "fn" = 2 chars
    (if (i32.eq (local.get $len) (i32.const 2))
      (then
        ;; "fn"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 102))  ;; 'f'
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 110))  ;; 'n'
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_FN))))

        ;; "if"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 105))  ;; 'i'
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 102))  ;; 'f'
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_IF))))

        ;; "or"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 111))  ;; 'o'
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 114))  ;; 'r'
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_OK))))
      ))

    ;; 3 chars
    (if (i32.eq (local.get $len) (i32.const 3))
      (then
        ;; "for"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 102))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 111))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_FOR))))

        ;; "let"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 108))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 116))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_LET))))

        ;; "var"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 118))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 97))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_VAR))))

        ;; "asm"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 97))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 115))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 109))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_ASM))))

        ;; "try"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 116))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 121))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_TRY))))

        ;; "run"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 117))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 110))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_RUN0))))
      ))

    ;; 4 chars
    (if (i32.eq (local.get $len) (i32.const 4))
      (then
        ;; "ring" (ring0/ring1 会特殊处理)
        ;; "else"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 108))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 115))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_ELSE))))

        ;; "true"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 116))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 117))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_TRUE))))
      ))

    ;; 5 chars
    (if (i32.eq (local.get $len) (i32.const 5))
      (then
        ;; "while"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 119))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 104))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 105))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 108))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_WHILE))))

        ;; "false"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 102))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 97))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 108))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 115))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_FALSE))))

        ;; "break"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 98))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 97))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 107))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_BREAK))))
      ))

    ;; 6 chars
    (if (i32.eq (local.get $len) (i32.const 6))
      (then
        ;; "return"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 116))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 117))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 5))) (i32.const 110))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_RETURN))))

        ;; "import"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 105))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 109))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 112))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 111))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 5))) (i32.const 116))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_IMPORT))))

        ;; "module"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 109))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 111))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 100))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 117))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 108))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 5))) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_MODULE))))

        ;; "export"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 101))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 120))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 112))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 111))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 5))) (i32.const 116))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_EXPORT))))

        ;; "struct"
        (local.set $match (i32.const 1))
        (if (i32.ne (call $src_byte (local.get $start)) (i32.const 115))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 116))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 114))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 117))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 99))
          (then (local.set $match (i32.const 0))))
        (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 5))) (i32.const 116))
          (then (local.set $match (i32.const 0))))
        (if (local.get $match)
          (then (return (global.get $TOKEN_STRUCT))))
      ))

    ;; 未匹配到关键字，返回 IDENT
    (return (global.get $TOKEN_IDENT)))

  ;; ════════════════════════════════════════════════════════════════
  ;; 主词法分析循环
  ;; ════════════════════════════════════════════════════════════════
  (func $tokenize (param $src_off i32) (param $src_len i32) (result i32)
    (local $pos i32)
    (local $start i32)
    (local $ch i32)
    (local $next i32)

    ;; 初始化
    (global.set $SRC_BASE (local.get $src_off))
    (global.set $SRC_LEN (local.get $src_len))
    (global.set $LEX_POS (i32.const 0))
    (global.set $LEX_LINE (i32.const 1))
    (global.set $LEX_COL (i32.const 0))
    (global.set $TOKEN_COUNT (i32.const 0))
    (global.set $LEX_ERROR_CODE (i32.const 0))

    (local.set $pos (i32.const 0))

    (block $done
      (loop $lex_loop
        (if (i32.ge_u (local.get $pos) (global.get $SRC_LEN))
          (then (br $done)))

        (local.set $ch (call $src_byte (local.get $pos)))

        ;; ─── 跳过空白 ────────────────────────────────────────────
        (if (call $is_whitespace (local.get $ch))
          (then
            (if (i32.eq (local.get $ch) (i32.const 10))  ;; newline
              (then
                (global.set $LEX_LINE
                  (i32.add (global.get $LEX_LINE) (i32.const 1)))
                (global.set $LEX_COL (i32.const 0)))
              (else
                (global.set $LEX_COL
                  (i32.add (global.get $LEX_COL) (i32.const 1)))))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        ;; ─── 注释跳过 // ──────────────────────────────────────────
        (if (i32.eq (local.get $ch) (i32.const 47))  ;; '/'
          (then
            (if (i32.ge_u (i32.add (local.get $pos) (i32.const 1)) (global.get $SRC_LEN))
              (then (br $lex_loop))
              (else
                (local.set $next (call $src_byte (i32.add (local.get $pos) (i32.const 1))))
                (if (i32.eq (local.get $next) (i32.const 47))  ;; '/'
                  (then
                    ;; 跳过整行
                    (block $skip_line
                      (loop $skip
                        (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
                        (if (i32.ge_u (local.get $pos) (global.get $SRC_LEN))
                          (then (br $skip_line)))
                        (local.set $ch (call $src_byte (local.get $pos)))
                        (if (i32.eq (local.get $ch) (i32.const 10))
                          (then (br $skip_line)))
                        (br $skip)))
                    (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
                    (global.set $LEX_LINE
                      (i32.add (global.get $LEX_LINE) (i32.const 1)))
                    (global.set $LEX_COL (i32.const 0))
                    (br $lex_loop)))))))

        ;; ─── 单字符操作符 ────────────────────────────────────────
        (local.set $start (local.get $pos))

        (if (i32.eq (local.get $ch) (i32.const 40))  ;; '('
          (then
            (call $emit_token (global.get $TOKEN_LPAREN) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 41))  ;; ')'
          (then
            (call $emit_token (global.get $TOKEN_RPAREN) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 123))  ;; '{'
          (then
            (call $emit_token (global.get $TOKEN_LBRACE) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 125))  ;; '}'
          (then
            (call $emit_token (global.get $TOKEN_RBRACE) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 91))  ;; '['
          (then
            (call $emit_token (global.get $TOKEN_LBRACKET) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 93))  ;; ']'
          (then
            (call $emit_token (global.get $TOKEN_RBRACKET) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 44))  ;; ','
          (then
            (call $emit_token (global.get $TOKEN_COMMA) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 59))  ;; ';'
          (then
            (call $emit_token (global.get $TOKEN_SEMI) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 63))  ;; '?'
          (then
            (call $emit_token (global.get $TOKEN_TRY) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        ;; ─── 双字符操作符 ────────────────────────────────────────
        (if (i32.ge_u (i32.add (local.get $pos) (i32.const 1)) (global.get $SRC_LEN))
          (then)  ;; 到末尾了
          (else
            (local.set $next (call $src_byte (i32.add (local.get $pos) (i32.const 1))))

            (if (i32.and
                  (i32.eq (local.get $ch) (i32.const 61))   ;; '='
                  (i32.eq (local.get $next) (i32.const 61))) ;; '=='
              (then
                (call $emit_token (global.get $TOKEN_EQ) (local.get $start) (i32.const 2))
                (local.set $pos (i32.add (local.get $pos) (i32.const 2)))
                (br $lex_loop)))

            (if (i32.and
                  (i32.eq (local.get $ch) (i32.const 33))   ;; '!'
                  (i32.eq (local.get $next) (i32.const 61))) ;; '='
              (then
                (call $emit_token (global.get $TOKEN_NE) (local.get $start) (i32.const 2))
                (local.set $pos (i32.add (local.get $pos) (i32.const 2)))
                (br $lex_loop)))

            (if (i32.and
                  (i32.eq (local.get $ch) (i32.const 60))   ;; '<'
                  (i32.eq (local.get $next) (i32.const 61))) ;; '='
              (then
                (call $emit_token (global.get $TOKEN_LE) (local.get $start) (i32.const 2))
                (local.set $pos (i32.add (local.get $pos) (i32.const 2)))
                (br $lex_loop)))

            (if (i32.and
                  (i32.eq (local.get $ch) (i32.const 62))   ;; '>'
                  (i32.eq (local.get $next) (i32.const 61))) ;; '='
              (then
                (call $emit_token (global.get $TOKEN_GE) (local.get $start) (i32.const 2))
                (local.set $pos (i32.add (local.get $pos) (i32.const 2)))
                (br $lex_loop)))

            (if (i32.and
                  (i32.eq (local.get $ch) (i32.const 58))   ;; ':'
                  (i32.eq (local.get $next) (i32.const 58))) ;; ':'
              (then
                (call $emit_token (global.get $TOKEN_PIPE2) (local.get $start) (i32.const 2))
                (local.set $pos (i32.add (local.get $pos) (i32.const 2)))
                (br $lex_loop)))))

        ;; ─── 单字符 (继续) ────────────────────────────────────────
        (if (i32.eq (local.get $ch) (i32.const 58))  ;; ':'
          (then
            (call $emit_token (global.get $TOKEN_COLON) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 46))  ;; '.'
          (then
            (call $emit_token (global.get $TOKEN_DOT) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 61))  ;; '='
          (then
            (call $emit_token (global.get $TOKEN_ASSIGN) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 43))  ;; '+'
          (then
            (call $emit_token (global.get $TOKEN_PLUS) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 45))  ;; '-'
          (then
            (call $emit_token (global.get $TOKEN_MINUS) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 42))  ;; '*'
          (then
            (call $emit_token (global.get $TOKEN_STAR) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 47))  ;; '/'
          (then
            (call $emit_token (global.get $TOKEN_SLASH) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 37))  ;; '%'
          (then
            (call $emit_token (global.get $TOKEN_PERCENT) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 60))  ;; '<'
          (then
            (call $emit_token (global.get $TOKEN_LT) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 62))  ;; '>'
          (then
            (call $emit_token (global.get $TOKEN_GT) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 124))  ;; '|'
          (then
            (call $emit_token (global.get $TOKEN_OR) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 38))  ;; '&'
          (then
            (call $emit_token (global.get $TOKEN_BITAND) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        (if (i32.eq (local.get $ch) (i32.const 33))  ;; '!'
          (then
            (call $emit_token (global.get $TOKEN_NOT) (local.get $start) (i32.const 1))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        ;; ─── 数字 ────────────────────────────────────────────────
        (if (call $is_digit (local.get $ch))
          (then
            (local.set $start (local.get $pos))
            (block $num_end
              (loop $num_loop
                (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
                (if (i32.ge_u (local.get $pos) (global.get $SRC_LEN))
                  (then (br $num_end)))
                (local.set $ch (call $src_byte (local.get $pos)))
                (if (call $is_digit (local.get $ch))
                  (then (br $num_loop))
                  (else (br $num_end)))))
            (call $emit_token (global.get $TOKEN_INT) (local.get $start)
              (i32.sub (local.get $pos) (local.get $start)))
            (br $lex_loop)))

        ;; ─── 字符串 ──────────────────────────────────────────────
        (if (i32.eq (local.get $ch) (i32.const 34))  ;; '"'
          (then
            (local.set $start (i32.add (local.get $pos) (i32.const 1)))
            (block $str_end
              (loop $str_loop
                (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
                (if (i32.ge_u (local.get $pos) (global.get $SRC_LEN))
                  (then (br $str_end)))
                (local.set $ch (call $src_byte (local.get $pos)))
                (if (i32.eq (local.get $ch) (i32.const 34))  ;; '"'
                  (then (br $str_end)))
                (if (i32.eq (local.get $ch) (i32.const 92))  ;; '\'
                  (then
                    (local.set $pos (i32.add (local.get $pos) (i32.const 1)))))
                (br $str_loop)))
            (call $emit_token (global.get $TOKEN_STRING) (local.get $start)
              (i32.sub (local.get $pos) (i32.add (local.get $start) (i32.const 1))))
            (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
            (br $lex_loop)))

        ;; ─── 标识符/关键字 ────────────────────────────────────────
        (if (call $is_alpha (local.get $ch))
          (then
            (local.set $start (local.get $pos))
            (block $id_end
              (loop $id_loop
                (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
                (if (i32.ge_u (local.get $pos) (global.get $SRC_LEN))
                  (then (br $id_end)))
                (local.set $ch (call $src_byte (local.get $pos)))
                (if (call $is_alnum (local.get $ch))
                  (then (br $id_loop))
                  (else (br $id_end)))))
            (local $len i32)
            (local.set $len (i32.sub (local.get $pos) (local.get $start)))

            ;; 特殊处理 ring0/ring1
            (if (i32.eq (local.get $len) (i32.const 5))
              (then
                ;; "ring0"
                (local $m i32)
                (local.set $m (i32.const 1))
                (if (i32.ne (call $src_byte (local.get $start)) (i32.const 114))
                  (then (local.set $m (i32.const 0))))
                (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 1))) (i32.const 105))
                  (then (local.set $m (i32.const 0))))
                (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 2))) (i32.const 110))
                  (then (local.set $m (i32.const 0))))
                (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 3))) (i32.const 103))
                  (then (local.set $m (i32.const 0))))
                (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 48))
                  (then (local.set $m (i32.const 0))))
                (if (local.get $m)
                  (then
                    (call $emit_token (global.get $TOKEN_RING0) (local.get $start) (local.get $len))
                    (br $lex_loop)))

                ;; "ring1"
                (local.set $m (i32.const 1))
                (if (i32.ne (call $src_byte (i32.add (local.get $start) (i32.const 4))) (i32.const 49))
                  (then (local.set $m (i32.const 0))))
                (if (local.get $m)
                  (then
                    (call $emit_token (global.get $TOKEN_RING1) (local.get $start) (local.get $len))
                    (br $lex_loop)))))

            (local $kw_type i32)
            (local.set $kw_type (call $keyword_type (local.get $start) (local.get $len)))
            (call $emit_token (local.get $kw_type) (local.get $start) (local.get $len))
            (br $lex_loop)))

        ;; ─── 未知字符 ────────────────────────────────────────────
        (local.set $pos (i32.add (local.get $pos) (i32.const 1)))
        (br $lex_loop)))

    ;; 发出 EOF token
    (call $emit_token (global.get $TOKEN_EOF) (local.get $pos) (i32.const 0))

    (global.get $TOKEN_COUNT))

  ;; ════════════════════════════════════════════════════════════════
  ;; Token 访问接口
  ;; ════════════════════════════════════════════════════════════════
  (func $get_token_type (param $idx i32) (result i32)
    (i32.load
      (i32.add (global.get $TOKEN_BASE)
        (i32.mul (local.get $idx) (i32.const 16)))))

  (func $get_token_start (param $idx i32) (result i32)
    (i32.load
      (i32.add (global.get $TOKEN_BASE)
        (i32.mul (local.get $idx) (i32.const 16))
        (i32.const 4))))

  (func $get_token_len (param $idx i32) (result i32)
    (i32.load
      (i32.add (global.get $TOKEN_BASE)
        (i32.mul (local.get $idx) (i32.const 16))
        (i32.const 8))))

  (func $get_token_line (param $idx i32) (result i32)
    (i32.load
      (i32.add (global.get $TOKEN_BASE)
        (i32.mul (local.get $idx) (i32.const 16))
        (i32.const 12))))

  (func $get_token_count (result i32)
    (global.get $TOKEN_COUNT))

  (export "tokenize" (func $tokenize))
  (export "get_token_type" (func $get_token_type))
  (export "get_token_start" (func $get_token_start))
  (export "get_token_len" (func $get_token_len))
  (export "get_token_line" (func $get_token_line))
  (export "get_token_count" (func $get_token_count))
  (export "get_error_code" (func $get_error_code))
  (export "get_error_line" (func $get_error_line))
)
