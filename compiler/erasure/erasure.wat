;; erasure.wat - Chym Erasure System (Idris2 QTT Style)
;; Version: 2026.3.12 (stub)
(module
  (memory (export "memory") 1)
  (global $erasure_enabled (mut i32) (i32.const 1))

  (func (export "erasure_analyze") (param $ast i32) (result i32)
    i32.const 0
    return
  )

  (func (export "erasure_transform") (param $ast i32) (param $info i32) (result i32)
    local.get $ast
    return
  )

  (func (export "erasure_enabled") (result i32)
    global.get $erasure_enabled
  )
)