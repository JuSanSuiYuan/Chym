;; Minimal test - just returns 0
(module
  (func (result i32)
    (i32.const 0)
  )
  (export "_start" (func 0))
)