;; ════════════════════════════════════════════════════════════════
;; chym-parser.wat - Chym 语法分析器 (WASM 前端)
;; ════════════════════════════════════════════════════════════════
;; 将 Token 序列转换为 AST 节点
;; ════════════════════════════════════════════════════════════════

(module
  ;; ─── Token 类型 (与 lexer 一致) ────────────────────────────────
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

  ;; ─── AST 节点类型 ──────────────────────────────────────────────
  (global $NODE_MODULE     i32 (i32.const 256))
  (global $NODE_FN_DEF     i32 (i32.const 257))
  (global $NODE_LET        i32 (i32.const 258))
  (global $NODE_VAR        i32 (i32.const 259))
  (global $NODE_IF         i32 (i32.const 260))
  (global $NODE_FOR        i32 (i32.const 261))
  (global $NODE_WHILE      i32 (i32.const 262))
  (global $NODE_RETURN     i32 (i32.const 263))
  (global $NODE_MATCH      i32 (i32.const 264))
  (global $NODE_CALL       i32 (i32.const 265))
  (global $NODE_BINARY     i32 (i32.const 266))
  (global $NODE_LITERAL    i32 (i32.const 268))
  (global $NODE_IDENT      i32 (i32.const 269))
  (global $NODE_RUN0       i32 (i32.const 270))
  (global $NODE_ASM        i32 (i32.const 271))
  (global $NODE_STRUCT     i32 (i32.const 275))
  (global $NODE_SOA        i32 (i32.const 273))
  (global $NODE_ASSIGN     i32 (i32.const 290))
  (global $NODE_FIELD_ASSIGN i32 (i32.const 291))
  (global $NODE_STRUCT_INST i32 (i32.const 292))

  ;; ─── Token 存储接口 (来自 lexer) ──────────────────────────────
  (import "lexer" "get_token_type"   (func $get_tok_type (param i32) (result i32)))
  (import "lexer" "get_token_start"  (func $get_tok_start (param i32) (result i32)))
  (import "lexer" "get_token_len"    (func $get_tok_len (param i32) (result i32)))
  (import "lexer" "get_token_line"   (func $get_tok_line (param i32) (result i32)))
  (import "lexer" "get_token_count"  (func $get_tok_count (result i32)))
  (import "lexer" "get_error_code"   (func $get_lex_err_code (result i32)))
  (import "lexer" "get_error_line"   (func $get_lex_err_line (result i32)))
  (import "lexer" "memory"           (memory 4))

  ;; ─── AST 节点存储 ──────────────────────────────────────────────
  ;; 每个节点: [type(4), child1(4), child2(4), child3(4), line(4)] = 20 bytes
  ;; 最多 20000 节点
  (global $AST_BASE    i32 (i32.const 262144))  ;; 256KB 起始
  (global $AST_COUNT   i32 (i32.const 0))

  ;; ─── 解析器状态 ────────────────────────────────────────────────
  (global $PARSER_POS   i32 (i32.const 0))
  (global $ERROR_CODE   i32 (i32.const 0))
  (global $ERROR_LINE   i32 (i32.const 0))

  ;; ─── 工具函数 ──────────────────────────────────────────────────
  (func $peek_type (result i32)
    (call $get_tok_type (global.get $PARSER_POS)))

  (func $peek_val (result i32)
    (call $get_tok_type (global.get $PARSER_POS)))

  (func $advance (result i32)
    (local $pos i32)
    (local.set $pos (global.get $PARSER_POS))
    (global.set $PARSER_POS
      (i32.add (global.get $PARSER_POS) (i32.const 1)))
    (local.get $pos))

  (func $expect (param $expected i32) (result i32)
    (local $tok_type i32)
    (local $pos i32)
    (local.set $pos (global.get $PARSER_POS))
    (local.set $tok_type (call $peek_type))
    (if (i32.eq (local.get $tok_type) (local.get $expected))
      (then (return (call $advance))))
    ;; 错误: token 不匹配
    (global.set $ERROR_CODE (i32.const 100))
    (global.set $ERROR_LINE (call $get_tok_line (global.get $PARSER_POS)))
    (i32.const -1))

  ;; ─── 分配 AST 节点 ─────────────────────────────────────────────
  (func $alloc_node (param $type i32)
                    (param $c1 i32)
                    (param $c2 i32)
                    (param $c3 i32)
                    (result i32)
    (local $idx i32)
    (local $off i32)
    (local $line i32)

    (local.set $idx (global.get $AST_COUNT))
    (global.set $AST_COUNT
      (i32.add (global.get $AST_COUNT) (i32.const 1)))

    (local.set $off
      (i32.add (global.get $AST_BASE)
        (i32.mul (local.get $idx) (i32.const 20))))

    (local.set $line
      (call $get_tok_line (global.get $PARSER_POS)))

    ;; 写入节点
    (i32.store (local.get $off) (local.get $type))
    (i32.store (i32.add (local.get $off) (i32.const 4)) (local.get $c1))
    (i32.store (i32.add (local.get $off) (i32.const 8)) (local.get $c2))
    (i32.store (i32.add (local.get $off) (i32.const 12)) (local.get $c3))
    (i32.store (i32.add (local.get $off) (i32.const 16)) (local.get $line))

    (local.get $idx))

  ;; ─── 表达式解析 ────────────────────────────────────────────────
  ;; 运算符优先级: 或(||) < 与(&&) < 相等(==,!=) < 比较(<,>) < 加减 < 乘除 < 一元
  (func $parse_expr (result i32)
    (call $parse_or))

  (func $parse_or (result i32)
    (local $left i32)
    (local.set $left (call $parse_and))
    (block $or_done
      (loop $or_loop
        (if (i32.or
              (i32.eq (call $peek_type) (global.get $TOKEN_OR))
              (i32.eq (call $peek_type) (global.get $TOKEN_PIPE2)))
          (then
            (call $advance)
            (local.set $left
              (call $alloc_node (global.get $NODE_BINARY)
                (local.get $left)
                (call $parse_and)
                (i32.const 1)  ;; || operator
                ))
            (br $or_loop))
          (else (br $or_done)))))
    (local.get $left))

  (func $parse_and (result i32)
    (local $left i32)
    (local.set $left (call $parse_eq))
    (block $and_done
      (loop $and_loop
        (if (i32.eq (call $peek_type) (global.get $TOKEN_AND))
          (then
            (call $advance)
            (local.set $left
              (call $alloc_node (global.get $NODE_BINARY)
                (local.get $left)
                (call $parse_eq)
                (i32.const 2)  ;; && operator
                ))
            (br $and_loop))
          (else (br $and_done)))))
    (local.get $left))

  (func $parse_eq (result i32)
    (local $left i32)
    (local $op i32)
    (local.set $left (call $parse_cmp))
    (block $eq_done
      (loop $eq_loop
        (local.set $op (i32.const 0))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_EQ))
          (then (local.set $op (i32.const 3))))  ;; ==
        (if (i32.eq (call $peek_type) (global.get $TOKEN_NE))
          (then (local.set $op (i32.const 4))))  ;; !=
        (if (local.get $op)
          (then
            (call $advance)
            (local.set $left
              (call $alloc_node (global.get $NODE_BINARY)
                (local.get $left)
                (call $parse_cmp)
                (local.get $op)))
            (br $eq_loop))
          (else (br $eq_done)))))
    (local.get $left))

  (func $parse_cmp (result i32)
    (local $left i32)
    (local $op i32)
    (local.set $left (call $parse_add))
    (block $cmp_done
      (loop $cmp_loop
        (local.set $op (i32.const 0))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_LT))
          (then (local.set $op (i32.const 5))))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_LE))
          (then (local.set $op (i32.const 6))))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_GT))
          (then (local.set $op (i32.const 7))))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_GE))
          (then (local.set $op (i32.const 8))))
        (if (local.get $op)
          (then
            (call $advance)
            (local.set $left
              (call $alloc_node (global.get $NODE_BINARY)
                (local.get $left)
                (call $parse_add)
                (local.get $op)))
            (br $cmp_loop))
          (else (br $cmp_done)))))
    (local.get $left))

  (func $parse_add (result i32)
    (local $left i32)
    (local $op i32)
    (local.set $left (call $parse_mul))
    (block $add_done
      (loop $add_loop
        (local.set $op (i32.const 0))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_PLUS))
          (then (local.set $op (i32.const 1))))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_MINUS))
          (then (local.set $op (i32.const 2))))
        (if (local.get $op)
          (then
            (call $advance)
            (local.set $left
              (call $alloc_node (global.get $NODE_BINARY)
                (local.get $left)
                (call $parse_mul)
                (local.get $op)))
            (br $add_loop))
          (else (br $add_done)))))
    (local.get $left))

  (func $parse_mul (result i32)
    (local $left i32)
    (local $op i32)
    (local.set $left (call $parse_unary))
    (block $mul_done
      (loop $mul_loop
        (local.set $op (i32.const 0))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_STAR))
          (then (local.set $op (i32.const 3))))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_SLASH))
          (then (local.set $op (i32.const 4))))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_PERCENT))
          (then (local.set $op (i32.const 5))))
        (if (local.get $op)
          (then
            (call $advance)
            (local.set $left
              (call $alloc_node (global.get $NODE_BINARY)
                (local.get $left)
                (call $parse_unary)
                (local.get $op)))
            (br $mul_loop))
          (else (br $mul_done)))))
    (local.get $left))

  (func $parse_unary (result i32)
    (if (i32.eq (call $peek_type) (global.get $TOKEN_MINUS))
      (then
        (call $advance)
        (return (call $alloc_node (global.get $NODE_BINARY)
          (call $alloc_node (global.get $NODE_LITERAL)
            (i32.const 0) (i32.const 0) (i32.const 0))
          (call $parse_unary)
          (i32.const 2))))  ;; 0 - x
    )
    (if (i32.eq (call $peek_type) (global.get $TOKEN_NOT))
      (then
        (call $advance)
        (return (call $alloc_node (global.get $NODE_BINARY)
          (call $parse_unary)
          (i32.const 1)  ;; true
          (i32.const 4))))  ;; not = xor with true
    )
    (call $parse_primary))

  (func $parse_primary (result i32)
    (local $tok_type i32)
    (local $tok_pos i32)
    (local $tok_start i32)
    (local $tok_len i32)

    (local.set $tok_type (call $peek_type))

    ;; 整数
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_INT))
      (then
        (local.set $tok_pos (call $advance))
        (local.set $tok_start (call $get_tok_start (local.get $tok_pos)))
        (local.set $tok_len (call $get_tok_len (local.get $tok_pos)))
        (return (call $alloc_node (global.get $NODE_LITERAL)
          (i32.add (local.get $tok_start) (i32.const 65536))
          (local.get $tok_len)
          (i32.const 2))))  ;; type=INT
    )

    ;; 字符串
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_STRING))
      (then
        (local.set $tok_pos (call $advance))
        (local.set $tok_start (call $get_tok_start (local.get $tok_pos)))
        (local.set $tok_len (call $get_tok_len (local.get $tok_pos)))
        (return (call $alloc_node (global.get $NODE_LITERAL)
          (i32.add (local.get $tok_start) (i32.const 65536))
          (local.get $tok_len)
          (i32.const 3))))  ;; type=STRING
    )

    ;; 标识符
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_IDENT))
      (then
        (local.set $tok_pos (call $advance))
        (local.set $tok_start (call $get_tok_start (local.get $tok_pos)))
        (local.set $tok_len (call $get_tok_len (local.get $tok_pos)))

        ;; 检查是否为函数调用
        (if (i32.eq (call $peek_type) (global.get $TOKEN_LPAREN))
          (then
            (call $advance)  ;; consume '('
            (local $arg_count i32)
            (local.set $arg_count (i32.const 0))
            (block $args_done
              (loop $args_loop
                (if (i32.eq (call $peek_type) (global.get $TOKEN_RPAREN))
                  (then (br $args_done)))
                (call $parse_expr)
                (local.set $arg_count
                  (i32.add (local.get $arg_count) (i32.const 1)))
                (if (i32.eq (call $peek_type) (global.get $TOKEN_COMMA))
                  (then (call $advance)))
                (br $args_loop)))
            (call $expect (global.get $TOKEN_RPAREN))
            (return (call $alloc_node (global.get $NODE_CALL)
              (i32.add (local.get $tok_start) (i32.const 65536))
              (local.get $tok_len)
              (local.get $arg_count))))
        )

        ;; 检查是否为字段访问
        (if (i32.eq (call $peek_type) (global.get $TOKEN_DOT))
          (then
            (call $advance)
            (local $field_pos i32)
            (local.set $field_pos (call $advance))
            (local $field_start i32)
            (local.set $field_start (call $get_tok_start (local.get $field_pos)))
            (return (call $alloc_node (global.get $NODE_IDENT)
              (i32.add (local.get $tok_start) (i32.const 65536))
              (i32.add (local.get $field_start) (i32.const 65536))
              (i32.const 0))))
        )

        ;; 检查是否为 true/false
        (local $ch i32)
        (local.set $ch (i32.load8_u (i32.add (local.get $tok_start) (i32.const 65536))))
        (if (i32.eq (local.get $ch) (i32.const 116))  ;; 't'
          (then
            (if (i32.eq (local.get $tok_len) (i32.const 4))
              (then
                ;; "true"
                (return (call $alloc_node (global.get $NODE_LITERAL)
                  (i32.const 1) (i32.const 0) (i32.const 7)))))))
        (if (i32.eq (local.get $ch) (i32.const 102))  ;; 'f'
          (then
            (if (i32.eq (local.get $tok_len) (i32.const 5))
              (then
                ;; "false"
                (return (call $alloc_node (global.get $NODE_LITERAL)
                  (i32.const 0) (i32.const 0) (i32.const 7)))))))

        (return (call $alloc_node (global.get $NODE_IDENT)
          (i32.add (local.get $tok_start) (i32.const 65536))
          (local.get $tok_len)
          (i32.const 0))))

    ;; ok/err 关键字
    (if (i32.or
          (i32.eq (local.get $tok_type) (global.get $TOKEN_OK))
          (i32.eq (local.get $tok_type) (global.get $TOKEN_ERR)))
      (then
        (local.set $tok_pos (call $advance))
        (local.set $tok_start (call $get_tok_start (local.get $tok_pos)))
        (local.set $tok_len (call $get_tok_len (local.get $tok_pos)))
        (call $expect (global.get $TOKEN_LPAREN))
        (local $arg i32)
        (local.set $arg (call $parse_expr))
        (call $expect (global.get $TOKEN_RPAREN))
        (return (call $alloc_node (global.get $NODE_CALL)
          (i32.add (local.get $tok_start) (i32.const 65536))
          (local.get $arg)
          (i32.const 1)))
      )

    ;; 括号表达式
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_LPAREN))
      (then
        (call $advance)
        (local $expr i32)
        (local.set $expr (call $parse_expr))
        (call $expect (global.get $TOKEN_RPAREN))
        (return (local.get $expr)))
    )

    ;; 数组字面量
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_LBRACKET))
      (then
        (call $advance)
        (local $elem_count i32)
        (local.set $elem_count (i32.const 0))
        (block $arr_done
          (loop $arr_loop
            (if (i32.eq (call $peek_type) (global.get $TOKEN_RBRACKET))
              (then (br $arr_done)))
            (call $parse_expr)
            (local.set $elem_count
              (i32.add (local.get $elem_count) (i32.const 1)))
            (if (i32.eq (call $peek_type) (global.get $TOKEN_COMMA))
              (then (call $advance)))
            (br $arr_loop)))
        (call $expect (global.get $TOKEN_RBRACKET))
        (return (call $alloc_node (global.get $NODE_LITERAL)
          (local.get $elem_count)
          (i32.const 0)
          (i32.const 9)))  ;; type=ARRAY
    )

    ;; 未匹配
    (return (i32.const -1)))

  ;; ─── 语句解析 ──────────────────────────────────────────────────
  (func $parse_stmt (result i32)
    (local $tok_type i32)
    (local.set $tok_type (call $peek_type))

    ;; let 语句
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_LET))
      (then (return (call $parse_let_stmt))))

    ;; var 语句
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_VAR))
      (then (return (call $parse_var_stmt))))

    ;; return 语句
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_RETURN))
      (then (return (call $parse_return_stmt))))

    ;; if 语句
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_IF))
      (then (return (call $parse_if_stmt))))

    ;; for 语句
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_FOR))
      (then (return (call $parse_for_stmt))))

    ;; while 语句
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_WHILE))
      (then (return (call $parse_while_stmt))))

    ;; loop 语句
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_LOOP))
      (then (return (call $parse_loop_stmt))))

    ;; match 语句
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_MATCH))
      (then (return (call $parse_match_stmt))))

    ;; break 语句
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_BREAK))
      (then
        (call $advance)
        (call $expect (global.get $TOKEN_SEMI))
        (return (call $alloc_node (global.get $NODE_RETURN)
          (i32.const -1) (i32.const 0) (i32.const 0)))))

    ;; 赋值语句 (ident = expr 或 ident.field = expr)
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_IDENT))
      (then
        (local $name_pos i32)
        (local.set $name_pos (call $advance))
        (local $name_start i32)
        (local.set $name_start (call $get_tok_start (local.get $name_pos)))
        (local $name_len i32)
        (local.set $name_len (call $get_tok_len (local.get $name_pos)))

        ;; 检查是否为字段赋值
        (if (i32.eq (call $peek_type) (global.get $TOKEN_DOT))
          (then
            (call $advance)
            (local $field_pos i32)
            (local.set $field_pos (call $advance))
            (local $field_start i32)
            (local.set $field_start (call $get_tok_start (local.get $field_pos)))
            (call $expect (global.get $TOKEN_ASSIGN))
            (local $value i32)
            (local.set $value (call $parse_expr))
            (call $expect (global.get $TOKEN_SEMI))
            (return (call $alloc_node (global.get $NODE_FIELD_ASSIGN)
              (i32.add (local.get $name_start) (i32.const 65536))
              (i32.add (local.get $field_start) (i32.const 65536))
              (local.get $value))))

        ;; 普通赋值
        (if (i32.eq (call $peek_type) (global.get $TOKEN_ASSIGN))
          (then
            (call $advance)
            (local $value i32)
            (local.set $value (call $parse_expr))
            (call $expect (global.get $TOKEN_SEMI))
            (return (call $alloc_node (global.get $NODE_ASSIGN)
              (i32.add (local.get $name_start) (i32.const 65536))
              (local.get $value)
              (i32.const 0))))
        )

        ;; 不是赋值，回退
        (global.set $PARSER_POS (local.get $name_pos)))

    ;; 表达式语句
    (call $parse_expr_stmt))

  ;; ─── let/var/return/if/for/while 等语句解析 ─────────────────
  (func $parse_let_stmt (result i32)
    (call $advance)
    (local $name_pos i32)
    (local.set $name_pos (call $expect (global.get $TOKEN_IDENT)))
    (call $expect (global.get $TOKEN_ASSIGN))
    (local $value i32)
    (local.set $value (call $parse_expr))
    (call $expect (global.get $TOKEN_SEMI))
    (call $alloc_node (global.get $NODE_LET)
      (i32.const 0) (local.get $value) (i32.const 0)))

  (func $parse_var_stmt (result i32)
    (call $advance)
    (local $name_pos i32)
    (local.set $name_pos (call $expect (global.get $TOKEN_IDENT)))
    (call $expect (global.get $TOKEN_ASSIGN))
    (local $value i32)
    (local.set $value (call $parse_expr))
    (call $expect (global.get $TOKEN_SEMI))
    (call $alloc_node (global.get $NODE_VAR)
      (i32.const 0) (local.get $value) (i32.const 0)))

  (func $parse_return_stmt (result i32)
    (call $advance)
    (if (i32.eq (call $peek_type) (global.get $TOKEN_SEMI))
      (then
        (call $advance)
        (return (call $alloc_node (global.get $NODE_RETURN)
          (i32.const -1) (i32.const 0) (i32.const 0))))
    )
    (local $value i32)
    (local.set $value (call $parse_expr))
    (call $expect (global.get $TOKEN_SEMI))
    (call $alloc_node (global.get $NODE_RETURN)
      (local.get $value) (i32.const 0) (i32.const 0)))

  (func $parse_if_stmt (result i32)
    (call $advance)
    (local $cond i32)
    (local.set $cond (call $parse_expr))
    (call $expect (global.get $TOKEN_LBRACE))
    (local $then_block i32)
    (local.set $then_block (call $parse_block))
    (call $expect (global.get $TOKEN_RBRACE))
    (call $alloc_node (global.get $NODE_IF)
      (local.get $cond) (local.get $then_block) (i32.const 0)))

  (func $parse_for_stmt (result i32)
    (call $advance)
    (local $var_pos i32)
    (local.set $var_pos (call $expect (global.get $TOKEN_IDENT)))
    (call $expect (global.get $TOKEN_ASSIGN))
    (local $init i32)
    (local.set $init (call $parse_expr))
    (call $expect (global.get $TOKEN_COMMA))
    (call $expect (global.get $TOKEN_IDENT))  ;; 跳过 'in' 或其他
    (call $expect (global.get $TOKEN_DOT))
    (call $expect (global.get $TOKEN_DOT))
    (local $end i32)
    (local.set $end (call $parse_expr))
    (call $expect (global.get $TOKEN_LBRACE))
    (local $body i32)
    (local.set $body (call $parse_block))
    (call $expect (global.get $TOKEN_RBRACE))
    (call $alloc_node (global.get $NODE_FOR)
      (local.get $init) (local.get $end) (local.get $body)))

  (func $parse_while_stmt (result i32)
    (call $advance)
    (local $cond i32)
    (local.set $cond (call $parse_expr))
    (call $expect (global.get $TOKEN_LBRACE))
    (local $body i32)
    (local.set $body (call $parse_block))
    (call $expect (global.get $TOKEN_RBRACE))
    (call $alloc_node (global.get $NODE_WHILE)
      (local.get $cond) (local.get $body) (i32.const 0)))

  (func $parse_loop_stmt (result i32)
    (call $advance)
    (call $expect (global.get $TOKEN_LBRACE))
    (local $body i32)
    (local.set $body (call $parse_block))
    (call $expect (global.get $TOKEN_RBRACE))
    (call $alloc_node (global.get $NODE_WHILE)
      (i32.const 1) (local.get $body) (i32.const 0)))  ;; loop = while(true)

  (func $parse_match_stmt (result i32)
    (call $advance)
    (local $expr i32)
    (local.set $expr (call $parse_expr))
    (call $expect (global.get $TOKEN_LBRACE))
    (local $case_count i32)
    (local.set $case_count (i32.const 0))
    (block $match_done
      (loop $match_loop
        (if (i32.eq (call $peek_type) (global.get $TOKEN_RBRACE))
          (then (br $match_done)))
        (call $parse_match_case)
        (local.set $case_count
          (i32.add (local.get $case_count) (i32.const 1)))
        (br $match_loop)))
    (call $expect (global.get $TOKEN_RBRACE))
    (call $alloc_node (global.get $NODE_MATCH)
      (local.get $expr) (local.get $case_count) (i32.const 0)))

  (func $parse_match_case (result i32)
    (local $pattern i32)
    (local.set $pattern (call $parse_pattern))
    (call $expect (global.get $TOKEN_COLON))
    (local $body i32)
    (local.set $body (call $parse_block))
    (call $expect (global.get $TOKEN_SEMI))
    (call $alloc_node (global.get $NODE_RETURN)
      (local.get $pattern) (local.get $body) (i32.const 0)))

  (func $parse_pattern (result i32)
    (local $tok_type i32)
    (local.set $tok_type (call $peek_type))

    ;; 整数模式
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_INT))
      (then
        (local $pos i32)
        (local.set $pos (call $advance))
        (return (call $alloc_node (global.get $NODE_LITERAL)
          (i32.add (call $get_tok_start (local.get $pos)) (i32.const 65536))
          (call $get_tok_len (local.get $pos))
          (i32.const 2)))))

    ;; true/false
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_TRUE))
      (then
        (call $advance)
        (return (call $alloc_node (global.get $NODE_LITERAL)
          (i32.const 1) (i32.const 0) (i32.const 7)))))

    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_FALSE))
      (then
        (call $advance)
        (return (call $alloc_node (global.get $NODE_LITERAL)
          (i32.const 0) (i32.const 0) (i32.const 7)))))

    ;; 通配符 _
    (if (i32.eq (local.get $tok_type) (global.get $TOKEN_IDENT))
      (then
        (local $pos i32)
        (local.set $pos (call $advance))
        (local $start i32)
        (local.set $start (call $get_tok_start (local.get $pos)))
        (local $ch i32)
        (local.set $ch (i32.load8_u (i32.add (local.get $start) (i32.const 65536))))
        (if (i32.eq (local.get $ch) (i32.const 95))  ;; '_'
          (then
            (return (call $alloc_node (global.get $NODE_LITERAL)
              (i32.const -1) (i32.const 0) (i32.const 0)))))
        ;; 标识符模式
        (return (call $alloc_node (global.get $NODE_IDENT)
          (i32.add (local.get $start) (i32.const 65536))
          (i32.const 0) (i32.const 0)))))

    ;; 默认: 通配符
    (call $alloc_node (global.get $NODE_LITERAL)
      (i32.const -1) (i32.const 0) (i32.const 0)))

  (func $parse_expr_stmt (result i32)
    (local $expr i32)
    (local.set $expr (call $parse_expr))
    (call $expect (global.get $TOKEN_SEMI))
    (local.get $expr))

  ;; ─── 语句块解析 ────────────────────────────────────────────────
  (func $parse_block (result i32)
    (local $stmt_count i32)
    (local.set $stmt_count (i32.const 0))
    (block $block_done
      (loop $block_loop
        (if (i32.eq (call $peek_type) (global.get $TOKEN_RBRACE))
          (then (br $block_done)))
        (call $parse_stmt)
        (local.set $stmt_count
          (i32.add (local.get $stmt_count) (i32.const 1)))
        (br $block_loop)))
    (call $alloc_node (global.get $NODE_MODULE)
      (local.get $stmt_count) (i32.const 0) (i32.const 0)))

  ;; ─── 函数解析 ──────────────────────────────────────────────────
  (func $parse_fn_def (param $ring_level i32) (result i32)
    (call $advance)  ;; fn
    (local $name_pos i32)
    (local.set $name_pos (call $expect (global.get $TOKEN_IDENT)))
    (call $expect (global.get $TOKEN_LPAREN))
    (local $param_count i32)
    (local.set $param_count (i32.const 0))
    (block $params_done
      (loop $params_loop
        (if (i32.eq (call $peek_type) (global.get $TOKEN_RPAREN))
          (then (br $params_done)))
        (call $expect (global.get $TOKEN_IDENT))
        (local.set $param_count
          (i32.add (local.get $param_count) (i32.const 1)))
        (if (i32.eq (call $peek_type) (global.get $TOKEN_COMMA))
          (then (call $advance)))
        (br $params_loop)))
    (call $expect (global.get $TOKEN_RPAREN))

    ;; 检查错误类型 !type
    (local $is_error i32)
    (local.set $is_error (i32.const 0))
    (if (i32.eq (call $peek_type) (global.get $TOKEN_NOT))
      (then
        (local.set $is_error (i32.const 1))
        (call $advance)
        (if (i32.eq (call $peek_type) (global.get $TOKEN_IDENT))
          (then (call $advance)))))

    (call $expect (global.get $TOKEN_LBRACE))
    (local $body i32)
    (local.set $body (call $parse_block))
    (call $expect (global.get $TOKEN_RBRACE))

    (call $alloc_node (global.get $NODE_FN_DEF)
      (i32.const 0) (local.get $body)
      (local.get $param_count)))

  ;; ─── struct/soa 解析 ───────────────────────────────────────────
  (func $parse_struct (param $node_type i32) (result i32)
    (call $advance)  ;; struct/soa
    (local $name_pos i32)
    (local.set $name_pos (call $expect (global.get $TOKEN_IDENT)))
    (call $expect (global.get $TOKEN_LBRACE))
    (local $field_count i32)
    (local.set $field_count (i32.const 0))
    (block $fields_done
      (loop $fields_loop
        (if (i32.eq (call $peek_type) (global.get $TOKEN_RBRACE))
          (then (br $fields_done)))
        (call $expect (global.get $TOKEN_IDENT))  ;; 字段名
        (call $expect (global.get $TOKEN_COLON))
        (call $expect (global.get $TOKEN_IDENT))  ;; 类型名
        (local.set $field_count
          (i32.add (local.get $field_count) (i32.const 1)))
        (br $fields_loop)))
    (call $expect (global.get $TOKEN_RBRACE))
    (call $alloc_node (local.get $node_type)
      (i32.const 0) (local.get $field_count) (i32.const 0)))

  ;; ─── 模块解析 (入口) ───────────────────────────────────────────
  (func $parse_module (result i32)
    (global.set $PARSER_POS (i32.const 0))
    (global.set $ERROR_CODE (i32.const 0))
    (global.set $AST_COUNT (i32.const 0))

    (local $child_count i32)
    (local.set $child_count (i32.const 0))

    (block $module_done
      (loop $module_loop
        (if (i32.eq (call $peek_type) (global.get $TOKEN_EOF))
          (then (br $module_done)))

        ;; struct
        (if (i32.eq (call $peek_type) (global.get $TOKEN_STRUCT))
          (then
            (call $parse_struct (global.get $NODE_STRUCT))
            (local.set $child_count
              (i32.add (local.get $child_count) (i32.const 1)))
            (br $module_loop)))

        ;; soa
        (if (i32.eq (call $peek_type) (global.get $TOKEN_SOA))
          (then
            (call $parse_struct (global.get $NODE_SOA))
            (local.set $child_count
              (i32.add (local.get $child_count) (i32.const 1)))
            (br $module_loop)))

        ;; import
        (if (i32.eq (call $peek_type) (global.get $TOKEN_IMPORT))
          (then
            (call $advance)
            ;; 解析模块路径
            (block $path_done
              (loop $path_loop
                (if (i32.ne (call $peek_type) (global.get $TOKEN_IDENT))
                  (then (br $path_done)))
                (call $advance)
                (if (i32.eq (call $peek_type) (global.get $TOKEN_PIPE2))
                  (then (call $advance))
                  (else (br $path_done)))
                (br $path_loop)))
            (call $expect (global.get $TOKEN_SEMI))
            (local.set $child_count
              (i32.add (local.get $child_count) (i32.const 1)))
            (br $module_loop)))

        ;; export
        (if (i32.eq (call $peek_type) (global.get $TOKEN_FN))
          (then
            (call $parse_fn_def (i32.const 1))
            (local.set $child_count
              (i32.add (local.get $child_count) (i32.const 1)))
            (br $module_loop)))

        ;; ring0/ring1 module
        (if (i32.or
              (i32.eq (call $peek_type) (global.get $TOKEN_RING0))
              (i32.eq (call $peek_type) (global.get $TOKEN_RING1)))
          (then
            (local $ring i32)
            (local.set $ring
              (if (result i32)
                (i32.eq (call $peek_type) (global.get $TOKEN_RING0))
                (then (i32.const 0))
                (else (i32.const 1))))
            (call $advance)
            ;; module 或 fn
            (if (i32.eq (call $peek_type) (global.get $TOKEN_MODULE))
              (then
                (call $advance)
                (call $expect (global.get $TOKEN_IDENT))
                (block $ring_mod_done
                  (loop $ring_mod_loop
                    (if (i32.eq (call $peek_type) (global.get $TOKEN_RBRACE))
                      (then (br $ring_mod_done)))
                    (if (i32.eq (call $peek_type) (global.get $TOKEN_FN))
                      (then
                        (call $parse_fn_def (local.get $ring))
                        (local.set $child_count
                          (i32.add (local.get $child_count) (i32.const 1))))
                    )
                    (br $ring_mod_loop)))
                (if (i32.eq (call $peek_type) (global.get $TOKEN_RBRACE))
                  (then (call $advance))))
              (else
                (if (i32.eq (call $peek_type) (global.get $TOKEN_FN))
                  (then
                    (call $parse_fn_def (local.get $ring))
                    (local.set $child_count
                      (i32.add (local.get $child_count) (i32.const 1)))))))
            (br $module_loop)))

        ;; 顶层 fn
        (if (i32.eq (call $peek_type) (global.get $TOKEN_FN))
          (then
            (call $parse_fn_def (i32.const 1))
            (local.set $child_count
              (i32.add (local.get $child_count) (i32.const 1)))
            (br $module_loop)))

        ;; 跳过未知 token
        (call $advance)
        (br $module_loop)))

    (call $alloc_node (global.get $NODE_MODULE)
      (local.get $child_count) (i32.const 0) (i32.const 0)))

  ;; ─── 导出函数 ──────────────────────────────────────────────────
  (export "parse" (func $parse_module))
  (export "get_ast_count" (func $get_ast_count))
  (export "get_error_code" (func $get_error_code))
  (export "get_error_line" (func $get_error_line))

  (func $get_ast_count (result i32)
    (global.get $AST_COUNT))

  (func $get_error_code (result i32)
    (global.get $ERROR_CODE))

  (func $get_error_line (result i32)
    (global.get $ERROR_LINE))
)
