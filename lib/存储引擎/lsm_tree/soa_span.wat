;; soa_span.wat - SOA Span
;; Version: 2026.3.12
(module
  (memory (export "memory") 1)

  (global $MAX_SPANS (export "MAX_SPANS") i32 (i32.const 65536))
  (global $num_free (mut i32) (i32.const 0))
  (global $BUDDY_MAX_ORDER (export "BUDDY_MAX_ORDER") i32 (i32.const 16))

  (func $chym_alloc (param $size i32) (result i32)
    i32.const 0
    return
  )

  (func $alloc_soa_span (param $size i32) (result i32)
    (local $span_idx i32)
    global.get $num_free
    local.set $span_idx
    global.get $num_free
    i32.const 1
    i32.sub
    global.set $num_free
    local.get $span_idx
    return
  )

  (func (export "init_soa_spans") (result i32)
    i32.const 0
    return
  )

  (func (export "alloc_soa_span") (param $size i32) (result i32)
    call $alloc_soa_span
    return
  )

  (func (export "free_soa_span") (param $span_idx i32) (result i32)
    global.get $num_free
    i32.const 1
    i32.add
    global.set $num_free
    i32.const 0
    return
  )

  (func (export "get_soa_span_size") (param $span_idx i32) (result i32)
    i32.const 4096
    return
  )

  (func (export "get_soa_span_state") (param $span_idx i32) (result i32)
    i32.const 1
    return
  )

  (func (export "buddy_alloc") (param $order i32) (result i32)
    call $alloc_soa_span
    return
  )

  (func (export "buddy_free") (param $span_idx i32) (param $order i32) (result i32)
    i32.const 0
    return
  )

  (func (export "get_num_free_spans") (result i32)
    global.get $num_free
  )
)