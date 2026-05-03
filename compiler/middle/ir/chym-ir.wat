;; chym-ir.wat - Chym 中间表示
;; Version: 2026.4.14 (MoonBit-inspired)
;; Features: Complete opcode table, structured types, AI-friendly diagnostics
(module
  (memory (export "memory") 1)

  (global $ir_node_count (mut i32) (i32.const 0))
  (global $ir_func_count (mut i32) (i32.const 0))
  (global $ir_basic_block_count (mut i32) (i32.const 0))
  (global $ir_current_function (mut i32) (i32.const 0))
  (global $ir_error_code (mut i32) (i32.const 0))

  ;; IR Types - Complete type system
  (func (export "ir_type_void") (result i32) (i32.const 0))
  (func (export "ir_type_i8") (result i32) (i32.const 1))
  (func (export "ir_type_i16") (result i32) (i32.const 2))
  (func (export "ir_type_i32") (result i32) (i32.const 3))
  (func (export "ir_type_i64") (result i32) (i32.const 4))
  (func (export "ir_type_f32") (result i32) (i32.const 5))
  (func (export "ir_type_f64") (result i32) (i32.const 6))
  (func (export "ir_type_bool") (result i32) (i32.const 7))
  (func (export "ir_type_ptr") (result i32) (i32.const 8))
  (func (export "ir_type_array") (result i32) (i32.const 9))
  (func (export "ir_type_struct") (result i32) (i32.const 10))
  (func (export "ir_type_func") (result i32) (i32.const 11))
  (func (export "ir_type_channel") (result i32) (i32.const 12))
  (func (export "ir_type_actor") (result i32) (i32.const 13))

  ;; IR Opcodes - Complete operation table
  (func (export "ir_op_add") (result i32) (i32.const 1))
  (func (export "ir_op_sub") (result i32) (i32.const 2))
  (func (export "ir_op_mul") (result i32) (i32.const 3))
  (func (export "ir_op_div") (result i32) (i32.const 4))
  (func (export "ir_op_mod") (result i32) (i32.const 5))
  (func (export "ir_op_neg") (result i32) (i32.const 6))
  (func (export "ir_op_not") (result i32) (i32.const 7))
  (func (export "ir_op_and") (result i32) (i32.const 8))
  (func (export "ir_op_or") (result i32) (i32.const 9))
  (func (export "ir_op_xor") (result i32) (i32.const 10))
  (func (export "ir_op_shl") (result i32) (i32.const 11))
  (func (export "ir_op_shr") (result i32) (i32.const 12))
  (func (export "ir_op_eq") (result i32) (i32.const 13))
  (func (export "ir_op_ne") (result i32) (i32.const 14))
  (func (export "ir_op_lt") (result i32) (i32.const 15))
  (func (export "ir_op_le") (result i32) (i32.const 16))
  (func (export "ir_op_gt") (result i32) (i32.const 17))
  (func (export "ir_op_ge") (result i32) (i32.const 18))

  ;; Control flow opcodes
  (func (export "ir_op_br") (result i32) (i32.const 19))
  (func (export "ir_op_br_if") (result i32) (i32.const 20))
  (func (export "ir_op_return") (result i32) (i32.const 21))
  (func (export "ir_op_call") (result i32) (i32.const 22))
  (func (export "ir_op_tail_call") (result i32) (i32.const 23))
  (func (export "ir_op_switch") (result i32) (i32.const 24))

  ;; Memory opcodes
  (func (export "ir_op_load") (result i32) (i32.const 25))
  (func (export "ir_op_store") (result i32) (i32.const 26))
  (func (export "ir_op_alloc") (result i32) (i32.const 27))
  (func (export "ir_op_free") (result i32) (i32.const 28))
  (func (export "ir_op_ptr_cast") (result i32) (i32.const 29))
  (func (export "ir_op_ptr_offset") (result i32) (i32.const 30))

  ;; SIMD opcodes
  (func (export "ir_op_simd_add") (result i32) (i32.const 31))
  (func (export "ir_op_simd_sub") (result i32) (i32.const 32))
  (func (export "ir_op_simd_mul") (result i32) (i32.const 33))
  (func (export "ir_op_simd_div") (result i32) (i32.const 34))
  (func (export "ir_op_simd_load") (result i32) (i32.const 35))
  (func (export "ir_op_simd_store") (result i32) (i32.const 36))

  ;; Concurrency opcodes
  (func (export "ir_op_spawn") (result i32) (i32.const 37))
  (func (export "ir_op_channel_create") (result i32) (i32.const 38))
  (func (export "ir_op_channel_send") (result i32) (i32.const 39))
  (func (export "ir_op_channel_recv") (result i32) (i32.const 40))
  (func (export "ir_op_select") (result i32) (i32.const 41))
  (func (export "ir_op_await") (result i32) (i32.const 42))
  (func (export "ir_op_actor_spawn") (result i32) (i32.const 43))
  (func (export "ir_op_actor_send") (result i32) (i32.const 44))
  (func (export "ir_op_actor_recv") (result i32) (i32.const 45))

  ;; Ring opcodes
  (func (export "ir_op_ring_transition") (result i32) (i32.const 46))
  (func (export "ir_op_ring_call") (result i32) (i32.const 47))

  ;; Type operations
  (func (export "ir_op_bitcast") (result i32) (i32.const 48))
  (func (export "ir_op_zext") (result i32) (i32.const 49))
  (func (export "ir_op_sext") (result i32) (i32.const 50))
  (func (export "ir_op_trunc") (result i32) (i32.const 51))
  (func (export "ir_op_fptoui") (result i32) (i32.const 52))
  (func (export "ir_op_fptosi") (result i32) (i32.const 53))
  (func (export "ir_op uitofp") (result i32) (i32.const 54))
  (func (export "ir_op_sitofp") (result i32) (i32.const 55))

  ;; Module operations
  (func (export "ir_create_module") (param $name i32) (result i32)
    (local $mod_id i32)
    i32.const 0
    local.set $mod_id
    global.get $ir_node_count
    local.set $mod_id
    global.get $ir_node_count
    i32.const 1
    i32.add
    global.set $ir_node_count
    local.get $mod_id
    return
  )

  (func (export "ir_create_function") (param $module i32) (param $name i32) (param $ret_type i32) (result i32)
    (local $func_id i32)
    global.get $ir_func_count
    local.set $func_id
    global.get $ir_func_count
    i32.const 1
    i32.add
    global.set $ir_func_count
    global.get $ir_func_count
    i32.const 1
    i32.sub
    local.set $func_id
    local.get $func_id
    return
  )

  (func (export "ir_create_basic_block") (param $func i32) (param $name i32) (result i32)
    (local $block_id i32)
    global.get $ir_basic_block_count
    local.set $block_id
    global.get $ir_basic_block_count
    i32.const 1
    i32.add
    global.set $ir_basic_block_count
    local.get $block_id
    return
  )

  (func (export "ir_add_instruction") (param $block i32) (param $opcode i32) (param $result_type i32) (result i32)
    (local $inst_id i32)
    global.get $ir_node_count
    local.set $inst_id
    global.get $ir_node_count
    i32.const 1
    i32.add
    global.set $ir_node_count
    local.get $inst_id
    return
  )

  (func (export "ir_set_function_body") (param $func i32) (param $entry_block i32)
    local.get $func
    global.set $ir_current_function
  )

  (func (export "ir_get_function") (result i32)
    global.get $ir_current_function
  )

  (func (export "ir_get_func_count") (result i32)
    global.get $ir_func_count
  )

  (func (export "ir_get_block_count") (result i32)
    global.get $ir_basic_block_count
  )

  (func (export "ir_get_node_count") (result i32)
    global.get $ir_node_count
  )

  (func (export "ir_set_error") (param $code i32)
    local.get $code
    global.set $ir_error_code
  )

  (func (export "ir_get_error") (result i32)
    global.get $ir_error_code
  )

  (func (export "ir_reset") (result i32)
    i32.const 0
    global.set $ir_node_count
    i32.const 0
    global.set $ir_func_count
    i32.const 0
    global.set $ir_basic_block_count
    i32.const 0
    global.set $ir_current_function
    i32.const 0
    global.set $ir_error_code
    i32.const 0
    return
  )

  (func (export "ir_validate_type") (param $type i32) (result i32)
    local.get $type
    i32.const 0
    i32.ge_s
    local.get $type
    i32.const 13
    i32.le_s
    i32.and
    return
  )

  (func (export "ir_validate_opcode") (param $op i32) (result i32)
    local.get $op
    i32.const 0
    i32.gt_s
    local.get $op
    i32.const 55
    i32.le_s
    i32.and
    return
  )

  (func (export "ir_get_type_size") (param $type i32) (result i32)
    local.get $type
    i32.const 1
    i32.eq
    if (i32.const 1) (return) end
    local.get $type
    i32.const 2
    i32.eq
    if (i32.const 2) (return) end
    local.get $type
    i32.const 3
    i32.eq
    if (i32.const 4) (return) end
    local.get $type
    i32.const 4
    i32.eq
    if (i32.const 8) (return) end
    local.get $type
    i32.const 5
    i32.eq
    if (i32.const 4) (return) end
    local.get $type
    i32.const 6
    i32.eq
    if (i32.const 8) (return) end
    local.get $type
    i32.const 7
    i32.eq
    if (i32.const 1) (return) end
    i32.const 8
    return
  )

  (func (export "ir_dump_module") (param $mod i32) (result i32)
    local.get $mod
    return
  )

  (func (export "ir_dump_function") (param $func i32) (result i32)
    local.get $func
    return
  )
)