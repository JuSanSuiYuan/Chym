; chymTerm Memory Manager
; Architecture: Buddy System (Simplified)
; Version: 2026.3.12

%define BUDDY_MAX_ORDER     16        ; 2^16 = 64KB max
%define BUDDY_MIN_ORDER     12        ; 2^12 = 4KB min
%define BUDDY_MIN_SIZE      4096      ; 4KB
%define BUDDY_MAX_SIZE      65536     ; 64KB

%define PAGE_SIZE           4096

; ============================================================
;                   数据结构定义
; ============================================================

struc buddy_block
    .order:          db 0           ; 阶数 (0 = 4KB, etc)
    .is_free:        db 0           ; 是否空闲
    .padding:        dw 0
    .next:           dq 0           ; 链表 next
    .prev:           dq 0           ; 链表 prev
ends

; Connection buffer header
struc conn_buffer
    .size:           dq 0
    .used:           dq 0
    .data:           dq 0
    .next:           dq 0
ends

; Buffer pool
struc buffer_pool
    .lock:           dq 0
    .total_size:     dq 0
    .free_size:      dq 0
    .alloc_count:    dq 0
    .free_count:     dq 0
    .small_buffers:  dq 0           ; < 1KB
    .medium_buffers: dq 0           ; 1KB - 16KB
    .large_buffers:  dq 0           ; > 16KB
ends

; ============================================================
;                   常量
; ============================================================

; Free list 数组 - 每个阶一个链表
%define FREE_LIST_COUNT     (BUDDY_MAX_ORDER - BUDDY_MIN_ORDER + 1)

; ============================================================
;                   全局变量
; ============================================================

section .data

term_mem_init:
    db 0

; Buddy 内存池基地址
buddy_base_addr:
    dq 0x50000000

; Buddy 内存池大小
buddy_pool_size:
    dq 0x1000000            ; 16MB

; Buddy 内存池已使用
buddy_used:
    dq 0

; 空闲链表数组 (每个阶一个)
free_lists:
    times FREE_LIST_COUNT dq 0

; Block 元数据区
block_metadata:
    times 4096 db 0         ; 4KB for block metadata

; Buffer pool
buffer_pool_data:
    times FREE_LIST_COUNT * buffer_pool_size db 0

; ============================================================
;                   导出函数
; ============================================================

section .text

global chymterm_mem_init
global chymterm_alloc
global chymterm_alloc_buffer
global chymterm_alloc_connection
global chymterm_free
global chymterm_free_buffer
global chymterm_realloc
global chymterm_mem_stats
global chymterm_buffer_pool_stats

; ============================================================
;                   初始化
; ============================================================

chymterm_mem_init:
    push rax
    push rcx
    push rdx
    
    mov byte [term_mem_init], 1
    
    ; 初始化空闲链表
    xor rcx, rcx
.init_free_lists:
    cmp rcx, FREE_LIST_COUNT
    jge .init_block_meta
    
    mov qword [free_lists + rcx * 8], 0
    inc rcx
    jmp .init_free_lists
    
.init_block_meta:
    ; 初始化 block metadata 区
    xor rax, rax
    mov rcx, 4096
    mov rdi, block_metadata
    rep stosb
    
    ; 初始化 buffer pool
    lea rdi, [buffer_pool_data]
    call buffer_pool_init
    
    ; 将整个 16MB 添加到最大阶的空闲链表
    mov qword [free_lists + (BUDDY_MAX_ORDER - BUDDY_MIN_ORDER) * 8], buddy_base_addr
    
    ; 初始化第一个 block
    mov rax, buddy_base_addr
    mov byte [rax + buddy_block.order], BUDDY_MAX_ORDER
    mov byte [rax + buddy_block.is_free], 1
    mov qword [rax + buddy_block.next], 0
    mov qword [rax + buddy_block.prev], 0
    
    pop rdx
    pop rcx
    pop rax
    ret

; buffer_pool_init - 初始化 buffer pool
; 输入: rdi = buffer pool 指针
buffer_pool_init:
    push rax
    push rcx
    
    mov qword [rdi + buffer_pool.lock], 0
    mov qword [rdi + buffer_pool.total_size], 0
    mov qword [rdi + buffer_pool.free_size], 0
    mov qword [rdi + buffer_pool.alloc_count], 0
    mov qword [rdi + buffer_pool.free_count], 0
    mov qword [rdi + buffer_pool.small_buffers], 0
    mov qword [rdi + buffer_pool.medium_buffers], 0
    mov qword [rdi + buffer_pool.large_buffers], 0
    
    pop rcx
    pop rax
    ret

; ============================================================
;                   主分配函数
; ============================================================

; chymterm_alloc - Buddy 主分配
; 输入: rdi = 大小
; 输出: rax = 指针
chymterm_alloc:
    push rbp
    mov rbp, rsp
    
    ; 检查大小是否有效
    cmp rdi, BUDDY_MIN_SIZE
    jl .alloc_min
    cmp rdi, BUDDY_MAX_SIZE
    jg .alloc_max_exceeded
    
    ; 计算需要的阶
    call size_to_order
    jmp .allocate
    
.alloc_min:
    mov eax, BUDDY_MIN_ORDER
    jmp .allocate
    
.alloc_max_exceeded:
    ; 超过最大，直接分配多页
    mov eax, BUDDY_MAX_ORDER
    jmp .allocate
    
.allocate:
    ; 查找对应阶的空闲块
    push rax                      ; 保存阶数
    call buddy_find_free
    pop rcx
    test rax, rax
    jnz .found
    
    ; 尝试更高阶分裂
    mov rdx, rax
    push rax
    call buddy_split
    pop rax
    test rax, rax
    jz .fail
    
.found:
    ; 标记为已用
    mov byte [rax + buddy_block.is_free], 0
    
    ; 从空闲链表移除
    mov rcx, [rax + buddy_block.prev]
    mov rdx, [rax + buddy_block.next]
    test rcx, rcx
    jz .no_prev
    mov [rcx + buddy_block.next], rdx
.no_prev:
    test rdx, rdx
    jz .no_next
    mov [rdx + buddy_block.prev], rcx
.no_next:
    
    ; 更新统计
    add qword [buddy_used], 1
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; chymterm_alloc_buffer - 分配终端缓冲区
; 输入: rdi = 大小
; 输出: rax = buffer 指针
chymterm_alloc_buffer:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    mov [rbp-8], rdi
    
    ; 检查是否需要连接缓冲区
    cmp rdi, 1024
    jl .alloc_small
    cmp rdi, 16384
    jle .alloc_medium
    jmp .alloc_large
    
.alloc_small:
    mov esi, 1024
    jmp .do_alloc
    
.alloc_medium:
    mov esi, 16384
    jmp .do_alloc
    
.alloc_large:
    mov esi, 65536
    
.do_alloc:
    ; 分配实际的 buffer
    mov rdi, rsi
    call chymterm_alloc
    test rax, rax
    jz .fail
    mov [rbp-16], rax
    
    ; 分配 buffer header
    call buddy_alloc_header
    test rax, rax
    jz .fail_header
    mov [rbp-24], rax
    
    ; 初始化 header
    mov rdi, [rbp-24]
    mov rsi, [rbp-16]
    mov [rdi + conn_buffer.data], rsi
    mov qword [rdi + conn_buffer.size], rsi
    mov qword [rdi + conn_buffer.used], 0
    mov qword [rdi + conn_buffer.next], 0
    
    mov rax, [rbp-24]
    jmp .done
    
.fail_header:
    ; 释放已分配的 buffer
    mov rdi, [rbp-16]
    call chymterm_free
    
.fail:
    xor rax, rax
    
.done:
    leave
    ret

; chymterm_alloc_connection - 分配连接缓冲区
; 输入: rdi = 连接 ID, rsi = 大小
; 输出: rax = buffer 指针
chymterm_alloc_connection:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    
    ; 分配固定大小的连接缓冲区 (8KB)
    mov edi, 8192
    call chymterm_alloc_buffer
    test rax, rax
    jz .fail
    
    ; 存储连接 ID 在 header
    mov [rax + conn_buffer.size], edi      ; 借用 size 字段存 ID
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; ============================================================
;                   Buddy 核心函数
; ============================================================

; size_to_order - 大小转阶数
; 输入: rdi = 大小
; 输出: eax = 阶数
size_to_order:
    push rdx
    
    mov eax, edi
    bsr eax, eax                    ; 找最高位
    cmp edi, 1
    jne .not_one
    mov eax, 0
    jmp .done
.not_one:
    inc eax                          ; 向上取整
    cmp eax, BUDDY_MIN_ORDER
    jl .min_limit
    cmp eax, BUDDY_MAX_ORDER
    jg .max_limit
    jmp .done
    
.min_limit:
    mov eax, BUDDY_MIN_ORDER
    jmp .done
    
.max_limit:
    mov eax, BUDDY_MAX_ORDER
    
.done:
    pop rdx
    ret

; buddy_find_free - 查找空闲块
; 输入: eax = 阶数
; 输出: rax = 块指针或 NULL
buddy_find_free:
    push rbx
    push rcx
    
    mov [rbp-8], eax
    
    ; 计算 free list 索引
    movzx rcx, byte [rbp-8]
    sub cl, BUDDY_MIN_ORDER
    
    ; 检查对应阶的链表
    mov rax, [free_lists + rcx * 8]
    test rax, rax
    jnz .found
    
    ; 尝试更高阶
    cmp byte [rbp-8], BUDDY_MAX_ORDER
    jge .not_found
    
    ; 分裂更高阶
    movzx rax, byte [rbp-8]
    inc al
    push rax
    call buddy_find_free
    pop rcx
    
    test rax, rax
    jz .not_found
    
    ; 分裂找到的块
    push rax
    call buddy_split
    pop rax
    test rax, rax
    jz .not_found
    
    ; 返回低阶块
    dec byte [rbp-8]
    call buddy_find_free
    jmp .done
    
.not_found:
    xor rax, rax
    
.found:
    pop rcx
    pop rbx
    ret

; buddy_split - 分裂块
; 输入: rdi = 块指针
; 输出: rax = 低阶块指针 (高阶块自动加入空闲链表)
buddy_split:
    push rbp
    mov rbp, rsp
    
    mov [rbp-8], rdi
    
    ; 检查是否是最大阶
    movzx rax, byte [rdi + buddy_block.order]
    cmp al, BUDDY_MIN_ORDER
    jle .cannot_split
    
    ; 计算 buddy 地址
    mov rax, [rbp-8]
    movzx rcx, byte [rax + buddy_block.order]
    mov rdx, 1
    shl rdx, cl                     ; block_size = 2^order
    shr rdx, 1                      ; /2 = buddy offset
    
    mov rbx, rax
    add rbx, rdx                    ; buddy = addr + block_size/2
    
    ; 初始化 buddy
    dec byte [rbx + buddy_block.order]
    mov byte [rbx + buddy_block.is_free], 1
    
    ; 添加 buddy 到空闲链表
    movzx rcx, byte [rbx + buddy_block.order]
    sub cl, BUDDY_MIN_ORDER
    mov qword [rbx + buddy_block.next], 0
    mov qword [rbx + buddy_block.prev], 0
    
    ; 检查链表是否为空
    mov rdx, [free_lists + rcx * 8]
    test rdx, rdx
    jz .list_empty
    
    ; 插入到链表头
    mov [rbx + buddy_block.next], rdx
    mov qword [rdx + buddy_block.prev], rbx
    
.list_empty:
    mov [free_lists + rcx * 8], rbx
    
    ; 返回低阶块 (原始块)
    mov rax, [rbp-8]
    dec byte [rax + buddy_block.order]
    
    leave
    ret
    
.cannot_split:
    xor rax, rax
    leave
    ret

; buddy_alloc_header - 分配 buffer header
; 输出: rax = header 指针
buddy_alloc_header:
    push rdi
    
    mov rdi, conn_buffer_size
    call chymterm_alloc
    test rax, rax
    jz .fail
    
    ; 初始化
    mov qword [rax + conn_buffer.size], 0
    mov qword [rax + conn_buffer.used], 0
    mov qword [rax + conn_buffer.data], 0
    mov qword [rax + conn_buffer.next], 0
    
.fail:
    pop rdi
    ret

; ============================================================
;                   释放函数
; ============================================================

; chymterm_free - Buddy 释放
; 输入: rdi = 指针
chymterm_free:
    push rbp
    mov rbp, rsp
    
    test rdi, rdi
    jz .done
    
    ; 标记为空闲
    mov byte [rdi + buddy_block.is_free], 1
    
    ; 添加到空闲链表
    movzx rax, byte [rdi + buddy_block.order]
    sub al, BUDDY_MIN_ORDER
    push rax
    
    mov qword [rdi + buddy_block.next], 0
    mov qword [rdi + buddy_block.prev], 0
    
    pop rcx
    mov rdx, [free_lists + rcx * 8]
    test rdx, rdx
    jnz .list_not_empty
    
    mov [free_lists + rcx * 8], rdi
    jmp .merge_attempt
    
.list_not_empty:
    mov [rdi + buddy_block.next], rdx
    mov qword [rdx + buddy_block.prev], rdi
    mov [free_lists + rcx * 8], rdi
    
.merge_attempt:
    ; 尝试与 buddy 合并
    call buddy_merge
    test rax, rax
    jz .done
    
    ; 递归合并
.merge_loop:
    call buddy_try_merge
    test rax, rax
    jnz .merge_loop
    
    ; 更新统计
    dec qword [buddy_used]
    
.done:
    leave
    ret

; chymterm_free_buffer - 释放缓冲区
; 输入: rdi = buffer header 指针
chymterm_free:
    push rbp
    mov rbp, rsp
    
    test rdi, rdi
    jz .done
    
    ; 释放数据区
    mov rsi, [rdi + conn_buffer.data]
    test rsi, rsi
    jnz .free_data
    
    ; 释放 header
    mov rdi, [rdi + conn_buffer.size]      ; 借用 size 存 header 大小
    call chymterm_free
    jmp .done
    
.free_data:
    mov rdi, rsi
    call chymterm_free
    
    ; 释放 header
    mov rdi, [rbp-8]
    mov edi, conn_buffer_size
    call chymterm_free
    
.done:
    leave
    ret

; buddy_merge - 尝试合并
; 输入: rdi = 块指针
; 输出: rax = 合并后的块或 NULL
buddy_merge:
    push rbp
    mov rbp, rsp
    
    mov [rbp-8], rdi
    
    ; 获取 buddy 地址
    mov rax, [rbp-8]
    movzx rcx, byte [rax + buddy_block.order]
    mov rdx, 1
    shl rdx, cl
    mov rsi, rdx                     ; block_size
    shr rdx, 1                       ; half = block_size / 2
    
    ; 判断是低地址块还是高地址块
    mov rbx, rax
    and rbx, rdx
    cmp rbx, 0
    je .is_low
    
    ; 高地址块，buddy 是低地址
    sub rax, rdx
    jmp .check_buddy
    
.is_low:
    mov rax, [rbp-8]
    add rax, rdx
    
.check_buddy:
    ; 检查 buddy 是否空闲
    cmp byte [rax + buddy_block.is_free], 1
    jne .cannot_merge
    
    ; 检查 buddy 阶数是否相同
    movzx rbx, byte [rax + buddy_block.order]
    movzx rcx, byte [rbp-8 + buddy_block.order]
    cmp rbx, rcx
    jne .cannot_merge
    
    ; 合并：从空闲链表移除 buddy
    mov rcx, [rax + buddy_block.next]
    mov rdx, [rax + buddy_block.prev]
    test rcx, rcx
    jnz .buddy_has_next
    movzx rbx, byte [rax + buddy_block.order]
    sub bl, BUDDY_MIN_ORDER
    mov [free_lists + rbx * 8], rcx
    jmp .remove_buddy_done
.buddy_has_next:
    test rdx, rdx
    jnz .buddy_has_both
    mov [rcx + buddy_block.prev], 0
    jmp .remove_buddy_done
.buddy_has_both:
    mov [rcx + buddy_block.prev], rdx
    mov [rdx + buddy_block.next], rcx
.remove_buddy_done:
    
    ; 提升阶数
    mov rax, [rbp-8]
    movzx rcx, byte [rax + buddy_block.order]
    inc byte [rax + buddy_block.order]
    
    ; 如果原块是低地址，rax 已经指向合并后的块
    ; 如果原块是高地址，需要返回低地址
    mov rbx, [rbp-8]
    and rbx, rdx                     ; rdx 仍然是 half
    cmp rbx, 0
    jne .return_result
    mov rax, [rbp-8]
    sub rax, rdx
    jmp .return_result
    
.cannot_merge:
    xor rax, rax
    
.return_result:
    leave
    ret

; buddy_try_merge - 尝试合并当前块
; 输入: rdi = 块指针
; 输出: rax = 合并后的块或 NULL
buddy_try_merge:
    call buddy_merge
    ret

; ============================================================
;                   重分配
; ============================================================

; chymterm_realloc - 重新分配
; 输入: rdi = 原指针, rsi = 新大小
; 输出: rax = 新指针
chymterm_realloc:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    
    ; 如果原指针为空，直接分配
    test rdi, rdi
    jz .alloc_new
    
    ; 分配新内存
    mov rdi, [rbp-16]
    call chymterm_alloc
    test rax, rax
    jz .fail
    mov [rbp-24], rax
    
    ; 复制数据 (取新旧大小的较小值)
    ; TODO: 获取原大小
    
    ; 释放原内存
    mov rdi, [rbp-8]
    call chymterm_free
    
    mov rax, [rbp-24]
    jmp .done
    
.alloc_new:
    mov rdi, [rbp-16]
    call chymterm_alloc
    jmp .done
    
.fail:
    xor rax, rax
    
.done:
    leave
    ret

; ============================================================
;                   统计信息
; ============================================================

; chymterm_mem_stats - 获取内存统计
; 输出: rax = 已使用块数, rdx = 总共块数
chymterm_mem_stats:
    push rcx
    
    mov rax, [buddy_used]
    mov rdx, 4096                    ; 假设最大 16MB / 4KB = 4096 块
    
    pop rcx
    ret

; chymterm_buffer_pool_stats - 获取 buffer pool 统计
; 输出: rax = small, rdx = medium, rcx = large
chymterm_buffer_pool_stats:
    push rbx
    
    lea rbx, [buffer_pool_data]
    
    mov rax, [rbx + buffer_pool.small_buffers]
    mov rdx, [rbx + buffer_pool.medium_buffers]
    mov rcx, [rbx + buffer_pool.large_buffers]
    
    pop rbx
    ret
