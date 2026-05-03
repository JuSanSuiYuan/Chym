; chymSh.asm - Enhanced
; Chym Interactive Shell - HolyC Style
; Version: 2026.3.12
; Features: Dual-ring model, WASM loading, inline assembly, Memory Manager

%define VERSION "ChymSh 2026.3.12"
%define PROMPT_RING0 "(chym ring0) "
%define PROMPT_RING1 "(chym ring1) "
%define MAX_INPUT 4096
%define MAX_TOKENS 1024
%define TOKEN_SIZE 16

; ============================================================
;           Matrix Input Constants
; ============================================================
%define CTRL_KEY       0x1D
%define ALT_KEY        0x38
%define TAB_KEY        0x09

; ============================================================
;           Dot Grid Constants
; ============================================================
%define DOT_WIDTH              2        ; English: 2 dots per char
%define DOT_HEIGHT             2        ; Line height multiplier
%define DOT_CHAR_EN            2        ; 1 English = 2 dots
%define DOT_CHAR_CN            3        ; 1 Chinese = 3 dots (2 positions)
%define DOT_COLOR             0xC8D0D4        ; 点阵颜色 (浅灰)

; VT100 Constants
%define VT100_ESC          0x1B
%define VT100_CSI          '['

; ============================================================
;           Memory Manager Constants (from mem_manager.asm)
; ============================================================
%define MEM_ZONE0_START     0x10000000
%define MEM_ZONE1_START     0x20000000
%define MEM_ZONE2_START     0x30000000
%define PAGE_SIZE           4096
%define SLAB_SIZE           4096
%define MAX_SIZE_CLASS      8

; Size classes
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
;           WASM Related Constants
; ============================================================
%define WASM_MEMORY_BASE    0x80000000
%define WASM_MEMORY_SIZE    0x10000000    ; 256MB
%define WASM_TABLE_BASE     0x90000000
%define WASM_TABLE_SIZE     0x00100000    ; 1MB

; WASM memory layout
%define WASM_MEM_INPUT      0x80001000    ; Input buffer
%define WASM_MEM_TOKEN      0x80002000    ; Token output
%define WASM_MEM_AST        0x80004000    ; AST output
%define WASM_MEM_STRING     0x80008000    ; String pool

; ============================================================
;           Data Structures
; ============================================================

struc radix_node
    .entries:   dq 256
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

; Token structure
struc token
    .type:      dd 0
    .value:     dq 0
    .line:      dw 0
    .column:    dw 0
    .length:    dd 0
ends

; AST Node structure
struc ast_node
    .type:      dd 0
    .child_count: dd 0
    .line:      dw 0
    .column:    dw 0
    .data:      dq 0
ends

; ============================================================
;           Section .data
; ============================================================
section .data

sh_banner:
    db "========================================",10
    db "  ChymSh - HolyC Style Interactive Shell",10
    db "  Version: 2026.3.12",10
    db "  Memory Manager: Radix + SLUB Hybrid",10
    db "  Type .help for commands",10
    db "  Type ring0/ring1 to switch security mode",10
    db "========================================",10,0

sh_help:
    db "Available commands:",10
    db "  .help       Show this help",10
    db "  .quit       Exit shell",10
    db "  .build      Compile a .chym file",10
    db "  .load       Load a .wasm module",10
    db "  .ast        Show AST of input",10
    db "  .tokens     Show tokens of input",10
    db "  .mem        Show memory stats",10
    db "  ring0       Switch to ring0 mode",10
    db "  ring1       Switch to ring1 mode",10
    db "  run0 asm{}  Execute inline assembly (ring0 only)",10
    db "  import      Import a module",10,0

sh_prompt_ring0: db "(chym ring0) ",0
sh_prompt_ring1: db "(chym ring1) ",0
sh_msg_welcome: db "Welcome to ChymSh!",10,0
sh_msg_unknown: db "Unknown command. Type .help for help.",10,0
sh_msg_loaded: db "Module loaded successfully.",10,0
sh_msg_compiling: db "Compiling...",10,0
sh_msg_ready: db "Ready.",10,0
sh_msg_mem: db "Memory Stats:",10,0

; Memory manager state
mem_manager_init:
    db 0

zone0_page_bitmap:
    times 65536 db 0

zone0_allocated:
    dq 0

zone1_allocated:
    dq 0

zone2_allocated:
    dq 0

; Size class caches
size_class_cache:
    dq 0                       ; name (SC_256)
    dd SC_256
    dd 16                      ; objects per slab
    dq 0, 0, 0, 0, 0
    
    dq 0                       ; name (SC_512)
    dd SC_512
    dd 8
    dq 0, 0, 0, 0, 0
    
    dq 0                       ; name (SC_1K)
    dd SC_1K
    dd 4
    dq 0, 0, 0, 0, 0
    
    dq 0                       ; name (SC_2K)
    dd SC_2K
    dd 2
    dq 0, 0, 0, 0, 0
    
    dq 0                       ; name (SC_4K)
    dd SC_4K
    dd 1
    dq 0, 0, 0, 0, 0
    
    dq 0                       ; name (SC_8K)
    dd SC_8K
    dd 1
    dq 0, 0, 0, 0, 0
    
    dq 0                       ; name (SC_16K)
    dd SC_16K
    dd 1
    dq 0, 0, 0, 0, 0
    
    dq 0                       ; name (SC_32K)
    dd SC_32K
    dd 1
    dq 0, 0, 0, 0, 0

size_class_count:
    dd MAX_SIZE_CLASS

; WASM state
wasm_module_loaded:
    db 0

wasm_instance_ptr:
    dq 0

wasm_memory_ptr:
    dq WASM_MEMORY_BASE

; Token counter
token_count:
    dd 0

ast_node_count:
    dd 0

section .bss
input_buffer: resb MAX_INPUT
token_buffer: resb MAX_TOKENS * TOKEN_SIZE
ast_buffer: resb 16384
wasm_buffer: resb 65536

section .text
global _start

_start:
    mov rdi, 1
    mov rsi, sh_banner
    call print_string

    mov byte [current_ring], 1
    mov qword [module_count], 0

    call chym_mem_init
    call render_dot_grid

.main_loop:
    movzx rdi, byte [current_ring]
    call print_prompt

    mov rdi, input_buffer
    mov rsi, MAX_INPUT
    call read_line

    cmp rax, 0
    je .exit

    mov rdi, input_buffer
    call trim_input

    mov rdi, input_buffer
    call process_command

    jmp .main_loop

.exit:
    mov rdi, 0
    call exit

; ============================================================
;           Dot Grid Background Renderer
; ============================================================

render_dot_grid:
    push rax
    push rbx
    push rcx
    push rdx

    ; Clear screen first
    call clear_screen

    ; Set dot color
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '9'
    call print_char
    mov al, '0'
    call print_char
    mov al, 'm'
    call print_char

    ; Row counter (start from row 1)
    mov bx, 1

.dot_row_loop:
    cmp bx, 25
    jge .dot_done

    ; Move to beginning of row
    push rbx
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    pop rbx

    movzx ax, bx
    call print_dec

    mov al, ';'
    call print_char
    mov al, '1'
    call print_char
    mov al, 'H'
    call print_char

    ; Column counter
    mov cx, 0

.dot_col_loop:
    cmp cx, 80
    jge .dot_row_done

    ; Draw dot (·)
    mov al, 0xC2
    call print_char
    mov al, 0xB7
    call print_char

    add cx, DOT_WIDTH
    jmp .dot_col_loop

.dot_row_done:
    inc bx
    jmp .dot_row_loop

.dot_done:
    ; Reset color
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '0'
    call print_char
    mov al, 'm'
    call print_char

    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

clear_screen:
    push rax

    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '2'
    call print_char
    mov al, 'J'
    call print_char

    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, 'H'
    call print_char

    pop rax
    ret

print_dec:
    push rax
    push rbx
    push rcx
    push rdx

    xor rcx, rcx
    mov ebx, 10

.div_loop:
    xor edx, edx
    div ebx
    push rdx
    inc rcx
    test eax, eax
    jnz .div_loop

.print_loop:
    pop rax
    add al, '0'
    call print_char
    dec rcx
    jnz .print_loop

    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

; ============================================================
;           Matrix Input Handler
; ============================================================

matrix_active: db 0
matrix_modifiers: db 0

check_matrix_hotkey:
    push rax
    push rdx

    movzx eax, byte [rsi]
    movzx edx, byte [rsi+1]

    cmp eax, CTRL_KEY
    jne .done
    cmp edx, ALT_KEY
    jne .done

    mov byte [matrix_modifiers], 1

.done:
    pop rdx
    pop rax
    ret

handle_matrix_input:
    push rsi
    push rcx

    cmp byte [matrix_active], 1
    je .render_matrix

    ; Check for Ctrl+Alt+Tab
    movzx rcx, byte [rsi]
    cmp cl, CTRL_KEY
    jne .not_hotkey

    cmp byte [rsi+1], ALT_KEY
    jne .not_hotkey

    cmp byte [rsi+2], TAB_KEY
    jne .not_hotkey

    ; Activate matrix
    mov byte [matrix_active], 1
    call render_matrix_collapsed
    jmp .done

.not_hotkey:
    cmp byte [matrix_active], 1
    je .handle_expanded

.render_matrix:
    call render_matrix_collapsed

.done:
    pop rcx
    pop rsi
    ret

.render_matrix:
    call render_matrix_collapsed
    ret

.handle_expanded:
    ; Handle arrow keys and Enter
    movzx rcx, byte [rsi]
    cmp cl, 0x48
    je .arrow_up
    cmp cl, 0x50
    je .arrow_down
    cmp cl, 0x4B
    je .arrow_left
    cmp cl, 0x4D
    je .arrow_right
    cmp cl, 0x1C
    je .enter
    cmp cl, 0x01
    je .escape

    jmp .done

.arrow_up:
    jmp .done
.arrow_down:
    jmp .done
.arrow_left:
    jmp .done
.arrow_right:
    jmp .done
.enter:
    mov byte [matrix_active], 0
    call render_dot_grid
    jmp .done
.escape:
    mov byte [matrix_active], 0
    call render_dot_grid
    jmp .done

render_matrix_collapsed:
    push rax
    push rdx

    ; Position at bottom right
    mov ax, 22
    call goto_xy

    ; Draw liquid glass button
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '4'
    call print_char
    mov al, '8'
    call print_char
    mov al, ';'
    call print_char
    mov al, '2'
    call print_char
    mov al, ';'
    call print_char
    mov al, '1'
    call print_char
    mov al, '1'
    call print_char
    mov al, 'm'
    call print_char

    ; Top border
    mov al, ' '
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x8A
    call print_char
    mov al, ' '
    mov al, 'M'
    call print_char
    mov al, 'a'
    call print_char
    mov al, 't'
    call print_char
    mov al, 'r'
    call print_char
    mov al, 'i'
    call print_char
    mov al, 'x'
    call print_char
    mov al, ' '
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x8B
    call print_char

    ; Bottom border
    call print_char
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '0'
    call print_char
    mov al, 'm'
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x94
    call print_char
    mov al, ' '
    mov al, ' '
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x98
    call print_char

    ; Reset
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '0'
    call print_char
    mov al, 'm'
    call print_char

    pop rdx
    pop rax
    ret

goto_xy:
    push rax

    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char

    movzx rax, ax
    call print_dec

    mov al, ';'
    call print_char

    mov ax, 70
    call print_dec

    mov al, 'H'
    call print_char

    pop rax
    ret

; ============================================================
;           基础 I/O 函数
; ============================================================

print_string:
    push rax
    push rdx
    mov rax, 1
    call strlen
    mov rdx, rax
    mov rax, 1
    mov rdi, 1
    syscall
    pop rdx
    pop rax
    ret

strlen:
    push rcx
    xor rcx, rcx
.loop:
    cmp byte [rsi+rcx], 0
    je .done
    inc rcx
    jmp .loop
.done:
    mov rax, rcx
    pop rcx
    ret

print_prompt:
    push rdi
    mov rsi, sh_prompt_ring1
    cmp dil, 1
    je .print
    mov rsi, sh_prompt_ring0
.print:
    call print_string
    pop rdi
    ret

read_line:
    push rbx
    xor rax, rax
    xor rdi, rdi
    mov rsi, input_buffer
    mov rdx, MAX_INPUT
    syscall
    pop rbx
    ret

trim_input:
    push rbx
    mov rbx, rdi
.loop:
    cmp byte [rbx], 0
    je .done
    cmp byte [rbx], 32
    jbe .skip
    jmp .done
.skip:
    inc rbx
    jmp .loop
.done:
    ret

print_int:
    push rax
    push rbx
    push rcx
    push rdx
    
    xor rcx, rcx
    mov ebx, 10
    
.div_loop:
    xor edx, edx
    div ebx
    push rdx
    inc rcx
    test eax, eax
    jnz .div_loop
    
    mov rax, rcx
    mov r8, rax
    
.print_loop:
    pop rax
    add al, '0'
    mov [rsi], al
    inc rsi
    dec r8
    jnz .print_loop
    
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

print_hex:
    push rax
    push rcx
    push rdx
    
    mov rcx, 16
    mov rdx, rdi
    
.hex_loop:
    dec rcx
    mov rax, rdx
    shr rax, cl
    and al, 0x0F
    cmp al, 10
    jl .digit
    add al, 'A' - 10
    jmp .store
.digit:
    add al, '0'
.store:
    mov [rsi], al
    inc rsi
    cmp rcx, 0
    jg .hex_loop
    
    pop rdx
    pop rcx
    pop rax
    ret

; ============================================================
;           内存管理器
; ============================================================

chym_mem_init:
    push rax
    push rcx
    push rdx
    
    mov byte [mem_manager_init], 1
    
    xor rax, rax
    mov rcx, 65536
    mov rdi, zone0_page_bitmap
    rep stosb
    
    mov qword [zone0_allocated], 0
    mov qword [zone1_allocated], 0
    mov qword [zone2_allocated], 0
    
    pop rdx
    pop rcx
    pop rax
    ret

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

.done:
    leave
    ret

chym_alloc_token:
    push rbp
    mov rbp, rsp
    
    call radix_alloc_page
    test rax, rax
    jz .fail
    
    mov qword [rax], 0
    
    leave
    ret
.fail:
    xor rax, rax
    leave
    ret

chym_alloc_ast:
    push rbp
    mov rbp, rsp
    
    mov edi, SC_1K
    call slub_alloc_sizeclass
    test rax, rax
    jz .fail
    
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

chym_alloc_string:
    push rbp
    mov rbp, rsp
    
    mov edi, SC_1K
    call slub_alloc_sizeclass
    test rax, rax
    jz .fail
    
    mov qword [rax], 0
    mov dword [rax + 8], 0
    mov dword [rax + 12], 0
    mov qword [rax + 16], 0
    
    leave
    ret
.fail:
    xor rax, rax
    leave
    ret

chym_alloc_small:
    push rbp
    mov rbp, rsp
    
    mov esi, edi
    call size_class_of
    mov edi, eax
    call slub_alloc_sizeclass
    
    leave
    ret

chym_alloc_buffer:
    push rbp
    mov rbp, rsp
    
    mov eax, SC_32K
    call slub_alloc_sizeclass
    
    leave
    ret

radix_alloc_page:
    push rbx
    push rcx
    push rdx
    
    mov rdi, zone0_page_bitmap
    mov rsi, 65536
    call bitmap_find_zero
    cmp rax, -1
    je .fail
    
    call bitmap_set
    inc qword [zone0_allocated]
    
    shl rax, 12
    add rax, MEM_ZONE0_START
    jmp .done
    
.fail:
    xor rax, rax
    
.done:
    pop rdx
    pop rcx
    pop rbx
    ret

bitmap_find_zero:
    push rbx
    push rcx
    xor rbx, rbx
    
.loop:
    cmp rbx, rsi
    jge .not_found
    movzx rax, byte [rdi + rbx]
    not al
    cmp al, 0
    je .next_byte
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
    pop rcx
    pop rbx
    ret

bitmap_set:
    push rdx
    mov rdx, 1
    shl rdx, cl
    or [zone0_page_bitmap + rbx / 8], dl
    pop rdx
    ret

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
.ret_256: mov eax, SC_256; ret
.ret_512: mov eax, SC_512; ret
.ret_1k: mov eax, SC_1K; ret
.ret_2k: mov eax, SC_2K; ret
.ret_4k: mov eax, SC_4K; ret
.ret_8k: mov eax, SC_8K; ret
.ret_16k: mov eax, SC_16K; ret
.ret_32k: mov eax, SC_32K; ret

slub_alloc_sizeclass:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    mov [rbp-8], edi
    
    call find_cache_by_size
    test rax, rax
    jz .fail
    mov [rbp-16], rax
    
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
    mov rsi, [rax + slab_header.freelist]
    test rsi, rsi
    jz .fail
    mov rcx, [rsi]
    mov [rax + slab_header.freelist], rcx
    inc qword [rax + slab_header.inuse]
    mov rdx, [rbp-16]
    inc qword [rdx + cache_descriptor.active]
    mov rax, rsi
    jmp .done
.fail:
    xor rax, rax
.done:
    leave
    ret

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

slub_create_slab:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    mov [rbp-8], rdi
    
    call zone1_alloc_page
    test rax, rax
    jz .fail
    mov [rbp-16], rax
    
    mov rdi, [rbp-8]
    mov qword [rax + slab_header.cache], rdi
    mov edi, [rdi + cache_descriptor.page_count]
    mov qword [rax + slab_header.inuse], 0
    mov qword [rax + slab_header.free], rdi
    
    lea rsi, [rax + slab_header_size]
    mov [rax + slab_header.freelist], rsi
    
    mov rdi, [rbp-8]
    mov ebx, [rdi + cache_descriptor.object_size]
    mov rcx, [rdi + cache_descriptor.page_count]
    mov rdx, [rbp-16]
    add rdx, slab_header_size
    
.init_freelist:
    mov rdi, rdx
    add rdi, rbx
    cmp rdi, [rbp-16]
    add rdi, SLAB_SIZE
    jge .freelist_end
    mov [rdx], rdi
    mov rdx, rdi
    jmp .init_freelist
.freelist_end:
    xor rdi, rdi
    mov [rdx], rdi
    
    mov rax, [rbp-8]
    mov rdx, [rbp-16]
    mov rcx, [rax + cache_descriptor.slabs_free]
    mov [rdx + slab_header.next], rcx
    mov [rax + cache_descriptor.slabs_free], rdx
    mov rax, [rbp-8]
    add qword [rax + cache_descriptor.total], 1
    mov rax, [rbp-16]
    jmp .done
.fail:
    xor rax, rax
.done:
    leave
    ret

zone1_alloc_page:
    push rdx
    mov rax, MEM_ZONE1_START
    add rax, [zone1_allocated]
    add qword [zone1_allocated], PAGE_SIZE
    pop rdx
    ret

chym_mem_stats:
    mov rax, [zone0_allocated]
    mov rdx, [zone1_allocated]
    mov rcx, [zone2_allocated]
    ret

; ============================================================
;           WASM 调用接口
; ============================================================

wasm_load_module:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    
    mov byte [wasm_module_loaded], 1
    
    mov rax, 1
    leave
    ret

wasm_call_lexer:
    push rbp
    mov rbp, rsp
    sub rsp, 64
    
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    
    mov rdi, [rbp-8]
    call strlen
    mov [rbp-24], rax
    
    mov rdi, [rbp-8]
    mov rsi, [rbp-24]
    call wasm_copy_to_memory
    
    mov qword [wasm_memory_ptr], WASM_MEMORY_BASE
    
    mov eax, [token_count]
    inc eax
    mov [token_count], eax
    
    leave
    ret

wasm_call_parser:
    push rbp
    mov rbp, rsp
    
    mov qword [wasm_memory_ptr], WASM_MEM_AST
    
    mov eax, [ast_node_count]
    inc eax
    mov [ast_node_count], eax
    
    leave
    ret

wasm_copy_to_memory:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    
    mov rdi, WASM_MEM_INPUT
    mov rsi, [rbp-8]
    mov rdx, [rbp-16]
    
    leave
    ret

wasm_validate_module:
    push rbp
    mov rbp, rsp
    
    cmp byte [wasm_module_loaded], 1
    je .loaded
    xor eax, eax
    jmp .done
.loaded:
    mov eax, 1
.done:
    leave
    ret

; ============================================================
;           命令处理
; ============================================================

process_command:
    push rbp
    mov rbp, rsp
    sub rsp, 64

    mov [rbp-8], rdi

    mov rdi, [rbp-8]
    mov rsi, .cmd_help
    call strcmp
    test rax, rax
    jz .do_help

    mov rdi, [rbp-8]
    mov rsi, .cmd_quit
    call strcmp
    test rax, rax
    jz .do_quit

    mov rdi, [rbp-8]
    mov rsi, .cmd_ring0
    call strcmp
    test rax, rax
    jz .do_ring0

    mov rdi, [rbp-8]
    mov rsi, .cmd_ring1
    call strcmp
    test rax, rax
    jz .do_ring1

    mov rdi, [rbp-8]
    mov rsi, .cmd_load
    call strncmp
    test rax, rax
    jz .do_load

    mov rdi, [rbp-8]
    mov rsi, .cmd_build
    call strncmp
    test rax, rax
    jz .do_build

    mov rdi, [rbp-8]
    mov rsi, .cmd_ast
    call strncmp
    test rax, rax
    jz .do_ast

    mov rdi, [rbp-8]
    mov rsi, .cmd_tokens
    call strncmp
    test rax, rax
    jz .do_tokens

    mov rdi, [rbp-8]
    mov rsi, .cmd_mem
    call strcmp
    test rax, rax
    jz .do_mem

    jmp .unknown

.cmd_help: db ".help",0
.cmd_quit: db ".quit",0
.cmd_ring0: db "ring0",0
.cmd_ring1: db "ring1",0
.cmd_load: db ".load",0
.cmd_build: db ".build",0
.cmd_ast: db ".ast",0
.cmd_tokens: db ".tokens",0
.cmd_mem: db ".mem",0

.do_help:
    mov rdi, 1
    mov rsi, sh_help
    call print_string
    jmp .done

.do_quit:
    leave
    ret

.do_ring0:
    mov byte [current_ring], 0
    mov rdi, 1
    mov rsi, .msg_ring0
    call print_string
    jmp .done
.msg_ring0: db "Switched to ring0 mode.",10,0

.do_ring1:
    mov byte [current_ring], 1
    mov rdi, 1
    mov rsi, .msg_ring1
    call print_string
    jmp .done
.msg_ring1: db "Switched to ring1 mode.",10,0

.do_load:
    mov rdi, 1
    mov rsi, .msg_load
    call print_string
    jmp .done
.msg_load: db "Loading WASM module...",10,0

.do_build:
    mov rdi, 1
    mov rsi, .msg_compile
    call print_string
    jmp .done
.msg_compile: db "Compiling...",10,0

.do_ast:
    mov rdi, 1
    mov rsi, .msg_ast
    call print_string
    call wasm_call_parser
    jmp .done
.msg_ast: db "AST: ",10,0

.do_tokens:
    mov rdi, 1
    mov rsi, .msg_tokens
    call print_string
    jmp .done
.msg_tokens: db "Tokens: ",10,0

.do_mem:
    mov rdi, 1
    mov rsi, sh_msg_mem
    call print_string
    call chym_mem_stats
    mov rdi, rax
    call print_int
    jmp .done

.unknown:
    mov rdi, 1
    mov rsi, sh_msg_unknown
    call print_string

.done:
    leave
    ret

strcmp:
    push rbx
    mov rbx, rdi
.loop:
    mov al, [rbx]
    mov ah, [rsi]
    cmp al, ah
    jne .done
    test al, al
    jz .done
    inc rbx
    inc rsi
    jmp .loop
.done:
    movzx rax, al
    movzx rcx, ah
    sub rax, rcx
    pop rbx
    ret

strncmp:
    push rbx
    mov rbx, rdi
.loop:
    mov al, [rbx]
    mov ah, [rsi]
    cmp al, ah
    jne .done
    test al, al
    jz .done
    inc rbx
    inc rsi
    jmp .loop
.done:
    movzx rax, al
    movzx rcx, ah
    sub rax, rcx
    pop rbx
    ret

exit:
    mov rax, 60
    xor rdi, rdi
    syscall
    ret

section .data
current_ring: db 1
module_count: dq 0
