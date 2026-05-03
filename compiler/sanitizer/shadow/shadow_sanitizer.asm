; ============================================================
;           Chym Shadow Memory Sanitizer
;           Compile-Time Instrumentation
;           Version: 2026.3.12
; ============================================================

; ============================================================
;           Shadow Memory Types
; ============================================================

struc shadow_memory
    .base:             dq 0        ; shadow memory base
    .size:            dq 0        ; shadow size
    .shadow_scale:     db 0        ; shadow granularity (3 = 8 bytes)
    .alloc_map:       dq 0        ; allocation bitmap
    .poison_map:      dq 0        ; poisoned bytes bitmap
    .redzone_size:    dq 0        ; redzone size per allocation
    .enabled:         db 0        ; enabled flag
    .track_alloc:     db 0        ; track allocations
    .track_free:      db 0        ; track frees
    .detect_leaks:    db 0        ; detect memory leaks
    .leak_threshold:  dq 0        ; leak report threshold
ends

struc allocation_header
    .size:            dq 0        ; allocation size
    .shadow_offset:   dq 0        ; shadow memory offset
    .flags:           db 0        ; allocation flags
    .padding:         db 0        ; padding to 16 bytes
    .line:            dd 0        ; allocation line
    .column:           dd 0        ; allocation column
    .file:            dq 0        ; file name
    .prev:            dq 0        ; previous allocation
    .next:            dq 0        ; next allocation
ends

; Shadow values
%define SHADOW_UNALLOCATED   0xFF  ; not allocated
%define SHADOW_FREED         0xFE  ; freed memory
%define SHADOW_POISONED      0xFD  ; poisoned/redzone
%define SHADOW_CLEAN         0x00  ; accessible memory

; Allocation flags
%define ALLOC_FLAG_HEAP      1
%define ALLOC_FLAG_STACK     2
%define ALLOC_FLAG_GLOBAL    3
%define ALLOC_FLAG_MEMALIGN  4
%define ALLOC_FLAG_ARRAY     8

; Shadow scale: log2(granularity)
; scale 3 = 8 bytes per shadow byte
%define SHADOW_SCALE         3

; ============================================================
;           Section .data - Global State
; ============================================================

section .data

shadow_memory_state:
    dq 0                        ; base
    dq 0                        ; size
    db SHADOW_SCALE             ; shadow_scale
    dq 0                        ; alloc_map
    dq 0                        ; poison_map
    dq 16                       ; redzone_size
    db 1                        ; enabled
    db 1                        ; track_alloc
    db 1                        ; track_free
    db 1                        ; detect_leaks
    dq 1024                     ; leak_threshold

shadow_allocation_list:
    dq 0                        ; head
    dq 0                        ; tail
    dq 0                        ; count

shadow_stats:
    .total_allocations:  dq 0
    .total_frees:        dq 0
    .current_allocated:  dq 0
    .peak_allocated:     dq 0
    .total_bytes_alloc:  dq 0
    .total_bytes_free:   dq 0
    .shadow_memory_used: dq 0
    .redzone_violations: dq 0
    .use_after_free:     dq 0
    .buffer_overflow:    dq 0
    .buffer_underflow:   dq 0
    .memory_leaks:       dq 0

; Shadow allocation tracking
shadow_tracking_enabled:
    db 1

; Error messages
err_shadow_base:
    db "Shadow: Could not allocate shadow memory", 0
err_shadow_overflow:
    db "Shadow: Buffer overflow detected", 0
err_shadow_underflow:
    db "Shadow: Buffer underflow detected", 0
err_shadow_use_after_free:
    db "Shadow: Use after free detected", 0
err_shadow_leak:
    db "Shadow: Memory leak detected", 0

; ============================================================
;           Section .text - Exports
; ============================================================

section .text

global shadow_init
global shadow_shutdown
global shadow_malloc
global shadow_free
global shadow_memalign
global shadow_poison
global shadow_unpoison
global shadow_check
global shadow_mark_freed
global shadow_allocator_new

; ============================================================
;           Shadow Memory Core
; ============================================================

; shadow_init - Initialize shadow memory system
; Input: rdi = memory size to cover
; Output: rax = shadow_memory or NULL
shadow_init:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi

    ; Allocate shadow memory state
    mov rdi, shadow_memory_size
    call shadow_alloc
    test rax, rax
    jz .fail
    mov [rbp-16], rax

    ; Calculate shadow memory size
    ; shadow_size = memory_size / (2^shadow_scale)
    mov rdi, [rbp-8]
    mov eax, 1
    shl eax, SHADOW_SCALE
    xor edx, edx
    div eax
    mov [rbp-24], rax

    ; Allocate shadow memory (using process memory)
    mov rdi, [rbp-24]
    call shadow_alloc_shadow
    test rax, rax
    jz .fail_shadow
    mov rcx, [rbp-16]
    mov [rcx + shadow_memory.base], rax
    mov [rcx + shadow_memory.size], rbp-24

    ; Allocate allocation tracking bitmap
    mov rdi, [rbp-8]
    call shadow_alloc
    test rax, rax
    jz .fail_alloc_map
    mov rcx, [rbp-16]
    mov [rcx + shadow_memory.alloc_map], rax

    ; Allocate poison tracking bitmap
    mov rdi, [rbp-8]
    call shadow_alloc
    test rax, rax
    jz .fail_poison_map
    mov rcx, [rbp-16]
    mov [rcx + shadow_memory.poison_map], rax

    ; Initialize shadow to unallocated
    mov rdi, [rbp-16]
    call shadow_memory_init

    ; Set global state
    mov [shadow_memory_state], rax

    mov rax, [rbp-16]
    jmp .done

.fail_shadow:
.fail_alloc_map:
.fail_poison_map:
    mov rdi, [rbp-16]
    call shadow_free_state
.fail:
    xor rax, rax

.done:
    leave
    ret

; shadow_memory_init - Initialize shadow memory contents
; Input: rdi = shadow_memory
; Output: eax = 0 on success
shadow_memory_init:
    push rdi

    ; Fill with unallocated pattern
    mov rax, [rdi + shadow_memory.size]
    mov rcx, rax
    mov rdi, [rdi + shadow_memory.base]
    mov al, SHADOW_UNALLOCATED
    rep stosb

    pop rdi
    xor eax, eax
    ret

; shadow_shutdown - Shutdown shadow memory system
; Input: rdi = shadow_memory
shadow_shutdown:
    push rdi

    ; Check for leaks
    movzx eax, byte [rdi + shadow_memory.detect_leaks]
    test al, al
    jz .skip_leak_check

    mov rdi, [rdi + shadow_memory.leak_threshold]
    call shadow_check_leaks

.skip_leak_check:
    ; Free shadow memory
    mov rax, [rdi + shadow_memory.base]
    test rax, rax
    jnz .free_base

    ; Free bitmaps
    mov rax, [rdi + shadow_memory.alloc_map]
    test rax, rax
    jnz .free_alloc_map

    mov rax, [rdi + shadow_memory.poison_map]
    test rax, rax
    jnz .free_poison_map

    pop rdi
    ret

.free_base:
    push rdi
    mov rdi, rax
    call shadow_free_memory
    pop rdi
.free_alloc_map:
    mov rdi, [rdi + shadow_memory.alloc_map]
    call shadow_free
.free_poison_map:
    mov rdi, [rdi + shadow_memory.poison_map]
    call shadow_free

    pop rdi
    ret

; ============================================================
;           Instrumented Allocation
; ============================================================

; shadow_malloc - Instrumented malloc
; Input: rdi = size, rsi = file, edx = line
; Output: rax = pointer or NULL
shadow_malloc:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], edx

    ; Check if shadow is enabled
    mov al, [shadow_tracking_enabled]
    test al, al
    jz .direct_alloc

    ; Add redzone
    mov rdi, [rbp-8]
    add rdi, [shadow_memory_state + shadow_memory.redzone_size]
    imul rdi, 2
    add rdi, [shadow_memory_state + shadow_memory.redzone_size]
    mov [rbp-32], rdi

    ; Allocate user memory
    mov rdi, [rbp-32]
    call real_malloc
    test rax, rax
    jz .fail
    mov [rbp-40], rax

    ; Calculate actual user pointer (after redzone)
    mov rcx, [shadow_memory_state + shadow_memory.redzone_size]
    add rax, rcx
    mov [rbp-48], rax

    ; Initialize shadow for this allocation
    mov rdi, [rbp-48]
    mov rsi, [rbp-8]
    movzx edx, byte [rbp-24]
    call shadow_shadow_allocate

    ; Store allocation info
    mov rdi, [rbp-48]
    mov rsi, [rbp-8]
    movzx edx, byte [rbp-24]
    call shadow_track_allocation

    ; Update stats
    inc qword [shadow_stats.total_allocations]
    mov rcx, [shadow_stats.current_allocated]
    add rcx, [rbp-8]
    mov [shadow_stats.current_allocated], rcx
    cmp rcx, [shadow_stats.peak_allocated]
    jle .skip_peak
    mov [shadow_stats.peak_allocated], rcx
.skip_peak:

    mov rax, [rbp-48]
    jmp .done

.direct_alloc:
    mov rdi, [rbp-8]
    call real_malloc
    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; shadow_free - Instrumented free
; Input: rdi = pointer, rsi = file, edx = line
shadow_free:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], edx

    ; Check if shadow is enabled
    mov al, [shadow_tracking_enabled]
    test al, al
    jz .direct_free

    ; Check for null
    mov rdi, [rbp-8]
    test rdi, rdi
    jz .done

    ; Check shadow state
    mov rdi, [rbp-8]
    call shadow_check_freed
    test eax, eax
    jnz .already_freed

    ; Find and remove from allocation list
    mov rdi, [rbp-8]
    call shadow_untrack_allocation

    ; Poison the memory
    mov rdi, [rbp-8]
    call shadow_poison_freed

    ; Update stats
    inc qword [shadow_stats.total_frees]
    mov rcx, [shadow_stats.current_allocated]
    sub rcx, [rbp-8]
    jns .skip_underflow
    xor rcx, rcx
.skip_underflow:
    mov [shadow_stats.current_allocated], rcx

    ; Free actual memory
    mov rdi, [rbp-8]
    sub rdi, [shadow_memory_state + shadow_memory.redzone_size]
    call real_free

    jmp .done

.direct_free:
    mov rdi, [rbp-8]
    call real_free
    jmp .done

.already_freed:
    inc qword [shadow_stats.use_after_free]
    mov rdi, err_shadow_use_after_free
    call shadow_report_error
    jmp .done

.done:
    leave
    ret

; ============================================================
;           Shadow Memory Operations
; ============================================================

; shadow_shadow_allocate - Mark memory region as allocated in shadow
; Input: rdi = user pointer, rsi = size, edx = flags
shadow_shadow_allocate:
    push rdi
    push rsi
    push rdx

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Get shadow base
    mov rdi, [shadow_memory_state + shadow_memory.base]
    test rdi, rdi
    jz .fail

    ; Calculate shadow offset: (ptr - base) / (2^shadow_scale)
    mov rax, [rbp-8]
    sub rax, [shadow_memory_state]
    mov cl, [shadow_memory_state + shadow_memory.shadow_scale]
    shr rax, cl
    mov [rbp-24], rax

    ; Mark as clean for size bytes
    mov rcx, [rbp-16]
    mov al, SHADOW_CLEAN
    rep stosb

    ; Mark redzones as poisoned
    mov rdi, [shadow_memory_state + shadow_memory.redzone_size]
    mov al, SHADOW_POISONED
    mov rcx, rdi
    rep stosb

    ; Mark end redzone
    mov rax, [rbp-24]
    add rax, [rbp-16]
    mov rdi, [shadow_memory_state + shadow_memory.base]
    add rdi, rax
    mov rcx, [shadow_memory_state + shadow_memory.redzone_size]
    rep stosb

    jmp .done

.fail:
    xor eax, eax

.done:
    pop rdx
    pop rsi
    pop rdi
    ret

; shadow_poison_freed - Poison freed memory
; Input: rdi = pointer
shadow_poison_freed:
    push rdi

    ; Calculate shadow offset
    mov rax, rdi
    sub rax, [shadow_memory_state]
    mov cl, [shadow_memory_state + shadow_memory.shadow_scale]
    shr rax, cl

    ; Get allocation size from header
    mov rdx, rdi
    sub rdx, 32  ; header size
    mov rsi, [rdx + allocation_header.size]

    ; Mark as freed in shadow
    mov rdi, [shadow_memory_state + shadow_memory.base]
    add rdi, rax
    mov rcx, rsi
    mov al, SHADOW_FREED
    rep stosb

    pop rdi
    ret

; shadow_check_freed - Check if pointer was already freed
; Input: rdi = pointer
; Output: eax = 1 if freed
shadow_check_freed:
    push rdi

    ; Calculate shadow offset
    mov rax, rdi
    sub rax, [shadow_memory_state]
    mov cl, [shadow_memory_state + shadow_memory.shadow_scale]
    shr rax, cl

    ; Read shadow value
    mov rdi, [shadow_memory_state + shadow_memory.base]
    add rdi, rax
    movzx eax, byte [rdi]
    cmp al, SHADOW_FREED
    je .is_freed

    xor eax, eax
    jmp .done

.is_freed:
    mov eax, 1

.done:
    pop rdi
    ret

; shadow_poison - Poison a memory region
; Input: rdi = pointer, rsi = size
shadow_poison:
    push rdi
    push rsi

    ; Calculate shadow offset
    mov rax, rdi
    sub rax, [shadow_memory_state]
    mov cl, [shadow_memory_state + shadow_memory.shadow_scale]
    shr rax, cl

    ; Mark as poisoned
    mov rdi, [shadow_memory_state + shadow_memory.base]
    add rdi, rax
    mov rcx, rsi
    mov al, SHADOW_POISONED
    rep stosb

    pop rsi
    pop rdi
    ret

; shadow_unpoison - Unpoison a memory region
; Input: rdi = pointer, rsi = size
shadow_unpoison:
    push rdi
    push rsi

    ; Calculate shadow offset
    mov rax, rdi
    sub rax, [shadow_memory_state]
    mov cl, [shadow_memory_state + shadow_memory.shadow_scale]
    shr rax, cl

    ; Mark as clean
    mov rdi, [shadow_memory_state + shadow_memory.base]
    add rdi, rax
    mov rcx, rsi
    mov al, SHADOW_CLEAN
    rep stosb

    pop rsi
    pop rdi
    ret

; shadow_check - Check if memory access is valid
; Input: rdi = pointer, rsi = size
; Output: eax = 0 if valid, error code otherwise
shadow_check:
    push rdi
    push rsi

    ; Calculate shadow offset
    mov rax, rdi
    sub rax, [shadow_memory_state]
    mov cl, [shadow_memory_state + shadow_memory.shadow_scale]
    shr rax, cl

    ; Read shadow values
    mov rdi, [shadow_memory_state + shadow_memory.base]
    add rdi, rax
    movzx eax, byte [rdi]

    cmp al, SHADOW_UNALLOCATED
    je .error_unallocated

    cmp al, SHADOW_FREED
    je .error_freed

    cmp al, SHADOW_POISONED
    je .error_poisoned

    ; Check all bytes if size > 1
    cmp qword [rbp-16], 1
    jle .ok

    mov rcx, [rbp-16] - 1
.check_loop:
    movzx eax, byte [rdi + rcx]
    cmp al, SHADOW_CLEAN
    jne .error_not_clean
    loop .check_loop

.ok:
    xor eax, eax
    jmp .done

.error_unallocated:
    mov eax, 1
    jmp .done

.error_freed:
    inc qword [shadow_stats.use_after_free]
    mov eax, 2
    jmp .done

.error_poisoned:
    inc qword [shadow_stats.buffer_overflow]
    mov eax, 3

.done:
    pop rsi
    pop rdi
    ret

; ============================================================
;           Allocation Tracking
; ============================================================

; shadow_track_allocation - Track allocation in list
; Input: rdi = pointer, rsi = size, edx = line
shadow_track_allocation:
    push rdi
    push rsi
    push rdx

    ; Allocate header
    mov rdi, allocation_header_size
    call shadow_alloc
    test rax, rax
    jz .fail
    mov [rbp-24], rax

    ; Fill header
    mov qword [rax + allocation_header.size], rsi
    mov dword [rax + allocation_header.line], edx
    mov qword [rax + allocation_header.file], [rbp-16]
    mov byte [rax + allocation_header.flags], ALLOC_FLAG_HEAP

    ; Add to list
    mov rcx, [shadow_allocation_list + 0]  ; head
    mov [rax + allocation_header.next], rcx
    test rcx, rcx
    jz .first_allocation

    mov qword [rax + allocation_header.prev], 0
    mov [rcx + allocation_header.prev], rax
    jmp .update_head

.first_allocation:
    mov [shadow_allocation_list + 8], rax  ; tail

.update_head:
    mov [shadow_allocation_list + 0], rax

    ; Update count
    inc qword [shadow_allocation_list + 16]

    jmp .done

.fail:
    xor rax, rax

.done:
    pop rdx
    pop rsi
    pop rdi
    ret

; shadow_untrack_allocation - Remove allocation from list
; Input: rdi = pointer
shadow_untrack_allocation:
    push rdi

    ; Get header
    sub rdi, 32
    mov rax, rdi

    ; Update prev/next links
    mov rcx, [rax + allocation_header.prev]
    test rcx, rcx
    jnz .has_prev

    ; This is head
    mov rcx, [rax + allocation_header.next]
    mov [shadow_allocation_list + 0], rcx
    jmp .update_next

.has_prev:
    mov rcx, [rax + allocation_header.next]
    mov [rdx + allocation_header.prev], rcx

.update_next:
    mov rcx, [rax + allocation_header.next]
    test rcx, rcx
    jnz .has_next

    ; This is tail
    mov rcx, [rax + allocation_header.prev]
    mov [shadow_allocation_list + 8], rcx
    jmp .done

.has_next:
    mov rcx, [rax + allocation_header.prev]
    mov [rdx + allocation_header.next], rcx

.done:
    ; Update count
    dec qword [shadow_allocation_list + 16]

    pop rdi
    ret

; shadow_mark_freed - Mark allocation as freed
; Input: rdi = pointer
shadow_mark_freed:
    push rdi

    ; Get header
    sub rdi, 32

    ; Mark as freed in shadow
    mov rsi, [rdi + allocation_header.size]
    add rdi, 32
    call shadow_poison_freed

    pop rdi
    ret

; ============================================================
;           Leak Detection
; ============================================================

; shadow_check_leaks - Check for memory leaks
; Input: rdi = threshold
shadow_check_leaks:
    push rdi

    ; Iterate allocation list
    mov rsi, [shadow_allocation_list + 0]  ; head
    xor rcx, rcx  ; leak count

.check_loop:
    test rsi, rsi
    jz .done_checking

    ; This allocation was not freed
    inc rcx

    ; Report leak
    mov rdi, rsi
    call shadow_report_leak

    mov rsi, [rsi + allocation_header.next]
    jmp .check_loop

.done_checking:
    mov [shadow_stats.memory_leaks], rcx

    pop rdi
    ret

; shadow_report_leak - Report a single leak
; Input: rdi = allocation_header
shadow_report_leak:
    push rdi

    ; Get leak info
    mov rsi, [rdi + allocation_header.file]
    mov edx, [rdi + allocation_header.line]
    mov rcx, [rdi + allocation_header.size]

    ; Log leak
    ; TODO: call proper logging

    pop rdi
    ret

; shadow_report_error - Report shadow memory error
; Input: rdi = error message
shadow_report_error:
    push rdi

    ; TODO: call proper error reporting

    pop rdi
    ret

; ============================================================
;           Allocator Interface
; ============================================================

; shadow_allocator_new - Create new shadow allocator
; Output: rax = shadow_memory
shadow_allocator_new:
    ; Default 1GB coverage
    mov rdi, 0x40000000  ; 1GB
    call shadow_init
    ret

; ============================================================
;           Memory Management
; ============================================================

; shadow_alloc - General allocation (not instrumented)
; Input: rdi = size
; Output: rax = pointer
shadow_alloc:
    push rdi

    add rdi, 15
    and rdi, -16

    sub rsp, rdi
    mov rax, rsp

    pop rdi
    ret

; shadow_free - General deallocation (not instrumented)
; Input: rdi = pointer
shadow_free:
    ret

; shadow_alloc_shadow - Allocate shadow memory region
; Input: rdi = size
; Output: rax = pointer
shadow_alloc_shadow:
    push rdi

    ; Use mmap for shadow memory
    xor edi, edi        ; addr = NULL
    mov rsi, rdi        ; length
    mov rdx, 7          ; PROT_READ | PROT_WRITE | PROT_EXEC
    mov r10, 0x22       ; MAP_PRIVATE | MAP_ANONYMOUS
    xor r8, r8          ; fd = -1
    xor r9, r9          ; offset = 0
    mov eax, 9          ; mmap syscall
    syscall
    test rax, rax
    jns .success

    xor rax, rax
    jmp .done

.success:
    pop rdi
    ret

; shadow_free_memory - Free shadow memory region
; Input: rdi = pointer
shadow_free_memory:
    ; Use munmap
    xor esi, esi
    mov rax, 11         ; munmap syscall
    syscall
    ret

; real_malloc - Call system malloc
; Input: rdi = size
; Output: rax = pointer
real_malloc:
    push rdi

    mov rax, 12         ; brk syscall
    xor edi, edi
    syscall

    pop rdi
    ret

; real_free - Call system free
; Input: rdi = pointer
real_free:
    ret

; ============================================================
;           Constants
; ============================================================

%define shadow_memory_size      80
%define allocation_header_size  64
