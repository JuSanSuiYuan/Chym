; chymSh Memory Manager
; Architecture: Radix Tree (small <256B) + SLUB (medium 256B-32KB)
; Version: 2026.3.12

%define MEM_ZONE0_START     0x10000000    ; Radix Tree Zone: 256MB
%define MEM_ZONE0_SIZE      0x10000000
%define MEM_ZONE1_START     0x20000000    ; SLUB Zone: 256MB
%define MEM_ZONE1_SIZE      0x10000000
%define MEM_ZONE2_START     0x30000000    ; Buddy Zone: 512MB
%define MEM_ZONE2_SIZE      0x20000000

%define PAGE_SIZE           4096
%define MAX_RADIX_ORDER     3             ; 256^3 = 16MB per slot
%define RADIX_BRANCH        256           ; 8 bits per level

%define SLAB_SIZE           4096
%define MAX_SIZE_CLASS      8             ; 8 size classes

; Size classes (bytes)
%define SC_256     256
%define SC_512     512
%define SC_1K      1024
%define SC_2K      2048
%define SC_4K      4096
%define SC_8K      8192
%define SC_16K     16384
%define SC_32K     32768

; Allocation types
%define ALLOC_TOKEN        1
%define ALLOC_AST          2
%define ALLOC_STRING       3
%define ALLOC_BUFFER       4

; ============================================================
;                   数据结构定义
; ============================================================

struc radix_node
    .entries:   dq RADIX_BRANCH
    .count:     dq 0
ends

struc page_info
    .zone:      dd 0
    .order:     dd 0
    .refcount:  dd 0
    .flags:     dd 0
    .padding:   dq 0
ends

struc slab_header
    .cache:     dq 0
    .inuse:     dq 0
    .free:      dq 0
    .freelist:  dq 0
    .page_addr: dq 0
ends

struc cache_descriptor
    .name:          dq 0
    .object_size:   dd 0
    .page_count:    dd 0
    .slabs_partial: dq 0
    .slabs_free:    dq 0
    .slabs_full:    dq 0
    .active:        dq 0
    .total:         dq 0
ends

; ============================================================
;                   全局变量
; ============================================================

section .data

mem_manager_init:
    db 0

zone0_page_bitmap:
    times 65536 db 0          ; 256MB / 4KB / 8 = 65536 bytes

zone0_allocated:
    dq 0

zone1_allocated:
    dq 0

zone2_allocated:
    dq 0

; Size class caches (8 classes)
size_class_cache:
    ; SC_256
    dq 0                       ; name
    dd SC_256                   ; object_size
    dd 16                      ; objects per slab (4096/256)
    dq 0                       ; slabs_partial
    dq 0                       ; slabs_free
    dq 0                       ; slabs_full
    dq 0                       ; active
    dq 0                       ; total
    
    ; SC_512
    dq 0
    dd SC_512
    dd 8
    dq 0
    dq 0
    dq 0
    dq 0
    dq 0
    
    ; SC_1K
    dq 0
    dd SC_1K
    dd 4
    dq 0
    dq 0
    dq 0
    dq 0
    dq 0
    
    ; SC_2K
    dq 0
    dd SC_2K
    dd 2
    dq 0
    dq 0
    dq 0
    dq 0
    dq 0
    
    ; SC_4K
    dq 0
    dd SC_4K
    dd 1
    dq 0
    dq 0
    dq 0
    dq 0
    dq 0
    
    ; SC_8K
    dq 0
    dd SC_8K
    dd 1
    dq 0
    dq 0
    dq 0
    dq 0
    dq 0
    
    ; SC_16K
    dq 0
    dd SC_16K
    dd 1
    dq 0
    dq 0
    dq 0
    dq 0
    dq 0
    
    ; SC_32K
    dq 0
    dd SC_32K
    dd 1
    dq 0
    dq 0
    dq 0
    dq 0
    dq 0

size_class_count:
    dd MAX_SIZE_CLASS

; ============================================================
;                   导出函数
; ============================================================

section .text

global chym_mem_init
global chym_alloc
global chym_free
global chym_alloc_token
global chym_alloc_ast
global chym_alloc_string
global chym_alloc_buffer
global chym_mem_stats

; ============================================================
;                   初始化
; ============================================================

chym_mem_init:
    push rax
    push rcx
    push rdx
    
    mov byte [mem_manager_init], 1
    
    ; 初始化 zone0 bitmap (全部清零 = 全部空闲)
    xor rax, rax
    mov rcx, 65536
    mov rdi, zone0_page_bitmap
    rep stosb
    
    ; 初始化分配计数器
    mov qword [zone0_allocated], 0
    mov qword [zone1_allocated], 0
    mov qword [zone2_allocated], 0
    
    pop rdx
    pop rcx
    pop rax
    ret

; ============================================================
;                   统一分配接口
; ============================================================

; chym_alloc - 统一分配接口
; 输入: rdi = 大小, esi = 类型 (ALLOC_*)
; 输出: rax = 指针或 NULL
chym_alloc:
    push rbp
    mov rbp, rsp
    
    cmp esi, ALLOC_TOKEN
    je .alloc_token
    
    cmp esi, ALLOC_AST
    je .alloc_ast
    
    cmp esi, ALLOC_STRING
    je .alloc_string
    
    cmp esi, ALLOC_BUFFER
    je .alloc_buffer
    
    jmp .alloc_default

.alloc_token:
    call chym_alloc_token
    jmp .done

.alloc_ast:
    call chym_alloc_ast
    jmp .done

.alloc_string:
    call chym_alloc_string
    jmp .done

.alloc_buffer:
    call chym_alloc_buffer
    jmp .done

.alloc_default:
    call chym_alloc_small
    jmp .done

.done:
    leave
    ret

; ============================================================
;                   Radix Tree 内存池 (Zone 0)
;                   用于小对象 < 256B
; ============================================================

; chym_alloc_token - 分配 Token 对象 (16 字节)
; 输出: rax = 指针
chym_alloc_token:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    
    mov [rbp-8], rdi
    
    ; 分配一个 4KB 页面
    call radix_alloc_page
    test rax, rax
    jz .fail
    
    ; 返回页面内偏移 (token 放在页面开头)
    mov qword [rax], 0
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; radix_alloc_page - 从 Radix Tree 分配 4KB 页面
; 输出: rax = 页面地址或 NULL
radix_alloc_page:
    push rbx
    push rcx
    push rdx
    
    ; 查找空闲页面
    mov rdi, zone0_page_bitmap
    mov rsi, 65536
    call bitmap_find_zero
    cmp rax, -1
    je .fail
    
    ; 标记页面为已用
    call bitmap_set
    inc qword [zone0_allocated]
    
    ; 计算页面地址
    shl rax, 12                    ; page_num * 4096
    add rax, MEM_ZONE0_START
    jmp .done
    
.fail:
    xor rax, rax
    
.done:
    pop rdx
    pop rcx
    pop rbx
    ret

; radix_free_page - 释放页面回 Radix Tree
; 输入: rdi = 页面地址
radix_free_page:
    push rax
    push rdx
    
    ; 计算页面号
    sub rdi, MEM_ZONE0_START
    shr rdi, 12
    
    ; 清除 bitmap
    mov rdx, 1
    shl rdx, cl
    not rdx
    and [zone0_page_bitmap + rdi / 8], dl
    
    dec qword [zone0_allocated]
    
    pop rdx
    pop rax
    ret

; bitmap_find_zero - 查找第一个零位
; 输入: rdi = bitmap 指针, rsi = bit 数量
; 输出: rax = bit 索引或 -1
bitmap_find_zero:
    push rbx
    push rcx
    push rdx
    
    xor rbx, rbx                    ; byte index
    
.loop:
    cmp rbx, rsi
    jge .not_found
    
    movzx rax, byte [rdi + rbx]
    not al                          ; 取反，0 变成 1
    cmp al, 0
    je .next_byte
    
    ; 在这个字节中找 1 的位置 (原数据中的 0)
    mov rcx, 0
.bit_loop:
    bt rax, rcx
    jc .found
    
    inc rcx
    cmp rcx, 8
    jl .bit_loop
    
.next_byte:
    inc rbx
    jmp .loop
    
.found:
    imul rbx, 8
    add rax, rbx
    jmp .done
    
.not_found:
    mov rax, -1
    
.done:
    pop rdx
    pop rcx
    pop rbx
    ret

; bitmap_set - 设置位
; 输入: rax = bit 索引
bitmap_set:
    push rbx
    push rdx
    
    mov rbx, rax
    mov rdx, 1
    shl rdx, cl
    or [zone0_page_bitmap + rbx / 8], dl
    
    pop rdx
    pop rbx
    ret

; ============================================================
;                   SLUB 分配器 (Zone 1)
;                   用于中等对象 256B - 32KB
; ============================================================

; chym_alloc_ast - 分配 AST 节点 (32 字节)
; 输出: rax = 指针
chym_alloc_ast:
    push rbp
    mov rbp, rsp
    
    mov edi, SC_1K                   ; AST 使用 1KB size class
    call slub_alloc_sizeclass
    test rax, rax
    jz .fail
    
    ; 初始化 AST 节点
    mov qword [rax], 0
    mov qword [rax + 8], 0
    mov qword [rax + 16], 0
    mov dword [rax + 24], 0
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; chym_alloc_string - 分配字符串 (64 字节)
; 输出: rax = 指针
chym_alloc_string:
    push rbp
    mov rbp, rsp
    
    mov edi, SC_1K                   ; 字符串使用 1KB size class
    call slub_alloc_sizeclass
    test rax, rax
    jz .fail
    
    ; 初始化字符串头
    mov qword [rax], 0               ; data ptr
    mov dword [rax + 8], 0           ; length
    mov dword [rax + 12], 0          ; capacity
    mov qword [rax + 16], 0          ; hash
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; chym_alloc_small - 分配小对象 (自动选择 size class)
; 输入: rdi = 大小
; 输出: rax = 指针
chym_alloc_small:
    push rbp
    mov rbp, rsp
    
    mov esi, edi                      ; 保存大小
    call size_class_of
    mov edi, eax
    call slub_alloc_sizeclass
    test rax, rax
    jz .fail
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; size_class_of - 获取大小对应的 size class
; 输入: edi = 实际大小
; 输出: eax = size class 大小
size_class_of:
    cmp edi, 256
    jle .ret_256
    cmp edi, 512
    jle .ret_512
    cmp edi, 1024
    jle .ret_1k
    cmp edi, 2048
    jle .ret_2k
    cmp edi, 4096
    jle .ret_4k
    cmp edi, 8192
    jle .ret_8k
    cmp edi, 16384
    jle .ret_16k
    jmp .ret_32k

.ret_256:
    mov eax, SC_256
    ret
.ret_512:
    mov eax, SC_512
    ret
.ret_1k:
    mov eax, SC_1K
    ret
.ret_2k:
    mov eax, SC_2K
    ret
.ret_4k:
    mov eax, SC_4K
    ret
.ret_8k:
    mov eax, SC_8K
    ret
.ret_16k:
    mov eax, SC_16K
    ret
.ret_32k:
    mov eax, SC_32K
    ret

; slub_alloc_sizeclass - 从指定 size class 分配
; 输入: edi = size class 大小
; 输出: rax = 指针
slub_alloc_sizeclass:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    mov [rbp-8], edi                  ; 保存 size class
    
    ; 查找对应的 cache
    call find_cache_by_size
    test rax, rax
    jz .fail
    mov [rbp-16], rax                  ; cache 指针
    
.check_free_slab:
    mov rax, [rbp-16]
    mov rax, [rax + cache_descriptor.slabs_free]
    test rax, rax
    jnz .alloc_from_slab
    
.check_partial_slab:
    mov rax, [rbp-16]
    mov rax, [rax + cache_descriptor.slabs_partial]
    test rax, rax
    jnz .alloc_from_slab
    
.create_new_slab:
    mov rax, [rbp-16]
    mov edi, [rax + cache_descriptor.object_size]
    call slub_create_slab
    test rax, rax
    jz .fail
    mov [rbp-24], rax
    
.alloc_from_slab:
    mov rax, [rbp-24]
    test rax, rax
    jz .check_free_slab
    
    ; 从 slab freelist 分配对象
    mov rsi, [rax + slab_header.freelist]
    test rsi, rsi
    jz .fail
    
    mov rcx, [rsi]                    ; 下一个空闲对象
    mov [rax + slab_header.freelist], rcx
    
    inc qword [rax + slab_header.inuse]
    mov rdx, [rbp-16]
    inc qword [rdx + cache_descriptor.active]
    
    mov rax, rsi
    jmp .done
    
.fail:
    xor rax, rax
    jmp .done
    
.done:
    leave
    ret

; find_cache_by_size - 查找对应大小的 cache
; 输入: edi = 大小
; 输出: rax = cache 指针
find_cache_by_size:
    push rcx
    push rdx
    
    lea rax, [size_class_cache]
    mov ecx, [size_class_count]
    
.loop:
    dec ecx
    js .not_found
    
    mov edx, [rax + rcx * 8 + cache_descriptor.object_size]
    cmp edx, edi
    jge .found
    
    jmp .loop
    
.not_found:
    xor rax, rax
    jmp .done
    
.found:
    imul rcx, 8
    lea rax, [size_class_cache + rcx]
    
.done:
    pop rdx
    pop rcx
    ret

; slub_create_slab - 创建新的 slab
; 输入: rdi = cache 指针
; 输出: rax = slab 指针
slub_create_slab:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    mov [rbp-8], rdi
    
    ; 分配一个 4KB 页面
    call zone1_alloc_page
    test rax, rax
    jz .fail
    mov [rbp-16], rax
    
    ; 初始化 slab header
    mov rdi, [rbp-8]
    mov qword [rax + slab_header.cache], rdi
    
    mov edi, [rdi + cache_descriptor.page_count]
    mov qword [rax + slab_header.inuse], 0
    mov qword [rax + slab_header.free], rdi
    
    ; 计算 freelist 位置 (slab 开头)
    lea rsi, [rax + slab_header_size]
    mov [rax + slab_header.freelist], rsi
    
    ; 初始化 freelist 链表
    mov rdi, [rbp-8]
    mov ebx, [rdi + cache_descriptor.object_size]
    mov rcx, [rdi + cache_descriptor.page_count]
    
    mov rdx, [rbp-16]                ; 当前对象
    add rdx, slab_header_size
    
.init_freelist:
    mov rdi, rdx
    add rdi, rbx                     ; 下一个对象位置
    cmp rdi, [rbp-16]
    add rdi, SLAB_SIZE
    jge .freelist_end
    
    mov [rdx], rdi                   ; 当前->next = 下一个
    mov rdx, rdi
    jmp .init_freelist
    
.freelist_end:
    xor rdi, rdi
    mov [rdx], rdi                   ; 最后一个->next = NULL
    
    ; 添加到 cache 的 free list
    mov rax, [rbp-8]
    mov rdx, [rbp-16]
    mov rcx, [rax + cache_descriptor.slabs_free]
    mov [rdx + slab_header.next], rcx
    mov [rax + cache_descriptor.slabs_free], rdx
    
    ; 更新统计
    mov rax, [rbp-8]
    mov rdx, [rbp-16]
    add qword [rax + cache_descriptor.total], 1
    
    mov rax, [rbp-16]
    jmp .done
    
.fail:
    xor rax, rax
    
.done:
    leave
    ret

; zone1_alloc_page - 分配 Zone1 页面
; 输出: rax = 页面地址
zone1_alloc_page:
    push rdx
    
    mov rax, MEM_ZONE1_START
    add rax, [zone1_allocated]
    add qword [zone1_allocated], PAGE_SIZE
    
    pop rdx
    ret

; ============================================================
;                   Buddy 分配器 (Zone 2)
;                   用于大对象 > 32KB
; ============================================================

; chym_alloc_buffer - 分配大缓冲区
; 输入: rdi = 大小
; 输出: rax = 指针
chym_alloc_buffer:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    
    mov [rbp-8], edi
    
    ; 计算需要的阶
    mov eax, edi
    bsr eax, eax
    cmp eax, 15
    jl .use_min_order
    jmp .use_calculated
    
.use_min_order:
    mov eax, 15
    
.use_calculated:
    mov [rbp-16], eax
    
    ; 查找或分配对应阶的块
    call buddy_alloc_order
    test rax, rax
    jz .fail
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; buddy_alloc_order - 分配指定阶的块
; 输入: eax = 阶数 (15=32KB, 16=64KB)
; 输出: rax = 块地址
buddy_alloc_order:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    mov [rbp-8], eax
    
    ; 检查 free list
    shl eax, 3
    add rax, zone2_free_lists
    mov rax, [rax]
    test rax, rax
    jnz .found
    
    ; 尝试更高阶
    mov ecx, [rbp-8]
.try_higher:
    inc ecx
    cmp ecx, 16
    jg .alloc_new
    
    shl rcx, 3
    add rcx, zone2_free_lists
    mov rcx, [rcx]
    test rcx, rcx
    jz .try_higher
    
    ; 找到高阶块，需要分裂
    mov [rbp-16], ecx
    
.split:
    dec eax
    cmp eax, 15
    jl .fail
    
    ; 分裂并添加 buddy 到 free list
    ; TODO: 实现真正的分裂逻辑
    
    jmp .split
    
.found:
    ; 从 free list 取出
    mov rcx, [rax + slab_header.next]
    shl rdx, 3
    add rdx, zone2_free_lists
    mov [rdx], rcx
    
    jmp .done
    
.alloc_new:
    ; 分配新块
    mov rax, MEM_ZONE2_START
    add rax, [zone2_allocated]
    add qword [zone2_allocated], 65536
    
    jmp .done
    
.fail:
    xor rax, rax
    
.done:
    leave
    ret

zone2_free_lists:
    times 17 dq 0                     ; orders 0-16

; ============================================================
;                   统一释放接口
; ============================================================

; chym_free - 统一释放接口
; 输入: rdi = 指针, esi = 类型
chym_free:
    push rbp
    mov rbp, rsp
    
    cmp esi, ALLOC_TOKEN
    je .free_token
    
    cmp esi, ALLOC_AST
    je .free_ast
    
    cmp esi, ALLOC_STRING
    je .free_string
    
    cmp esi, ALLOC_BUFFER
    je .free_buffer
    
    leave
    ret

.free_token:
    call radix_free_page
    leave
    ret

.free_ast:
    ; AST 释放回 SLUB (简化处理)
    leave
    ret

.free_string:
    ; 字符串释放回 SLUB (简化处理)
    leave
    ret

.free_buffer:
    ; TODO: Buddy 释放
    leave
    ret

; ============================================================
;                   统计信息
; ============================================================

; chym_mem_stats - 获取内存统计
; 输出: rax = zone0 allocated, rdx = zone1 allocated, rcx = zone2 allocated
chym_mem_stats:
    push rax
    push rdx
    push rcx
    
    mov rax, [zone0_allocated]
    mov rdx, [zone1_allocated]
    mov rcx, [zone2_allocated]
    
    pop r8
    pop r9
    pop r10
    ret
