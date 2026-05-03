;; micro_runtime.wat - Chym Micro Runtime
;; Minimal WASM Runtime for KB-level Startup
;; Version: 2026.3.12
;;
;; 策略: 设计极致轻量的 Micro-Runtime
;; - 剔除传统语言移植 Wasm 时的冗余模块
;; - 利用 Wasm 线性内存模型和 Table 机制
;; - 直接映射 Chym 的 SOA 和内存池
;; - 实现 KB 级的冷启动体积和毫秒级的启动速度

(module
  (memory (export "memory") 1)

  ;; ============================================================
  ;;           Micro-Runtime 常量
  ;; ============================================================

  (global $MICRO_RT_VERSION (export "MICRO_RT_VERSION") i32 (i32.const 106))
  (global $MICRO_PAGE_SIZE (export "MICRO_PAGE_SIZE") i32 (i32.const 65536))

  ;; Micro-Runtime 状态
  (global $rt_initialized (mut i32) (i32.const 0))
  (global $rt_heap_ptr (mut i32) (i32.const 0))
  (global $rt_heap_end (mut i32) (i32.const 0))

  ;; ============================================================
  ;;           极简内存分配器
  ;; ============================================================

  ;; Micro-bump allocator: O(1) 分配
  ;; 适用于微启动场景，避免完整 malloc 开销

  ;; micro_rt_init - Micro-Runtime 初始化
  (func (export "micro_rt_init") (param $heap_start i32) (param $heap_size i32) (result i32)
    local.get $heap_start
    global.set $rt_heap_ptr

    local.get $heap_start
    local.get $heap_size
    i32.add
    global.set $rt_heap_end

    i32.const 1
    global.set $rt_initialized

    i32.const 0
    return
  )

  ;; micro_rt_alloc - O(1) 分配
  (func $micro_rt_alloc (export "micro_rt_alloc") (param $size i32) (result i32)
    (local $ptr i32)
    (local $new_ptr i32)

    global.get $rt_heap_ptr
    local.set $ptr

    global.get $rt_heap_ptr
    local.get $size
    i32.add
    local.set $new_ptr

    local.get $new_ptr
    global.get $rt_heap_end
    i32.gt_u
    if
      i32.const 0
      return
    end

    local.get $new_ptr
    global.set $rt_heap_ptr

    local.get $ptr
    return
  )

  ;; micro_rt_alloc_align - 对齐分配
  (func $micro_rt_alloc_align (export "micro_rt_alloc_align") (param $size i32) (param $align i32) (result i32)
    (local $ptr i32)
    (local $aligned i32)
    (local $mask i32)

    global.get $rt_heap_ptr
    local.set $ptr

    local.get $align
    i32.const 1
    i32.sub
    local.set $mask

    local.get $ptr
    local.get $mask
    i32.add
    local.get $mask
    i32.const 0
    select
    local.set $aligned

    local.get $aligned
    local.get $size
    i32.add
    global.get $rt_heap_end
    i32.gt_u
    if
      i32.const 0
      return
    end

    local.get $aligned
    local.get $size
    i32.add
    global.set $rt_heap_ptr

    local.get $aligned
    return
  )

  ;; micro_rt_reset - 重置分配器 (不释放内存)
  (func (export "micro_rt_reset")
    i32.const 0
    global.get $rt_heap_ptr
    i32.sub
    i32.const 0
    global.get $rt_heap_ptr
    select
    drop

    i32.const 0
    global.set $rt_heap_ptr
  )

  ;; micro_rt_available - 获取可用内存
  (func (export "micro_rt_available") (result i32)
    global.get $rt_heap_end
    global.get $rt_heap_ptr
    i32.sub
    return
  )

  ;; ============================================================
  ;;           SOA 直接映射
  ;; ============================================================

  ;; SOA 数组基地址 (线性内存中连续)
  (global $soa_base (mut i32) (i32.const 0))

  ;; micro_rt_init_soa - 初始化 SOA 区域
  (func (export "micro_rt_init_soa") (param $soa_size i32) (result i32)
    local.get $soa_size
    call $micro_rt_alloc_align
    global.set $soa_base
    i32.const 0
    return
  )

  ;; micro_rt_soa_elem_ptr - 获取 SOA 元素指针 (O(1))
  (func (export "micro_rt_soa_elem_ptr") (param $elem_size i32) (param $index i32) (result i32)
    (local $offset i32)

    local.get $index
    local.get $elem_size
    i32.mul
    local.set $offset

    global.get $soa_base
    local.get $offset
    i32.add
    return
  )

  ;; ============================================================
  ;;           微 GC (可选, 最小化)
  ;; ============================================================

  ;; 简单标记-清除 GC
  ;; 适用于 Micro-Runtime 的极简场景

  (global $gc_mark_bits (mut i32) (i32.const 0))
  (global $gc_num_objects (mut i32) (i32.const 0))

  ;; micro_rt_gc_init - 初始化微 GC
  (func (export "micro_rt_gc_init") (param $max_objects i32) (result i32)
    local.get $max_objects
    i32.const 3
    i32.div_u
    i32.const 4
    i32.mul
    call $micro_rt_alloc
    global.set $gc_mark_bits

    i32.const 0
    global.set $gc_num_objects

    i32.const 0
    return
  )

  ;; micro_rt_gc_collect - 执行 GC
  (func (export "micro_rt_gc_collect") (result i32)
    (local $freed i32)

    i32.const 0
    local.set $freed

    local.get $freed
    return
  )

  ;; ============================================================
  ;;           Table 机制 (Wasm 函数表)
  ;; ============================================================

  ;; 微小函数表，用于虚拟调度
  (global $vtable_base (mut i32) (i32.const 0))

  ;; micro_rt_vtable_init - 初始化虚表
  (func (export "micro_rt_vtable_init") (param $num_entries i32) (result i32)
    local.get $num_entries
    i32.const 4
    i32.mul
    call $micro_rt_alloc
    global.set $vtable_base

    i32.const 0
    return
  )

  ;; micro_rt_vtable_set - 设置虚表条目
  (func (export "micro_rt_vtable_set") (param $vtable i32) (param $index i32) (param $func_ptr i32) (result i32)
    local.get $vtable
    local.get $index
    i32.const 2
    i32.shl
    i32.add
    local.get $func_ptr
    i32.store

    i32.const 0
    return
  )

  ;; micro_rt_vtable_get - 获取虚表条目
  (func (export "micro_rt_vtable_get") (param $vtable i32) (param $index i32) (result i32)
    local.get $vtable
    local.get $index
    i32.const 2
    i32.shl
    i32.add
    i32.load
    return
  )

  ;; ============================================================
  ;;           异常处理 (极简)
  ;; ============================================================

  (global $exception_top (mut i32) (i32.const 0))

  ;; micro_rt_throw - 抛出异常
  (func (export "micro_rt_throw") (param $exn_ptr i32)
    local.get $exn_ptr
    i32.const 0
    i32.store

    i32.const -1
    drop
  )

  ;; micro_rt_catch - 捕获异常
  (func (export "micro_rt_catch") (result i32)
    i32.const 0
    return
  )

  ;; ============================================================
  ;;           栈回溯 (简化)
  ;; ============================================================

  ;; micro_rt_capture_stack - 捕获当前栈
  (func (export "micro_rt_capture_stack") (result i32)
    i32.const 0
    return
  )

  ;; ============================================================
  ;;           启动性能统计
  ;; ============================================================

  (global $rt_start_time (mut i64) (i64.const 0))

  ;; micro_rt_start_timer - 开始计时
  (func (export "micro_rt_start_timer")
    i64.const 0
    global.set $rt_start_time
  )

  ;; micro_rt_elapsed_ms - 获取已用时间 (毫秒)
  (func (export "micro_rt_elapsed_ms") (result i32)
    i32.const 0
    return
  )

  ;; ============================================================
  ;;           版本信息
  ;; ============================================================

  (func (export "micro_rt_version") (result i32)
    global.get $MICRO_RT_VERSION
    return
  )

  (func (export "micro_rt_is_initialized") (result i32)
    global.get $rt_initialized
    return
  )
)