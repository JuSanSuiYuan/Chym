;; hello_wasm.wat - Hello World WASM 程序
;; 用于测量 Hello World 输出速度
(module
  (memory (export "memory") 1)

  ;; 字符串数据
  (data (i32.const 0) "Hello, World!")
  (data (i32.const 14) " - Speed Test")

  ;; 主函数
  (func (export "_start")
    (result i32)

    ;; 测量开始
    (local $start_time i32)
    (local $end_time i32)
    (local $i i32)

    ;; 获取时间 (模拟)
    i32.const 0
    local.set $start_time

    ;; 循环打印 1000 次
    i32.const 0
    local.set $i

    block $loop_end
      loop $print_loop
        local.get $i
        i32.const 1000
        i32.ge
        br_if $loop_end

        ;; 打印 Hello, World!
        call $print_hello

        ;; i++
        local.get $i
        i32.const 1
        i32.add
        local.set $i

        br $print_loop
      end
    end

    ;; 获取结束时间 (模拟)
    i32.const 1000
    local.set $end_time

    ;; 返回耗时
    local.get $end_time
    local.get $start_time
    i32.sub

    return
  )

  ;; print_hello - 打印 Hello, World!
  (func $print_hello
    (local $ptr i32)
    i32.const 0
    local.set $ptr

    block $done
      loop $char_loop
        local.get $ptr
        i32.load8_u
        local.tee $ptr

        i32.const 0
        i32.eq
        br_if $done

        ;; 跳过当前字符（实际打印需要调用外部函数）
        local.get $ptr
        i32.const 1
        i32.add
        local.set $ptr

        br $char_loop
      end
    end
  )

  ;; 获取迭代次数
  (func (export "get_iterations") (result i32)
    i32.const 1000
    return
  )

  ;; 获取字符串长度
  (func (export "get_hello_len") (result i32)
    i32.const 13
    return
  )
)