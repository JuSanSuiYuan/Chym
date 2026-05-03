;; Test function call with params
(module
  (import "wasi_snapshot_preview1" "fd_write" (func $fd_write (param i32 i32 i32 i32) (result i32)))

  (memory (export "memory") 1)

  (data (i32.const 0) "Hello\00")

  (func $print_str (param $ptr i32)
    (local $iov_ptr i32)
    (local $nwritten i32)
    (local.set $iov_ptr (i32.const 256))
    (local.set $nwritten (i32.const 260))
    (i32.store (local.get $iov_ptr) (local.get $ptr))
    (i32.store (i32.add (local.get $iov_ptr) (i32.const 4)) (i32.const 5))
    (call $fd_write (i32.const 1) (local.get $iov_ptr) (i32.const 1) (local.get $nwritten))
    (drop)
  )

  (func $main (result i32)
    (call $print_str (i32.const 0))
    (i32.const 0)
  )

  (export "_start" (func $main))
)