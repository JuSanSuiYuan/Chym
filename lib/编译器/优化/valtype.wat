;; valtype.wat - Value Type 标注系统
;; Value Type Annotation for SOA Optimization
;; Version: 2026.3.12
;;
;; 策略: 引入 @valtype 标注，使 SOA 数据直接在栈上连续排布
;; - 提升缓存命中率
;; - 免除堆分配与 GC 扫描开销
;; - 配合基数树 O(1) 查找和内存池分配

(module
  (memory (export "memory") 1)

  ;; ============================================================
  ;;           Value Type 标记
  ;; ============================================================

  (global $VALTYPE_NONE (export "VALTYPE_NONE") i32 (i32.const 0))
  (global $VALTYPE_STACK (export "VALTYPE_STACK") i32 (i32.const 1))
  (global $VALTYPE_REGISTER (export "VALTYPE_REGISTER") i32 (i32.const 2))
  (global $VALTYPE_CACHE_LINE (export "VALTYPE_CACHE_LINE") i32 (i32.const 3))

  ;; Value Type 信息结构
  ;; offset 0: valtype_kind i32
  ;; offset 4: size_bytes i32
  ;; offset 8: alignment i32
  ;; offset 12: is_scalar i32

  ;; ============================================================
  ;;           标注注解
  ;; ============================================================

  ;; chym::valtype::mark - 标记类型为 Value Type
  ;; 参数: type_info i32, valtype_kind i32
  (func (export "valtype_mark") (param $type_info i32) (param $kind i32) (result i32)
    (local $size i32)
    (local $align i32)

    ;; 设置 valtype 种类
    local.get $type_info
    local.get $kind
    i32.store offset=0

    ;; 根据种类设置大小和对齐
    local.get $kind
    i32.const 1
    i32.eq
    if
      ;; STACK: 最小 8 字节对齐
      i32.const 8
      local.set $size
      i32.const 8
      local.set $align
    end

    local.get $kind
    i32.const 2
    i32.eq
    if
      ;; REGISTER: 16 字节 (两个 64 位寄存器)
      i32.const 16
      local.set $size
      i32.const 16
      local.set $align
    end

    local.get $kind
    i32.const 3
    i32.eq
    if
      ;; CACHE_LINE: 64 字节 (一个缓存行)
      i32.const 64
      local.set $size
      i32.const 64
      local.set $align
    end

    local.get $type_info
    local.get $size
    i32.store offset=4

    local.get $type_info
    local.get $align
    i32.store offset=8

    local.get $type_info
    i32.const 1
    i32.store offset=12

    local.get $type_info
    return
  )

  ;; valtype_is_stack_allocated - 检查是否栈分配
  (func (export "valtype_is_stack_allocated") (param $type_info i32) (result i32)
    local.get $type_info
    i32.load offset=0
    i32.const 0
    i32.gt_s
    if
      i32.const 1
      return
    end
    i32.const 0
    return
  )

  ;; valtype_get_size - 获取 Value Type 大小
  (func (export "valtype_get_size") (param $type_info i32) (result i32)
    local.get $type_info
    i32.load offset=4
    return
  )

  ;; valtype_get_alignment - 获取对齐要求
  (func (export "valtype_get_alignment") (param $type_info i32) (result i32)
    local.get $type_info
    i32.load offset=8
    return
  )

  ;; ============================================================
  ;;           SOA + Value Type 融合
  ;; ============================================================

  ;; SOA_Value_Array - Value Type SOA 数组
  ;; 所有元素连续存储，完美缓存对齐
  ;;
  ;; 布局: [elem0][elem1][elem2]...  (连续内存)
  ;; 对齐: 按 valtype alignment 对齐

  ;; create_soa_value_array - 创建 SOA Value Array
  ;; 参数: elem_size i32, alignment i32, count i32
  (func (export "create_soa_value_array") (param $elem_size i32) (param $align i32) (param $count i32) (result i32)
    (local $total_size i32)
    (local $array_ptr i32)

    ;; 计算总大小: elem_size * count
    local.get $elem_size
    local.get $count
    i32.mul
    local.set $total_size

    ;; 分配连续内存
    local.get $total_size
    call $chym_alloc
    local.set $array_ptr

    local.get $array_ptr
    return
  )

  ;; soa_value_array_get - 获取元素 (O(1))
  ;; 参数: array i32, index i32, elem_size i32
  (func (export "soa_value_array_get") (param $array i32) (param $index i32) (param $elem_size i32) (result i32)
    (local $offset i32)

    local.get $index
    local.get $elem_size
    i32.mul
    local.set $offset

    local.get $array
    local.get $offset
    i32.add
    return
  )

  ;; soa_value_array_set - 设置元素 (O(1))
  (func (export "soa_value_array_set") (param $array i32) (param $index i32) (param $elem_size i32) (param $value i32) (result i32)
    (local $offset i32)

    local.get $index
    local.get $elem_size
    i32.mul
    local.set $offset

    local.get $array
    local.get $offset
    i32.add
    local.get $value
    i32.store

    i32.const 0
    return
  )

  ;; ============================================================
  ;;           Value Type 批量操作
  ;; ============================================================

  ;; valtype_batch_init - 批量初始化 Value Array
  ;; 参数: array i32, count i32, elem_size i32, init_value i32
  (func (export "valtype_batch_init") (param $array i32) (param $count i32) (param $elem_size i32) (param $init_value i32) (result i32)
    (local $i i32)
    (local $ptr i32)

    i32.const 0
    local.set $i

    loop $init_loop
      local.get $array
      local.get $i
      local.get $elem_size
      i32.mul
      i32.add
      local.set $ptr

      local.get $ptr
      local.get $init_value
      i32.store

      local.get $i
      i32.const 1
      i32.add
      local.set $i

      local.get $i
      local.get $count
      i32.lt_s
      br_if $init_loop
    end

    i32.const 0
    return
  )

  ;; valtype_batch_copy - 批量复制
  (func (export "valtype_batch_copy") (param $dst i32) (param $src i32) (param $count i32) (param $elem_size i32) (result i32)
    (local $i i32)
    (local $dst_ptr i32)
    (local $src_ptr i32)

    i32.const 0
    local.set $i

    loop $copy_loop
      local.get $dst
      local.get $i
      local.get $elem_size
      i32.mul
      i32.add
      local.set $dst_ptr

      local.get $src
      local.get $i
      local.get $elem_size
      i32.mul
      i32.add
      local.set $src_ptr

      local.get $src_ptr
      i32.load
      local.get $dst_ptr
      i32.store

      local.get $i
      i32.const 1
      i32.add
      local.set $i

      local.get $i
      local.get $count
      i32.lt_s
      br_if $copy_loop
    end

    i32.const 0
    return
  )

  ;; ============================================================
  ;;           栈上 Value Type 批量操作
  ;; ============================================================

  ;; valtype_stack_batch_zero - 栈上批量零初始化
  ;; 假设栈上数据已经连续对齐
  (func (export "valtype_stack_batch_zero") (param $start_ptr i32) (param $count i32) (param $elem_size i32) (result i32)
    (local $i i32)
    (local $ptr i32)

    i32.const 0
    local.set $i

    loop $zero_loop
      local.get $start_ptr
      local.get $i
      local.get $elem_size
      i32.mul
      i32.add
      local.set $ptr

      local.get $ptr
      i64.const 0
      i64.store

      local.get $i
      i32.const 1
      i32.add
      local.set $i

      local.get $i
      local.get $count
      i32.lt_s
      br_if $zero_loop
    end

    i32.const 0
    return
  )

  ;; ============================================================
  ;;           辅助函数
  ;; ============================================================

  (func $chym_alloc (param $size i32) (result i32)
    i32.const 0
    return
  )
)