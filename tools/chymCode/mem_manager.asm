; chymCode Memory Manager
; Architecture: jemalloc-style (Multi-thread arenas + Tcache)
; Version: 2026.3.12

%define JEMALLOC_ARENA_COUNT    4        ; CPU cores * 2
%define TCACHE_HELP_COUNT       64       ; Per-thread cache slots
%define BIN_COUNT               32        ; Size classes

; Size classes (jemalloc-style, in 16-byte increments up to 1KB, then larger steps)
%define BIN_SMALL_MAX    1032           ; 1032 = max small bin
%define SC_LG_QUANTUM    4              ; 16 bytes

; Size class array (32 classes)
; Format: size, batch, prealloc size
size_classes:
    ; Small bins (16-byte increments)
    dd 16,    16,     256      ; 16 bytes, batch 16, prealloc 256
    dd 32,    16,     512
    dd 48,    16,     768
    dd 64,    16,     1024
    dd 80,    16,     1280
    dd 96,    16,     1536
    dd 112,   16,     1792
    dd 128,   16,     2048
    dd 144,   16,     2304
    dd 160,   16,     2560
    dd 176,   16,     2816
    dd 192,   16,     3072
    dd 208,   16,     3328
    dd 224,   16,     3584
    dd 240,   16,     3840
    dd 256,   16,     4096
    
    ; Medium bins (32-byte increments)
    dd 288,   8,      4608
    dd 320,   8,      5120
    dd 352,   8,      5632
    dd 384,   8,      6144
    dd 416,   8,      6656
    dd 448,   8,      7168
    dd 480,   8,      7680
    dd 512,   8,      8192
    
    ; Large bins (4096-byte increments)
    dd 1024,  4,      12288
    dd 2048,  4,      16384
    dd 3072,  4,      24576
    dd 4096,  1,      32768
    dd 8192,  1,      65536
    dd 12288, 1,      98304
    dd 16384, 1,      131072
    dd 32768, 1,      262144

; ============================================================
;                   数据结构定义
; ============================================================

; Thread cache entry
struc tcache_entry
    .ptr:           dq 0
    .size:          dd 0
ends

; Thread cache (per-thread)
struc tcache
    .thread_id:     dq 0
    .prof_active:   db 0
    .fill_count:    db 0
    .dallocs:       dq 0
    .alloc_count:   dq 0
    .entries:       dq TCACHE_HELP_COUNT     ; tcache_entry array
ends

; Extent (memory region)
struc extent
    .e_addr:        dq 0
    .e_size:        dq 0
    .e_prev:        dq 0
    .e_next:        dq 0
    .e_arena:       dq 0
    .e_slab_prev:   dq 0
    .e_slab_next:   dq 0
    .e_freelist:    dq 0
    .e_free_info:   dq 0
    .e_szind:       dw 0
    .e_state:       db 0
    .e_prof_tctx_p: dq 0
ends

; Extent state
%define EXTENT_STATE_HEAD    0
%define EXTENT_STATE_HALF    1
%define EXTENT_STATE_PESS    2
%define EXTENT_STATE_FREE    3

; Bin (size class)
struc bin
    .lock:          dq 0
    .slab_cur:      dq 0
    .slab_default:  dq 0
    .nfree:         dq 0
    .reg0_offset:   dq 0
    .reg_interval:  dq 0
    .size_class:    dd 0
    .nregs:         dd 0
ends

; Arena
struc arena
    .mutex:                 dq 0
    .mutex_prof_data:      dq 0
    .dallocs:              dq 0
    .allocm:               dq 0
    .dallocm:              dq 0
    .ndalloc:              dq 0
    .nmalloc:              dq 0
    .mapped:               dq 0
    .purge_approx:         dq 0
    
    ; Bins
    .bins:                 dq BIN_COUNT * bin_size
    
    ; Extent hooks
    .extent_avail:         dq 0
    .extent_szadad:        dq 0
    .extent_hooks:         dq 0
    
    ; Stats
    .stats:                dq arena_stats_size
ends

; Arena stats
struc arena_stats
    .allocated_large:       dq 0
    .nmalloc_large:        dq 0
    .ndalloc_large:        dq 0
    .nrequests_large:      dq 0
    .lruns_first:          dq 0
ends

; ============================================================
;                   全局变量
; ============================================================

section .data

code_mem_init:
    db 0

code_base_addr:
    dq 0x40000000           ; 1GB base

code_mapped_size:
    dq 0

; Arena 数组 (per CPU)
arenas:
    times JEMALLOC_ARENA_COUNT * arena_size db 0

; Thread-local tcache
thread_local_tcache:
    dq 0

; Global lock for shared structures
global_mutex:
    dq 0

; ============================================================
;                   导出函数
; ============================================================

section .text

global chymcode_mem_init
global chymcode_alloc
global chymcode_alloc_large
global chymcode_free
global chymcode_tcache_alloc
global chymcode_tcache_free
global chymcode_thread_init
global chymcode_mem_stats

; ============================================================
;                   初始化
; ============================================================

chymcode_mem_init:
    push rax
    push rcx
    push rdx
    
    mov byte [code_mem_init], 1
    
    ; 初始化 arenas
    xor rcx, rcx
.init_arenas:
    cmp rcx, JEMALLOC_ARENA_COUNT
    jge .init_done
    
    lea rdi, [arenas + rcx * arena_size]
    call arena_init
    
    inc rcx
    jmp .init_arenas
    
.init_done:
    ; 初始化 thread local tcache
    call tcache_init
    mov [thread_local_tcache], rax
    
    pop rdx
    pop rcx
    pop rax
    ret

; arena_init - 初始化 arena
; 输入: rdi = arena 指针
arena_init:
    push rax
    push rcx
    push rdx
    
    ; 初始化 mutex
    mov qword [rdi + arena.mutex], 0
    
    ; 初始化 stats
    lea rdx, [rdi + arena.stats]
    mov qword [rdx + arena_stats.allocated_large], 0
    mov qword [rdx + arena_stats.nmalloc_large], 0
    mov qword [rdx + arena_stats.ndalloc_large], 0
    
    ; 初始化每个 bin
    xor rcx, rcx
.init_bins:
    cmp rcx, BIN_COUNT
    jge .done
    
    lea rax, [rdi + arena.bins + rcx * bin_size]
    
    ; 计算 size class
    imul rdx, rcx, 3
    mov edx, [size_classes + rdx * 4]
    mov [rax + bin.size_class], edx
    
    ; 计算每个 slab 的对象数
    mov eax, 4096
    xor edx, edx
    div dword [rax + bin.size_class]
    mov [rax + bin.nregs], eax
    
    inc rcx
    jmp .init_bins
    
.done:
    pop rdx
    pop rcx
    pop rax
    ret

; tcache_init - 初始化 thread cache
tcache_init:
    push rdi
    
    mov rdi, TCACHE_HELP_COUNT * tcache_entry_size + tcache_size
    call chymcode_sys_alloc
    test rax, rax
    jz .fail
    
    ; 初始化 tcache
    mov qword [rax + tcache.thread_id], 0
    mov byte [rax + tcache.prof_active], 0
    mov byte [rax + tcache.fill_count], 0
    mov qword [rax + tcache.dallocs], 0
    mov qword [rax + tcache.alloc_count], 0
    
    ; 清空 entries
    xor rcx, rcx
    mov rdi, rax
    add rdi, tcache.entries
.init_entries:
    cmp rcx, TCACHE_HELP_COUNT
    jge .done
    mov qword [rdi], 0
    mov dword [rdi + 8], 0
    add rdi, tcache_entry_size
    inc rcx
    jmp .init_entries
    
.done:
    pop rdi
    ret
    
.fail:
    xor rax, rax
    ret

; ============================================================
;                   主分配函数
; ============================================================

; chymcode_alloc - 主分配函数
; 输入: rdi = 大小
; 输出: rax = 指针
chymcode_alloc:
    push rbp
    mov rbp, rsp
    
    ; 大对象直接用 large alloc
    cmp rdi, BIN_SMALL_MAX
    jg .alloc_large
    
    ; 小对象用 tcache
    call chymcode_tcache_alloc
    test rax, rax
    jnz .done
    
    ; tcache miss，从 arena 分配
    call arena_alloc
    
.done:
    leave
    ret

.alloc_large:
    call chymcode_alloc_large
    jmp .done

; chymcode_tcache_alloc - 从 thread cache 分配
; 输入: rdi = 大小
; 输出: rax = 指针
chymcode_tcache_alloc:
    push rbx
    push rcx
    push rdx
    
    mov [rbp-8], rdi
    
    ; 获取 tcache
    mov rbx, [thread_local_tcache]
    test rbx, rbx
    jz .tcache_miss
    
    ; 计算 size class index
    mov eax, edi
    sub eax, 1
    shr eax, 4                      ; 除以 16
    cmp eax, BIN_COUNT
    jge .tcache_miss
    
    ; 检查 tcache entry 是否有可用对象
    imul rax, tcache_entry_size
    add rax, rbx
    add rax, tcache.entries
    
    mov rcx, [rax + tcache_entry.ptr]
    test rcx, rcx
    jz .tcache_miss
    
    ; 弹出一个对象
    dec byte [rbx + tcache.fill_count]
    mov rdx, [rcx]                   ; 下一个对象
    mov [rax + tcache_entry.ptr], rdx
    
    inc qword [rbx + tcache.alloc_count]
    mov rax, rcx
    jmp .done
    
.tcache_miss:
    ; tcache miss，从 arena 填充
    call tcache_fill
    test rax, rax
    jz .fail
    jmp .done
    
.fail:
    xor rax, rax
    
.done:
    pop rdx
    pop rcx
    pop rbx
    leave
    ret

; tcache_fill - 填充 tcache
; 输入: rdi = size class index
; 输出: rax = 分配的对象
tcache_fill:
    push rbx
    push rcx
    push rdx
    
    mov [rbp-16], edi
    
    ; 获取 arena
    mov rax, [thread_local_tcache]
    mov rbx, [rax + tcache.thread_id]
    and rbx, (JEMALLOC_ARENA_COUNT - 1)
    imul rbx, arena_size
    add rbx, arenas
    
    ; 从 bin 获取对象
    mov rcx, [rbp-16]
    lea rcx, [rbx + arena.bins + rcx * bin_size]
    
    call bin_alloc
    test rax, rax
    jz .fail
    
    ; 放入 tcache (只放一个，其余的放回)
    mov rdx, [thread_local_tcache]
    imul rcx, tcache_entry_size
    add rcx, rdx
    add rcx, tcache.entries
    
    mov [rcx + tcache_entry.ptr], rax
    mov byte [rdx + tcache.fill_count], 1
    
    jmp .done
    
.fail:
    xor rax, rax
    
.done:
    pop rdx
    pop rcx
    pop rbx
    ret

; chymcode_alloc_large - 大对象分配
; 输入: rdi = 大小
; 输出: rax = 指针
chymcode_alloc_large:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    
    mov [rbp-8], rdi
    
    ; 对齐到页面
    mov rax, rdi
    add rax, 4095
    and rax, -4096
    mov [rbp-16], rax
    
    ; 分配内存
    mov rdi, rax
    call chymcode_sys_alloc
    test rax, rax
    jz .fail
    
    ; 更新 arena stats
    mov rbx, arenas                 ; 默认用 arena 0
    add qword [rbx + arena.stats + arena_stats.nmalloc_large], 1
    add qword [rbx + arena.stats + arena_stats.nrequests_large], 1
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; bin_alloc - 从 bin 分配
; 输入: rdi = bin 指针
; 输出: rax = 对象指针
bin_alloc:
    push rbp
    mov rbp, rsp
    
    ; 检查 slab 是否有空闲
    mov rax, [rdi + bin.nfree]
    test rax, rax
    jnz .alloc_from_slab
    
    ; 需要新 slab
    call bin_new_slab
    test rax, rax
    jz .fail
    
.alloc_from_slab:
    dec qword [rdi + bin.nfree]
    
    ; 计算对象位置
    mov rcx, [rdi + bin.slab_cur]
    mov rdx, [rdi + bin.reg0_offset]
    mov r8, [rdi + bin.reg_interval]
    
    mov rax, rcx
    add rax, rdx
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; bin_new_slab - 分配新 slab
; 输入: rdi = bin 指针
; 输出: rax = slab 地址
bin_new_slab:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    
    mov [rbp-8], rdi
    
    ; 分配 4KB 页面
    mov rdi, 4096
    call chymcode_sys_alloc
    test rax, rax
    jz .fail
    mov [rbp-16], rax
    
    ; 初始化 bin
    mov rdi, [rbp-8]
    mov qword [rdi + bin.slab_cur], rax
    mov qword [rdi + bin.nfree], 0
    
    ; 设置 reg0_offset (跳过 slab header)
    mov qword [rdi + bin.reg0_offset], slab_header_size
    
    ; 设置 reg_interval (size class 大小)
    mov eax, [rdi + bin.size_class]
    mov [rdi + bin.reg_interval], rax
    
    ; 设置 nregs
    mov eax, 4096
    xor edx, edx
    div dword [rdi + bin.size_class]
    mov [rdi + bin.nregs], eax
    mov qword [rdi + bin.nfree], rax
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; arena_alloc - 从 arena 分配
; 输入: rdi = 大小
; 输出: rax = 指针
arena_alloc:
    push rbp
    mov rbp, rsp
    
    ; 简单实现：直接分配
    mov rdi, 4096
    call chymcode_sys_alloc
    test rax, rax
    jz .fail
    
    leave
    ret
    
.fail:
    xor rax, rax
    leave
    ret

; ============================================================
;                   释放函数
; ============================================================

; chymcode_free - 主释放函数
; 输入: rdi = 指针, rsi = 大小
chymcode_free:
    push rbp
    mov rbp, rsp
    
    cmp rsi, BIN_SMALL_MAX
    jg .free_large
    
    ; 小对象放回 tcache
    call chymcode_tcache_free
    jmp .done
    
.free_large:
    call chymcode_free_large
    jmp .done
    
.done:
    leave
    ret

; chymcode_tcache_free - 放回 tcache
; 输入: rdi = 指针, rsi = 大小
chymcode_tcache_free:
    push rax
    push rbx
    push rcx
    
    ; 计算 size class index
    mov eax, esi
    sub eax, 1
    shr eax, 4
    
    ; 检查 tcache 是否满
    mov rbx, [thread_local_tcache]
    movzx rcx, byte [rbx + tcache.fill_count]
    cmp rcx, TCACHE_HELP_COUNT
    jge .flush
    
    ; 放入 tcache entry
    imul rax, tcache_entry_size
    add rax, rbx
    add rax, tcache.entries
    
    mov [rax + tcache_entry.ptr], rdi
    mov [rax + tcache_entry.size], esi
    
    inc byte [rbx + tcache.fill_count]
    jmp .done
    
.flush:
    ; tcache 满，需要 flush
    call tcache_flush
    
.done:
    pop rcx
    pop rbx
    pop rax
    leave
    ret

; tcache_flush - 刷新 tcache 到 arena
; 输入: 无
tcache_flush:
    push rax
    push rbx
    push rcx
    
    mov rbx, [thread_local_tcache]
    
    ; 清空所有 entries
    xor ecx, ecx
.flush_loop:
    cmp ecx, TCACHE_HELP_COUNT
    jge .done
    
    imul rax, rcx, tcache_entry_size
    add rax, rbx
    add rax, tcache.entries
    
    mov rdi, [rax + tcache_entry.ptr]
    test rdi, rdi
    jz .next
    
    ; 释放回 arena
    mov rsi, [rax + tcache_entry.size]
    call chymcode_free_large
    
    mov qword [rax], 0
    
.next:
    inc ecx
    jmp .flush_loop
    
.done:
    mov byte [rbx + tcache.fill_count], 0
    
    pop rcx
    pop rbx
    pop rax
    ret

; chymcode_free_large - 释放大对象
; 输入: rdi = 指针
chymcode_free_large:
    push rax
    
    ; 更新 arena stats
    mov rax, arenas
    inc qword [rax + arena.stats + arena_stats.ndalloc_large]
    
    ; 释放内存
    call chymcode_sys_free
    
    pop rax
    ret

; ============================================================
;                   系统调用封装
; ============================================================

; chymcode_sys_alloc - 系统分配
; 输入: rdi = 大小
; 输出: rax = 指针
chymcode_sys_alloc:
    push rdi
    
    ; 更新映射大小
    add qword [code_mapped_size], rdi
    
    ; 返回地址 (简化实现)
    mov rax, [code_base_addr]
    add [code_base_addr], rdi
    
    pop rdi
    ret

; chymcode_sys_free - 系统释放
; 输入: rdi = 指针
chymcode_sys_free:
    ret

; ============================================================
;                   线程初始化
; ============================================================

; chymcode_thread_init - 初始化线程本地存储
chymcode_thread_init:
    push rax
    
    ; 创建新的 tcache
    call tcache_init
    mov [thread_local_tcache], rax
    
    ; 设置 thread ID (简化用 rsp 作为 ID)
    mov rax, [thread_local_tcache]
    mov qword [rax + tcache.thread_id], rsp
    
    pop rax
    ret

; ============================================================
;                   统计信息
; ============================================================

; chymcode_mem_stats - 获取统计
; 输出: rax = 映射大小
chymcode_mem_stats:
    mov rax, [code_mapped_size]
    ret
