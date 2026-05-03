;; chym_gpu_metal.wat - Metal 后端
;; Metal Backend for Chym GPU HAL
;; Version: 2026.3.12
(module
  (memory (export "memory") 1)

  (func (export "metal_is_available") (result i32)
    i32.const 0
    return
  )

  (func (export "metal_create_device") (result i32)
    i32.const 64
    call $chym_alloc
    return
  )

  (func (export "metal_get_default_device") (result i32)
    call $metal_create_device
    return
  )

  (func (export "metal_create_command_queue") (param $device i32) (result i64)
    i64.const 1
    return
  )

  (func (export "metal_compile_wgsl") (param $wgsl i32) (result i32)
    i32.const 32
    call $chym_alloc
    return
  )

  (func (export "metal_create_pipeline") (param $device i32) (param $function i64) (result i32)
    i32.const 48
    call $chym_alloc
    return
  )

  (func (export "metal_alloc_buffer") (param $device i32) (param $size i64) (result i64)
    i64.const 0
    return
  )

  (func (export "metal_dispatch") (param $encoder i64) (param $threads i32) (param $threadgroup_size i32) (result i32)
    i32.const 0
    return
  )

  (func $metal_create_device (result i32)
    i32.const 64
    call $chym_alloc
    return
  )

  (func $chym_alloc (param $size i32) (result i32)
    i32.const 0
    return
  )
)