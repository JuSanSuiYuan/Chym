; chymTerm - Hybrid ASM + WASM Terminal Emulator
; Architecture: ASM (low-level) + WASM (high-level)
; Version: 2026.3.12

%define VERSION "chymTerm 2026.3.12"

; ============================================================
;           Terminal Constants
; ============================================================
%define TERM_WIDTH         80
%define TERM_HEIGHT        25
%define TERM_BUFFER_SIZE   (TERM_WIDTH * TERM_HEIGHT)
%define MAX_TABS           16
%define MAX_SESSIONS       32

; ============================================================
;           Material 3 Morandi UI Constants
; ============================================================

; Title bar
%define TITLEBAR_HEIGHT         32
%define TITLEBAR_BUTTON_SIZE    12
%define TITLEBAR_PADDING        16

; Dot Grid Constants
%define DOT_WIDTH              2        ; English: 2 dots per char
%define DOT_HEIGHT             2        ; Line height multiplier
%define DOT_CHAR_EN            2        ; 1 English = 2 dots
%define DOT_CHAR_CN            3        ; 1 Chinese = 3 dots (2 positions)
%define DOT_COLOR             0xC8D0D4        ; 点阵颜色 (浅灰)

; Material 3 Morandi Light Colors (White + Mint Green)
%define COLOR_BG_PRIMARY       0xF8FAFAF8      ; 白色带微绿 (Mint Cream)
%define COLOR_BG_SECONDARY     0xF0F5F3F0    ; 浅薄荷灰
%define COLOR_BG_TERTIARY       0xFFE8F5E9    ; 极浅薄荷 (hover)
%define COLOR_SURFACE           0xFFFFFFFF      ; 纯白
%define COLOR_SURFACE_MINT      0xFFE8F5E9    ; 薄荷绿表面

; Title bar
%define TITLEBAR_BG            0xF8FAFAF8      ; 白色
%define TITLEBAR_TEXT          0x2D3436        ; 深灰文字
%define TITLEBAR_TEXT_HOVER    0x636E72        ; 中灰 hover

; Apple-style traffic light buttons (left side)
%define BTN_CLOSE_COLOR        0xFF5F57       ; 红色关闭
%define BTN_MIN_COLOR         0xFFBD2E       ; 黄色最小化
%define BTN_MAX_COLOR         0x28C840       ; 绿色最大化

; Right side window control buttons
%define BTN_MINIMIZE_COLOR    0x9B59B6       ; 紫色短横
%define BTN_MAXIMIZE_COLOR    0x27AE60       ; 绿色空心矩形
%define BTN_CLOSE_RIGHT_COLOR  0xE74C3C       ; 红色×

; Mint Green Accents
%define COLOR_MINT_PRIMARY     0x98D8C8        ; 主薄荷绿
%define COLOR_MINT_LIGHT       0xB8E6D4        ; 浅薄荷
%define COLOR_MINT_DARK        0x6BBEA0        ; 深薄荷
%define COLOR_MINT_PASTEL      0xE8F5F1        ; 薄荷粉

; VT100 Constants
%define VT100_ESC          0x1B
%define VT100_CSI          '['
%define MAX_ESCAPE_ARGS    16

; ============================================================
;           Memory Manager Constants (Buddy System)
; ============================================================
%define BUDDY_MAX_ORDER    16        ; 2^16 = 64KB max
%define BUDDY_MIN_ORDER    12        ; 2^12 = 4KB min
%define BUDDY_MIN_SIZE     4096
%define BUDDY_MAX_SIZE     65536

; ============================================================
;           WASM Integration Constants
; ============================================================
%define WASM_HEAP_BASE     0x60000000
%define WASM_HEAP_SIZE     0x10000000    ; 256MB
%define WASM_TABLE_BASE    0x70000000
%define WASM_TABLE_SIZE    0x00100000    ; 1MB

; WASM memory layout
%define WASM_MEM_TABS      0x60001000    ; Tab data
%define WASM_MEM_SESSIONS  0x60002000    ; Session data
%define WASM_MEM_CHYM      0x60004000    ; chymSh data

; ============================================================
;           Data Structures
; ============================================================

; Terminal screen cell
struc term_cell
    .char:      dw 0           ; Unicode character
    .attr:      db 0           ; attribute (color, bold, etc)
    .fg:        db 0           ; foreground color
    .bg:        db 0           ; background color
ends

; Tab descriptor
struc tab
    .id:            dw 0       ; tab ID
    .title:         dq 0       ; title string pointer
    .session_id:    dw 0       ; associated session
    .cursor_x:      dw 0       ; cursor X position
    .cursor_y:      dw 0       ; cursor Y position
    .screen_buf:    dq 0       ; screen buffer pointer
    .scroll_top:    dw 0       ; scroll region top
    .scroll_bottom: dw 0       ; scroll region bottom
    .active:        db 0       ; is active tab
ends

; Session descriptor
struc session
    .id:            dw 0       ; session ID
    .type:          db 0       ; 0=local, 1=ssh, 2=sftp
    .state:         db 0       ; session state
    .pid:           dq 0       ; process ID
    .pty_fd:        dw 0       ; PTY file descriptor
    .input_buf:     dq 0       ; input buffer
    .output_buf:    dq 0       ; output buffer
    .user:          dq 0       ; username (for SSH)
    .host:          dq 0       ; hostname
ends

; Buddy block header
struc buddy_block
    .order:         db 0       ; order (size = 2^order * 4096)
    .is_free:       db 0       ; free flag
    .padding:       dw 0
    .next:          dq 0       ; next block in free list
    .prev:          dq 0       ; prev block in free list
ends

; WASM context
struc wasm_context
    .heap_base:        dq 0
    .heap_size:        dq 0
    .table_base:       dq 0
    .module_loaded:    db 0
    .instance:         dq 0
    .memory:           dq 0
ends

; ============================================================
;           Section .data
; ============================================================
section .data

term_banner:
    db "========================================",10
    db "  chymTerm - Hybrid ASM + WASM Terminal",10
    db "  Version: 2026.3.12",10
    db "  Architecture: ASM (low) + WASM (high)",10
    db "========================================",10,0

term_help:
    db "chymTerm Commands:",10
    db "  Ctrl+T    New tab",10
    db "  Ctrl+W    Close tab",10
    db "  Ctrl+Tab  Next tab",10
    db "  Ctrl+Q    Quit",10
    db "  chymSh    Start chymSh session",10
    db "  ssh       Start SSH session",10,0

; Color palette
color_table:
    db "black",0,0,0         ; 0: black
    db "red",0,0,0           ; 1: red
    db "green",0,0,0         ; 2: green
    db "yellow",0,0,0        ; 3: yellow
    db "blue",0,0,0          ; 4: blue
    db "magenta",0,0,0       ; 5: magenta
    db "cyan",0,0,0          ; 6: cyan
    db "white",0,0,0         ; 7: white
    db "bright",0,0,0        ; 8: bright
    db "brightred",0,0,0     ; 9: bright red
    db "brightgreen",0,0,0   ; 10: bright green
    db "brightyellow",0,0,0  ; 11: bright yellow
    db "brightblue",0,0,0    ; 12: bright blue
    db "brightmagenta",0,0,0 ; 13: bright magenta
    db "brightcyan",0,0,0    ; 14: bright cyan
    db "brightwhite",0,0,0   ; 15: bright white

; Cursor shapes
cursor_normal: db 0x0D, 0x0A
cursor_block:   db 0x0A, 0x0D
cursor_underline: db 0x5F, 0x00

section .bss
screen_buffer: resb TERM_BUFFER_SIZE * 4     ; 80*25*4 = 8000 bytes
screen_backup: resb TERM_BUFFER_SIZE * 4     ; for scrolling

; Tab slots
tabs: resb tab_size * MAX_TABS
sessions: resb session_size * MAX_SESSIONS

; Input buffer
input_buffer: resb 4096
escape_buffer: resb 64

; Free lists for buddy allocator
free_lists: resq (BUDDY_MAX_ORDER - BUDDY_MIN_ORDER + 1)

section .text
global _start

_start:
    mov rdi, 1
    mov rsi, term_banner
    call print_string

    call term_mem_init
    call term_init
    call wasm_context_init

.main_loop:
    call term_read_input
    call term_process_input
    call term_render

    jmp .main_loop

; ============================================================
;           ASM Layer: System Calls
; ============================================================

; sys_read - Read from file descriptor
; Input: rdi = fd, rsi = buffer, rdx = count
; Output: rax = bytes read
sys_read:
    push rdi
    mov rax, 0              ; sys_read
    syscall
    pop rdi
    ret

; sys_write - Write to file descriptor
; Input: rdi = fd, rsi = buffer, rdx = count
; Output: rax = bytes written
sys_write:
    push rdi
    mov rax, 1              ; sys_write
    syscall
    pop rdi
    ret

; sys_open - Open file
; Input: rdi = path, rsi = flags, rdx = mode
; Output: rax = fd or error
sys_open:
    push rdi
    mov rax, 2              ; sys_open
    syscall
    pop rdi
    ret

; sys_close - Close file descriptor
; Input: rdi = fd
sys_close:
    push rdi
    mov rax, 3              ; sys_close
    syscall
    pop rdi
    ret

; sys_mmap - Memory map
; Input: rdi = addr, rsi = length, rdx = prot, rcx = flags, r8 = fd, r9 = offset
; Output: rax = mapped address or error
sys_mmap:
    push rdi
    mov rax, 9              ; sys_mmap
    syscall
    pop rdi
    ret

; sys_brk - Change data segment size
; Input: rdi = new_brk
; Output: rax = new brk value
sys_brk:
    mov rax, 12             ; sys_brk
    syscall
    ret

; sys_exit - Exit process
; Input: rdi = exit code
sys_exit:
    mov rax, 60             ; sys_exit
    syscall
    ret

; sys_ioctl - Device control
; Input: rdi = fd, rsi = request, rdx = arg
sys_ioctl:
    mov rax, 16             ; sys_ioctl
    syscall
    ret

; sys_fcntl - File control
; Input: rdi = fd, rsi = cmd, rdx = arg
sys_fcntl:
    mov rax, 72             ; sys_fcntl
    syscall
    ret

; sys_dup - Duplicate file descriptor
; Input: rdi = oldfd
; Output: rax = newfd
sys_dup:
    mov rax, 32             ; sys_dup
    syscall
    ret

; sys_dup2 - Duplicate file descriptor to specific fd
; Input: rdi = oldfd, rsi = newfd
sys_dup2:
    mov rax, 33            ; sys_dup2
    syscall
    ret

; sys_pipe - Create pipe
; Input: rdi = pipefd[2]
; Output: rax = 0 on success
sys_pipe:
    mov rax, 22            ; sys_pipe
    syscall
    ret

; sys_fork - Fork process
sys_fork:
    mov rax, 57            ; sys_fork
    syscall
    ret

; sys_execve - Execute program
; Input: rdi = path, rsi = argv[], rdx = envp[]
sys_execve:
    mov rax, 59            ; sys_execve
    syscall
    ret

; sys_wait4 - Wait for process
; Input: rdi = pid, rsi = status, rdx = options
sys_wait4:
    mov rax, 61            ; sys_wait4
    syscall
    ret

; sys_getpid - Get process ID
sys_getpid:
    mov rax, 39            ; sys_getpid
    syscall
    ret

; ============================================================
;           ASM Layer: Terminal Initialization
; ============================================================

term_init:
    push rax
    push rbx
    push rcx

    ; Initialize tabs
    xor rcx, rcx
.init_tabs:
    cmp rcx, MAX_TABS
    jge .init_sessions

    imul rax, rcx, tab_size
    lea rbx, [tabs + rax]

    mov word [rbx + tab.id], cx
    mov qword [rbx + tab.title], 0
    mov word [rbx + tab.session_id], 0
    mov word [rbx + tab.cursor_x], 0
    mov word [rbx + tab.cursor_y], 0
    mov qword [rbx + tab.screen_buf], screen_buffer
    mov word [rbx + tab.scroll_top], 0
    mov word [rbx + tab.scroll_bottom], TERM_HEIGHT - 1
    mov byte [rbx + tab.active], 0

    inc rcx
    jmp .init_tabs

.init_sessions:
    xor rcx, rcx
.init_sessions_loop:
    cmp rcx, MAX_SESSIONS
    jge .init_screen

    imul rax, rcx, session_size
    lea rbx, [sessions + rax]

    mov word [rbx + session.id], cx
    mov byte [rbx + session.type], 0
    mov byte [rbx + session.state], 0
    mov qword [rbx + session.pid], 0
    mov word [rbx + session.pty_fd], 0

    inc rcx
    jmp .init_sessions_loop

.init_screen:
    ; Clear screen buffer
    mov rdi, screen_buffer
    mov rsi, TERM_BUFFER_SIZE * 4
    xor rax, rax
    call memset

    ; Create first tab
    call tab_create
    test rax, rax
    jz .fail

    movzx rbx, byte [current_tab]
    imul rbx, tab_size
    mov byte [tabs + rbx + tab.active], 1

    pop rcx
    pop rbx
    pop rax
    ret

.fail:
    xor rax, rax
    pop rcx
    pop rbx
    pop rax
    ret

current_tab: db 0

; ============================================================
;           ASM Layer: Memory Management (Buddy)
; ============================================================

term_mem_init:
    push rax
    push rcx

    ; Initialize free lists
    xor rcx, rcx
.init_free_lists:
    cmp ecx, BUDDY_MAX_ORDER - BUDDY_MIN_ORDER + 1
    jge .done

    mov qword [free_lists + rcx * 8], 0

    inc rcx
    jmp .init_free_lists

.done:
    pop rcx
    pop rax
    ret

; buddy_alloc - Allocate memory using buddy system
; Input: rdi = size
; Output: rax = pointer or NULL
buddy_alloc:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi

    ; Calculate required order
    call size_to_order
    mov [rbp-16], eax

    ; Find or allocate block
    movzx eax, byte [rbp-16]
    call buddy_find_free
    test rax, rax
    jnz .found

    ; Try higher order
    movzx eax, byte [rbp-16]
.try_higher:
    inc eax
    cmp eax, BUDDY_MAX_ORDER
    jg .fail

    call buddy_find_free
    test rax, rax
    jz .try_higher

    ; Split block
    call buddy_split
    test rax, rax
    jz .fail

.found:
    ; Mark as allocated
    mov byte [rax + buddy_block.is_free], 0

    ; Remove from free list
    mov rcx, [rax + buddy_block.prev]
    mov rdx, [rax + buddy_block.next]
    test rcx, rcx
    jnz .has_prev
    ; rax was head of list
    movzx ebx, byte [rax + buddy_block.order]
    sub ebx, BUDDY_MIN_ORDER
    mov [free_lists + rbx * 8], rdx
    jmp .done_remove

.has_prev:
    test rdx, rdx
    jnz .has_both
    mov [rcx + buddy_block.next], 0
    jmp .done_remove

.has_both:
    mov [rcx + buddy_block.next], rdx
    mov [rdx + buddy_block.prev], rcx

.done_remove:
    leave
    ret

.fail:
    xor rax, rax
    leave
    ret

; size_to_order - Convert size to buddy order
; Input: rdi = size
; Output: eax = order
size_to_order:
    push rdx

    mov eax, edi
    bsr eax, eax
    cmp edi, 1
    jne .not_one
    mov eax, 0
    jmp .done

.not_one:
    inc eax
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

; buddy_find_free - Find free block of given order
; Input: eax = order
; Output: rax = block pointer or NULL
buddy_find_free:
    push rbx
    push rcx

    movzx rcx, al
    sub cl, BUDDY_MIN_ORDER

    mov rax, [free_lists + rcx * 8]
    test rax, rax
    jnz .found

    ; Try to split higher order
    cmp al, BUDDY_MAX_ORDER
    jge .not_found

    inc eax
    call buddy_find_free
    test rax, rax
    jz .not_found

    ; Split it
    push rax
    call buddy_split
    pop rcx

    not_found:
    xor rax, rax

.found:
    pop rcx
    pop rbx
    ret

; buddy_split - Split block
; Input: rdi = block pointer
; Output: rax = low block, high block goes to free list
buddy_split:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi

    ; Check if can split
    movzx eax, byte [rdi + buddy_block.order]
    cmp al, BUDDY_MIN_ORDER
    jle .cannot_split

    ; Calculate buddy address
    mov rax, [rbp-8]
    movzx rcx, byte [rax + buddy_block.order]
    mov rdx, 1
    shl rdx, cl         ; size = 2^order * 4096
    shr rdx, 1          ; half size

    ; High buddy address
    mov rbx, rax
    add rbx, rdx

    ; Initialize high buddy
    dec byte [rbx + buddy_block.order]
    mov byte [rbx + buddy_block.is_free], 1
    mov qword [rbx + buddy_block.next], 0
    mov qword [rbx + buddy_block.prev], 0

    ; Add high buddy to free list
    movzx rcx, byte [rbx + buddy_block.order]
    sub cl, BUDDY_MIN_ORDER
    mov rdx, [free_lists + rcx * 8]
    mov [rbx + buddy_block.next], rdx
    test rdx, rdx
    jnz .has_head
    mov [free_lists + rcx * 8], rbx
    jmp .split_low

.has_head:
    mov [rdx + buddy_block.prev], rbx

.split_low:
    ; Reduce order of low block
    mov rax, [rbp-8]
    dec byte [rax + buddy_block.order]

    leave
    ret

.cannot_split:
    xor rax, rax
    leave
    ret

; buddy_free - Free memory block
; Input: rdi = block pointer
buddy_free:
    push rbp
    mov rbp, rsp

    ; Mark as free
    mov byte [rdi + buddy_block.is_free], 1

    ; Get order and add to free list
    movzx rax, byte [rdi + buddy_block.order]
    sub al, BUDDY_MIN_ORDER
    mov rcx, [free_lists + rax * 8]
    mov [rdi + buddy_block.next], rcx
    mov [rdi + buddy_block.prev], 0
    test rcx, rcx
    jnz .has_next
    mov [free_lists + rax * 8], rdi
    jmp .try_merge

.has_next:
    mov [rcx + buddy_block.prev], rdi

.try_merge:
    ; Try to coalesce with buddy
    call buddy_merge
    test rax, rax
    jz .done

    ; Recursively merge
.merge_loop:
    call buddy_merge
    test rax, rax
    jnz .merge_loop

.done:
    leave
    ret

; buddy_merge - Merge with buddy
; Input: rdi = block pointer
; Output: rax = merged block or NULL
buddy_merge:
    push rbp
    mov rbp, rsp
    sub rsp, 16

    mov [rbp-8], rdi

    ; Calculate buddy address
    mov rax, [rbp-8]
    movzx rcx, byte [rax + buddy_block.order]
    mov rdx, 1
    shl rdx, cl
    mov rsi, rdx
    shr rdx, 1           ; half = block_size / 2

    ; Determine if low or high buddy
    test rax, rsi
    jnz .is_high

    ; Low buddy, buddy is at addr + half
    add rax, rdx
    jmp .check_buddy

.is_high:
    sub rax, rdx

.check_buddy:
    ; Check if buddy is free and same order
    cmp byte [rax + buddy_block.is_free], 1
    jne .cannot_merge

    movzx rcx, byte [rax + buddy_block.order]
    movzx rdx, byte [rbp-8 + buddy_block.order]
    cmp rcx, rdx
    jne .cannot_merge

    ; Remove buddy from free list
    mov rcx, [rax + buddy_block.next]
    mov rdx, [rax + buddy_block.prev]
    test rcx, rcx
    jnz .buddy_has_next
    movzx rbx, byte [rax + buddy_block.order]
    sub bl, BUDDY_MIN_ORDER
    mov [free_lists + rbx * 8], rdx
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
    ; Merge - return the lower address
    mov rax, [rbp-8]
    and rax, rsi          ; Clear bit to get base

    ; Increase order
    inc byte [rax + buddy_block.order]

    jmp .done

.cannot_merge:
    xor rax, rax

.done:
    leave
    ret

memset:
    push rdi
    push rcx
    mov rcx, rsi
    rep stosb
    pop rcx
    pop rdi
    ret

; ============================================================
;           ASM Layer: Screen Rendering
; ============================================================

term_render:
    push rax
    push rbx
    push rcx
    push rdx

    call render_title_bar

    ; Move cursor to content area (row 3)
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '3'
    call putchar
    mov al, ';'
    call putchar
    mov al, '1'
    call putchar
    mov al, 'H'
    call putchar

    ; Render screen buffer
    mov rbx, screen_buffer
    mov rcx, TERM_BUFFER_SIZE

.render_loop:
    dec rcx
    js .render_done

    movzx eax, word [rbx + rcx * 4 + term_cell.char]
    test eax, eax
    jz .render_loop

    mov al, ah
    test al, al
    jz .char_8bit
    call putchar

.char_8bit:
    mov al, ' '
    call putchar

    jmp .render_loop

.render_done:
    ; Update cursor position
    call update_cursor

    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

; ============================================================
;           Title Bar Rendering (Material 3 Morandi)
; ============================================================

render_title_bar:
    push rax
    push rdx

    ; Move cursor to row 1
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '1'
    call putchar
    mov al, ';'
    call putchar
    mov al, '1'
    call putchar
    mov al, 'H'
    call putchar

    ; Clear title bar line
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '2'
    call putchar
    mov al, 'K'
    call putchar

    ; === LEFT SIDE: Apple-style traffic light buttons ===
    ; Close button (●) at position 2
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '1'
    call putchar
    mov al, ';'
    call putchar
    mov al, '2'
    call putchar
    mov al, 'H'
    call putchar

    ; Draw close button (red ●)
    mov al, 0xE2
    call putchar
    mov al, 0x97
    call putchar
    mov al, 0x8C
    call putchar

    ; Minimize button (●) at position 5
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '1'
    call putchar
    mov al, ';'
    call putchar
    mov al, '5'
    call putchar
    mov al, 'H'
    call putchar

    ; Draw minimize button (yellow ●)
    mov al, 0xE2
    call putchar
    mov al, 0x97
    call putchar
    mov al, 0x8C
    call putchar

    ; Maximize button (●) at position 8
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '1'
    call putchar
    mov al, ';'
    call putchar
    mov al, '8'
    call putchar
    mov al, 'H'
    call putchar

    ; Draw maximize button (green ●)
    mov al, 0xE2
    call putchar
    mov al, 0x97
    call putchar
    mov al, 0x8C
    call putchar

    ; === CENTER: Title text (centered, slightly left) ===
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '1'
    call putchar
    mov al, ';'
    call putchar
    mov al, '2'
    call putchar
    mov al, '5'
    call putchar
    mov al, 'H'
    call putchar

    ; Print title - "chymTerm"
    mov rsi, .title_text
    call print_string

.title_text:
    db "  chymTerm - Material 3 Morandi", 0

    ; === RIGHT SIDE: Window control buttons ===
    ; Position at column 72
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '1'
    call putchar
    mov al, ';'
    call putchar
    mov al, '7'
    call putchar
    mov al, '2'
    call putchar
    mov al, 'H'
    call putchar

    ; Minimize button (purple dash ─)
    mov al, 0xE2
    call putchar
    mov al, 0x80
    call putchar
    mov al, 0x94
    call putchar
    call putchar

    ; Space
    call putchar

    ; Maximize button (green hollow rectangle)
    mov al, 0xE2
    call putchar
    mov al, 0x94
    call putchar
    mov al, 0x81
    call putchar
    mov al, ' '
    call putchar
    mov al, 0xE2
    call putchar
    mov al, 0x94
    call putchar
    mov al, 0x84
    call putchar

    ; Space
    call putchar

    ; Close button (red ×)
    mov al, 0xC3
    call putchar
    mov al, 0x97
    call putchar

    ; Draw thin mint green separator line at row 2
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '2'
    call putchar
    mov al, ';'
    call putchar
    mov al, '1'
    call putchar
    mov al, 'H'
    call putchar

    ; Set mint green color
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '9'
    call putchar
    mov al, '2'
    call putchar
    mov al, 'm'
    call putchar

    ; Draw separator line
    mov rdx, 80
.draw_line:
    dec rdx
    jz .line_done

    mov al, 0xE2
    call putchar
    mov al, 0x94
    call putchar
    mov al, 0x80
    call putchar

    jmp .draw_line

.line_done:
    ; Reset colors
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '0'
    call putchar
    mov al, 'm'
    call putchar

    call render_dot_grid

    pop rdx
    pop rax
    ret

; ============================================================
;           Dot Grid Background Renderer
; ============================================================
; Dot grid pattern:
; - English char: aligned to 2 dots width
; - Chinese char: aligned to 3 dots (2 positions) width
; ============================================================

render_dot_grid:
    push rax
    push rbx
    push rcx
    push rdx

    ; Move to row 3 (after title bar)
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '3'
    call putchar
    mov al, ';'
    call putchar
    mov al, '1'
    call putchar
    mov al, 'H'
    call putchar

    ; Set dot color (subtle gray)
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '9'
    call putchar
    mov al, '0'
    call putchar
    mov al, 'm'
    call putchar

    ; Row counter
    mov bx, 3

.dot_row_loop:
    cmp bx, TERM_HEIGHT
    jge .dot_done

    ; Move to beginning of row
    push rbx
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    pop rbx

    movzx ax, bx
    call putdec

    mov al, ';'
    call putchar
    mov al, '1'
    call putchar
    mov al, 'H'
    call putchar

    ; Column counter
    mov cx, 0

.dot_col_loop:
    cmp cx, TERM_WIDTH
    jge .dot_row_done

    ; Draw dot (·)
    mov al, 0xC2
    call putchar
    mov al, 0xB7
    call putchar

    ; Advance by dot width
    add cx, DOT_WIDTH

    jmp .dot_col_loop

.dot_row_done:
    inc bx
    jmp .dot_row_loop

.dot_done:
    ; Reset color
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar
    mov al, '0'
    call putchar
    mov al, 'm'
    call putchar

    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

; update_cursor - Update cursor position
update_cursor:
    push rax
    push rdx

    ; Get current tab
    movzx rdx, byte [current_tab]
    imul rdx, tab_size
    lea rdx, [tabs + rdx]

    ; CSI cursor position: ESC [ Y ; X H
    mov al, VT100_ESC
    call putchar
    mov al, VT100_CSI
    call putchar

    ; Row
    movzx ax, word [rdx + tab.cursor_y]
    inc ax                  ; 1-based
    call putdec

    mov al, ';'
    call putchar

    ; Column
    movzx ax, word [rdx + tab.cursor_x]
    inc ax                  ; 1-based
    call putdec

    mov al, 'H'
    call putchar

    pop rdx
    pop rax
    ret

putchar:
    push rax
    push rdi
    push rsi
    push rdx

    mov byte [char_buf], al
    mov rsi, char_buf
    mov rdx, 1
    call sys_write

    pop rdx
    pop rsi
    pop rdi
    pop rax
    ret

putdec:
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

    mov r8, rcx

.print_loop:
    pop rax
    add al, '0'
    call putchar
    dec r8
    jnz .print_loop

    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

char_buf: db 0

; ============================================================
;           ASM Layer: Input Processing
; ============================================================

term_read_input:
    push rax
    push rdi
    push rsi
    push rdx

    mov rsi, input_buffer
    mov rdx, 4096
    call sys_read

    test rax, rax
    jz .done

    mov qword [input_len], rax

.done:
    pop rdx
    pop rsi
    pop rdi
    pop rax
    ret

input_len: dq 0

term_process_input:
    push rsi
    push rcx

    mov rsi, input_buffer
    mov rcx, [input_len]

    xor rbx, rbx

.process_loop:
    cmp rbx, rcx
    jge .done

    movzx eax, byte [rsi + rbx]
    inc rbx

    ; Check for ESC
    cmp al, VT100_ESC
    je .escape_seq

    ; Check for Ctrl+C
    cmp al, 'c' & 0x1F
    je .handle_ctrl_c

    ; Check for Ctrl+D
    cmp al, 'd' & 0x1F
    je .handle_ctrl_d

    ; Check for Ctrl+T (new tab)
    cmp al, 't' & 0x1F
    je .handle_ctrl_t

    ; Check for Ctrl+W (close tab)
    cmp al, 'w' & 0x1F
    je .handle_ctrl_w

    ; Check for Tab
    cmp al, 0x09
    je .handle_tab

    ; Regular character
    call term_put_char

    jmp .process_loop

.escape_seq:
    mov byte [escape_len], 0
    call read_escape_chars
    call process_escape
    jmp .process_loop

.done:
    pop rcx
    pop rsi
    ret

escape_len: db 0

read_escape_chars:
    push rax
    push rcx

    mov rcx, 10             ; Max escape sequence length
.escape_loop:
    dec rcx
    jz .done

    ; Non-blocking read
    call try_read_char
    test eax, eax
    jz .done

    mov byte [escape_buffer + 10 - rcx], al
    inc byte [escape_len]

    ; Check if complete
    cmp al, 'A'
    jl .maybe_csi
    cmp al, 'z'
    jg .maybe_csi
    jmp .done

.maybe_csi:
    cmp al, '['
    je .done

    jmp .escape_loop

.done:
    pop rcx
    pop rax
    ret

try_read_char:
    push rdi
    mov rdi, input_buffer
    call sys_read
    pop rdi
    ret

process_escape:
    push rax
    push rsi

    movzx ecx, byte [escape_len]
    lea rsi, [escape_buffer + 10 - rcx]

    ; Check for arrow keys
    cmp byte [rsi], 'O'
    jne .not_arrow

    inc rsi
    cmp byte [rsi], 'A'
    je .arrow_up
    cmp byte [rsi], 'B'
    je .arrow_down
    cmp byte [rsi], 'C'
    je .arrow_right
    cmp byte [rsi], 'D'
    je .arrow_left

.arrow_up:
    call cursor_up
    jmp .done_escape

.arrow_down:
    call cursor_down
    jmp .done_escape

.arrow_right:
    call cursor_right
    jmp .done_escape

.arrow_left:
    call cursor_left
    jmp .done_escape

.not_arrow:
    ; TODO: Handle other escape sequences
    ; CSI sequences: ESC [ ...
    cmp byte [rsi], '['
    jne .done_escape

    ; Parse CSI parameters
    ; ESC [ params ; ... letter

.done_escape:
    pop rsi
    pop rax
    ret

cursor_up:
    push rdx
    movzx rdx, byte [current_tab]
    imul rdx, tab_size
    dec word [tabs + rdx + tab.cursor_y]
    pop rdx
    ret

cursor_down:
    push rdx
    movzx rdx, byte [current_tab]
    imul rdx, tab_size
    inc word [tabs + rdx + tab.cursor_y]
    pop rdx
    ret

cursor_right:
    push rdx
    movzx rdx, byte [current_tab]
    imul rdx, tab_size
    inc word [tabs + rdx + tab.cursor_x]
    pop rdx
    ret

cursor_left:
    push rdx
    movzx rdx, byte [current_tab]
    imul rdx, tab_size
    dec word [tabs + rdx + tab.cursor_x]
    pop rdx
    ret

.handle_ctrl_c:
    ; Send SIGINT
    jmp .done

.handle_ctrl_d:
    ; EOF
    jmp .done

.handle_ctrl_t:
    call tab_create
    jmp .done

.handle_ctrl_w:
    call tab_close
    jmp .done

.handle_tab:
    ; Tab completion
    call tab_complete
    jmp .done

term_put_char:
    push rdx

    movzx rdx, byte [current_tab]
    imul rdx, tab_size
    lea rdx, [tabs + rdx]

    ; Get screen buffer
    movzx eax, word [rdx + tab.cursor_x]
    movzx ebx, word [rdx + tab.cursor_y]
    imul ebx, TERM_WIDTH
    add eax, ebx

    ; Store character
    mov word [screen_buffer + eax * 4 + term_cell.char], ax

    ; Advance cursor
    inc word [rdx + tab.cursor_x]
    cmp word [rdx + tab.cursor_x], TERM_WIDTH
    jl .no_wrap

    mov word [rdx + tab.cursor_x], 0
    inc word [rdx + tab.cursor_y]
    cmp word [rdx + tab.cursor_y], TERM_HEIGHT
    jl .no_wrap

    ; Scroll
    dec word [rdx + tab.cursor_y]
    call term_scroll

.no_wrap:
    pop rdx
    ret

term_scroll:
    push rsi
    push rdi
    push rcx

    ; Copy screen up one line
    mov rsi, screen_buffer + TERM_WIDTH * 4
    mov rdi, screen_buffer
    mov rcx, (TERM_HEIGHT - 1) * TERM_WIDTH * 4
    rep movsb

    ; Clear last line
    mov rdi, screen_buffer + (TERM_HEIGHT - 1) * TERM_WIDTH * 4
    mov rcx, TERM_WIDTH * 4
    xor rax, rax
    rep stosb

    pop rcx
    pop rdi
    pop rsi
    ret

; ============================================================
;           ASM Layer: Tab Management
; ============================================================

tab_create:
    push rbx
    push rcx

    ; Find empty tab slot
    xor rcx, rcx
.find_empty:
    cmp rcx, MAX_TABS
    jge .fail

    imul rbx, rcx, tab_size
    cmp byte [tabs + rbx + tab.active], 0
    je .found

    inc rcx
    jmp .find_empty

.found:
    ; Initialize tab
    mov word [tabs + rbx + tab.id], cx
    mov word [tabs + rbx + tab.cursor_x], 0
    mov word [tabs + rbx + tab.cursor_y], 0
    mov qword [tabs + rbx + tab.screen_buf], screen_buffer
    mov word [tabs + rbx + tab.scroll_top], 0
    mov word [tabs + rbx + tab.scroll_bottom], TERM_HEIGHT - 1
    mov byte [tabs + rbx + tab.active], 1

    ; Set as current tab
    mov byte [current_tab], cl

    movzx rax, cx
    jmp .done

.fail:
    xor rax, rax

.done:
    pop rcx
    pop rbx
    ret

tab_close:
    push rbx
    push rcx

    movzx rcx, byte [current_tab]
    imul rbx, rcx, tab_size

    ; Don't close last tab
    cmp word [tab_count], 1
    je .done

    ; Mark as inactive
    mov byte [tabs + rbx + tab.active], 0

    ; Switch to previous tab
    dec rcx
    cmp rcx, 0
    jge .switch_to

    mov cx, [tab_count]
    dec cx

.switch_to:
    mov byte [current_tab], cl

.done:
    pop rcx
    pop rbx
    ret

tab_count: dw 1

tab_complete:
    ret

; ============================================================
;           WASM Context Management
; ============================================================

wasm_context_init:
    push rax

    mov qword [wasm.ctx.heap_base], WASM_HEAP_BASE
    mov qword [wasm.ctx.heap_size], WASM_HEAP_SIZE
    mov qword [wasm.ctx.table_base], WASM_TABLE_BASE
    mov byte [wasm.ctx.module_loaded], 0

    pop rax
    ret

wasm.ctx: istruc wasm_context
    at wasm_context.heap_base, dq WASM_HEAP_BASE
    at wasm_context.heap_size, dq WASM_HEAP_SIZE
    at wasm_context.table_base, dq WASM_TABLE_BASE
    at wasm_context.module_loaded, db 0
    at wasm_context.instance, dq 0
    at wasm_context.memory, dq 0
iend

; WASM function exports (stubs)
wasm_tab_create:
    call tab_create
    ret

wasm_tab_switch:
    ret

wasm_session_create:
    ret

wasm_chym_call:
    ret

%macro istruc 1
    db 0
%endmacro

%macro iend 0
%endmacro

print_string:
    push rax
    push rdx
    mov rax, 1
    call strlen
    mov rdx, rax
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
