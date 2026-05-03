; chymCode IDE Core
; Zed + org-mode + AI 风格的内置 IDE
; Version: 2026.3.12
; Memory Manager: jemalloc-style (Multi-thread arenas + Tcache)

%define JEMALLOC_ARENA_COUNT    4
%define TCACHE_HELP_COUNT       64
%define BIN_COUNT               32
%define BIN_SMALL_MAX    1032
%define SC_LG_QUANTUM    4

; ============================================================
;           Editor Constants
; ============================================================
%define EDITOR_MAX_LINES        10000
%define EDITOR_MAX_COLS         500
%define EDITOR_BUFFER_SIZE      (EDITOR_MAX_LINES * EDITOR_MAX_COLS)
%define EDITOR_TAB_SIZE         4
%define EDITOR_UNDO_LEVELS      100

; ============================================================
;           Material 3 Expressive UI Constants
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

; Material 3 Morandi Light Colors (White + Mint Green)
%define COLOR_BG_PRIMARY       0xF8FAFAF8      ; 白色带微绿 (Mint Cream)
%define COLOR_BG_SECONDARY     0xF0F5F3F0    ; 浅薄荷灰
%define COLOR_BG_TERTIARY       0xFFE8F5E9    ; 极浅薄荷 (hover)
%define COLOR_SURFACE           0xFFFFFFFF      ; 纯白
%define COLOR_SURFACE_MINT      0xFFE8F5E9    ; 薄荷绿表面

; Dot color (subtle gray)
%define DOT_COLOR             0xC8D0D4        ; 点阵颜色 (浅灰)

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

; Text colors
%define COLOR_TEXT_PRIMARY     0x2D3436        ; 主文字
%define COLOR_TEXT_SECONDARY   0x636E72        ; 次文字
%define COLOR_TEXT_DISABLED     0xB2BEC3        ; 禁用文字

; Syntax highlighting
%define SYNTAX_DEFAULT      0
%define SYNTAX_KEYWORD       1
%define SYNTAX_STRING        2
%define SYNTAX_NUMBER        3
%define SYNTAX_COMMENT       4
%define SYNTAX_FUNCTION      5
%define SYNTAX_TYPE          6
%define SYNTAX_OPERATOR      7

; Material 3 Color Palette
%define COLOR_ERROR           0xE74C3C
%define COLOR_WARNING         0xF39C12
%define COLOR_SUCCESS         0x27AE60
%define COLOR_INFO            0x3498DB

; Typography
%define FONT_TITLE           16
%define FONT_BODY            14
%define FONT_CODE            13
%define FONT_CAPTION         12

; ============================================================
;           Data Structures
; ============================================================

; Editor line
struc editor_line
    .text:          dq 0           ; 文本内容指针
    .length:       dw 0           ; 实际长度
    .allocated:    dw 0           ; 分配大小
    .modified:     db 0           ; 修改标记
    .syntax:       db 0           ; 语法类型
    .padding:      db 0
ends

; Cursor
struc cursor
    .x:            dw 0           ; 列
    .y:            dw 0           ; 行
    .screen_x:    dw 0           ; 屏幕列
ends

; Editor state
struc editor_state
    .cx:           dw 0           ; cursor x
    .cy:           dw 0           ; cursor y
    .screen_cx:    dw 0           ; screen cursor x
    .rowoff:       dw 0           ; row offset
    .coloff:       dw 0           ; col offset
    .numlines:     dw 0           ; total lines
    .dirty:        db 0           ; modified flag
    .filename:     dq 0           ; filename pointer
    .tab_size:     db 4           ; tab size
    .mode:         db 0           ; 0=normal, 1=insert, 2=visual
ends

; AI context
struc ai_context
    .enabled:      db 0
    .model:        dq 0           ; model name
    .api_endpoint: dq 0
    .api_key:      dq 0
    .history:      dq 0           ; chat history
    .history_len:  dd 0
ends

; Tcache entry
struc tcache_entry
    .ptr:           dq 0
    .size:          dd 0
ends

; Thread cache
struc tcache
    .thread_id:     dq 0
    .prof_active:   db 0
    .fill_count:    db 0
    .dallocs:       dq 0
    .alloc_count:   dq 0
    .entries:       dq TCACHE_HELP_COUNT
ends

; Extent
struc extent
    .e_addr:        dq 0
    .e_size:       dq 0
    .e_prev:        dq 0
    .e_next:        dq 0
    .e_arena:       dq 0
ends

; Bin
struc bin
    .lock:          dq 0
    .slab_cur:      dq 0
    .slab_default:   dq 0
    .nfree:         dq 0
    .reg0_offset:   dq 0
    .reg_interval:  dq 0
    .size_class:    dd 0
    .nregs:         dd 0
ends

; Arena
struc arena
    .mutex:         dq 0
    .bins:          dq BIN_COUNT * 64
    .mapped:       dq 0
ends

; ============================================================
;           Section .data
; ============================================================
section .data

ide_banner:
    db "========================================",10
    db "  chymCode IDE - Chym Language Editor",10
    db "  Version: 2026.3.12",10
    db "  Memory: jemalloc-style Arena + Tcache",10
    db "========================================",10,0

ide_help:
    db "chymCode Commands:",10
    db "  Ctrl+S    Save file",10
    db "  Ctrl+O    Open file",10
    db "  Ctrl+Q    Quit",10
    db "  Ctrl+X    Cut",10
    db "  Ctrl+C    Copy",10
    db "  Ctrl+V    Paste",10
    db "  Ctrl+Z    Undo",10
    db "  Ctrl+.    AI Assistant",10
    db "  Ctrl+P    Command palette",10
    db "  Tab       Complete",10,0

ide_mode_normal: db "NORMAL",0
ide_mode_insert: db "INSERT",0
ide_mode_visual: db "VISUAL",0
ide_mode_ai: db "AI",0

ide_welcome:
    db "Welcome to chymCode!",10
    db "Type Ctrl+. for AI assistant, Ctrl+P for commands",10,0

; Size classes
size_classes:
    dd 16,    16,     256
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
    dd 288,   8,      4608
    dd 320,   8,      5120
    dd 352,   8,      5632
    dd 384,   8,      6144
    dd 416,   8,      6656
    dd 448,   8,      7168
    dd 480,   8,      7680
    dd 512,   8,      8192
    dd 1024,  4,      12288
    dd 2048,  4,      16384
    dd 3072,  4,      24576
    dd 4096,  1,      32768
    dd 8192,  1,      65536
    dd 12288, 1,      98304
    dd 16384, 1,      131072
    dd 32768, 1,      262144

section .bss
editor_buf: resb EDITOR_BUFFER_SIZE
undo_stack: resb EDITOR_UNDO_LEVELS * 16

section .text
global _start

_start:
    mov rdi, 1
    mov rsi, ide_banner
    call print_string

    call chymcode_mem_init
    call editor_init

.main_loop:
    call editor_render
    call editor_read_key
    call editor_process_key

    jmp .main_loop

; ============================================================
;           Memory Manager (jemalloc-style)
; ============================================================

chymcode_mem_init:
    push rax
    push rcx

    mov byte [code_mem_ready], 1

    xor rcx, rcx
.init_arenas:
    cmp rcx, JEMALLOC_ARENA_COUNT
    jge .init_tcache

    inc rcx
    jmp .init_arenas

.init_tcache:
    call tcache_init
    mov [thread_local_tcache], rax

    pop rcx
    pop rax
    ret

tcache_init:
    push rdi

    mov rdi, TCACHE_HELP_COUNT * tcache_entry_size + tcache_size
    call sys_alloc
    test rax, rax
    jz .fail

    mov qword [rax + tcache.thread_id], 0
    mov byte [rax + tcache.prof_active], 0
    mov byte [rax + tcache.fill_count], 0
    mov qword [rax + tcache.dallocs], 0
    mov qword [rax + tcache.alloc_count], 0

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

chymcode_alloc:
    push rbp
    mov rbp, rsp

    cmp rdi, BIN_SMALL_MAX
    jg .alloc_large

    call tcache_alloc
    test rax, rax
    jnz .done

    call arena_alloc

.done:
    leave
    ret

.alloc_large:
    call chymcode_alloc_large
    jmp .done

tcache_alloc:
    push rbx
    push rcx

    mov rbx, [thread_local_tcache]
    test rbx, rbx
    jz .fail

    mov eax, edi
    sub eax, 1
    shr eax, 4
    cmp eax, BIN_COUNT
    jge .fail

    imul rax, tcache_entry_size
    add rax, rbx
    add rax, tcache.entries

    mov rcx, [rax + tcache_entry.ptr]
    test rcx, rcx
    jz .fail

    dec byte [rbx + tcache.fill_count]
    mov rdx, [rcx]
    mov [rax + tcache_entry.ptr], rdx

    inc qword [rbx + tcache.alloc_count]
    mov rax, rcx
    jmp .done

.fail:
    xor rax, rax

.done:
    pop rcx
    pop rbx
    leave
    ret

chymcode_alloc_large:
    push rbp
    mov rbp, rsp

    mov rax, rdi
    add rax, 4095
    and rax, -4096

    call sys_alloc
    test rax, rax
    jz .fail

    leave
    ret

.fail:
    xor rax, rax
    leave
    ret

arena_alloc:
    push rbp
    mov rbp, rsp

    mov rdi, 4096
    call sys_alloc
    test rax, rax
    jz .fail

    leave
    ret

.fail:
    xor rax, rax
    leave
    ret

sys_alloc:
    push rdi

    add qword [code_mapped_size], rdi

    mov rax, [code_base_addr]
    add [code_base_addr], rdi

    pop rdi
    ret

tcache_free:
    push rax
    push rbx
    push rcx

    mov rbx, [thread_local_tcache]
    movzx rcx, byte [rbx + tcache.fill_count]
    cmp rcx, TCACHE_HELP_COUNT
    jge .flush

    mov [rax + tcache_entry.ptr], rdi
    mov [rax + tcache_entry.size], esi
    inc byte [rbx + tcache.fill_count]
    jmp .done

.flush:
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

    mov qword [rax], 0

.next:
    inc ecx
    jmp .flush_loop

.done:
    pop rcx
    pop rbx
    pop rax
    leave
    ret

chymcode_free:
    push rbp
    mov rbp, rsp

    cmp rsi, BIN_SMALL_MAX
    jg .free_large

    call tcache_free
    jmp .done

.free_large:
    call sys_free

.done:
    leave
    ret

sys_free:
    ret

chymcode_thread_init:
    push rax

    call tcache_init
    mov [thread_local_tcache], rax

    mov rax, [thread_local_tcache]
    mov qword [rax + tcache.thread_id], rsp

    pop rax
    ret

; ============================================================
;           Editor Core
; ============================================================

editor_init:
    push rax

    mov word [editor.cur_x], 0
    mov word [editor.cur_y], 0
    mov word [editor.screen_cur_x], 0
    mov word [editor.rowoff], 0
    mov word [editor.coloff], 0
    mov word [editor.numlines], 0
    mov byte [editor.dirty], 0
    mov byte [editor.mode], 0

    call editor_create_row
    test rax, rax
    jz .fail

    mov word [editor.numlines], 1

    pop rax
    ret

.fail:
    xor rax, rax
    pop rax
    ret

editor_create_row:
    push rdi

    mov edi, 128
    call chymcode_alloc
    test rax, rax
    jz .fail

    mov qword [rax], 0
    mov word [rax + editor_line.length], 0
    mov word [rax + editor_line.allocated], 128
    mov byte [rax + editor_line.modified], 0
    mov byte [rax + editor_line.syntax], SYNTAX_DEFAULT

    pop rdi
    ret

.fail:
    xor rax, rax
    pop rdi
    ret

editor_insert_char:
    push rbp
    mov rbp, rsp

    movzx rax, byte [ebp + 16]

    leave
    ret

editor_delete_char:
    push rbp
    mov rbp, rsp

    leave
    ret

editor_insert_row:
    push rbp
    mov rbp, rsp

    leave
    ret

editor_delete_row:
    push rbp
    mov rbp, rsp

    leave
    ret

editor_scroll:
    push rax
    push rbx

    mov ax, [editor.rowoff]
    mov bx, [editor.cy]
    sub bx, ax

    cmp bx, 0
    jl .scroll_up

    cmp bx, 20
    jg .scroll_down

    jmp .done

.scroll_up:
    dec word [editor.rowoff]

.scroll_down:
    inc word [editor.rowoff]

.done:
    pop rbx
    pop rax
    ret

; ============================================================
;           Renderer
; ============================================================

editor_render:
    push rax
    push rbx
    push rcx
    push rdx

    call clear_screen
    call render_dot_grid

    mov bx, [editor.rowoff]
    mov cx, 0

.render_loop:
    cmp cx, 20
    jge .render_done

    movzx rax, word [editor.numlines]
    cmp bx, rax
    jge .render_done

    call render_status_bar

    inc bx
    inc cx
    jmp .render_loop

.render_done:
    call render_status_bar

    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

; ============================================================
;           Dot Grid Background Renderer
; ============================================================
; Dot grid pattern:
; - English char: aligned to 2 dots width
; - Chinese char: aligned to 3 dots (2 positions) width
; - Vertical spacing based on DOT_HEIGHT
; ============================================================

render_dot_grid:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi

    ; Move to row 3 (after title bar) to start grid
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '3'
    call print_char
    mov al, ';'
    call print_char
    mov al, '1'
    call print_char
    mov al, 'H'
    call print_char

    ; Set dot color (subtle gray)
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

    ; Row counter (start from row 3, leave space for title bar)
    mov bx, 3

.row_loop:
    cmp bx, TERM_HEIGHT
    jge .done

    ; Column counter
    mov cx, 0

    ; Move to beginning of row
    push rbx
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    pop rbx

    ; Row position
    movzx ax, bx
    call putdec

    mov al, ';'
    call print_char

    mov al, '1'
    call print_char
    mov al, 'H'
    call print_char

.col_loop:
    cmp cx, TERM_WIDTH
    jge .row_done

    ; Draw dot (·) at current position
    mov al, 0xC2
    call print_char
    mov al, 0xB7
    call print_char

    ; Advance by dot width
    add cx, DOT_WIDTH

    jmp .col_loop

.row_done:
    ; Move to next row
    inc bx
    jmp .row_loop

.done:
    ; Reset color
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '0'
    call print_char
    mov al, 'm'
    call print_char

    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret

render_status_bar:
    push rax
    push rbx
    push rcx
    push rdx

    ; Draw Material 3 title bar with centered text
    ; Background: White (#F8FAFAF8)
    ; Text: Dark gray (#2D3436), centered slightly left

    ; Move cursor to title bar position (row 1)
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '1'
    call print_char
    mov al, ';'
    call print_char
    mov al, '1'
    call print_char
    mov al, 'H'
    call print_char

    ; Clear title bar line
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '2'
    call print_char
    mov al, 'K'
    call print_char

    ; Set background color (white)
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
    mov al, '3'
    call print_char
    mov al, '7'
    call print_char
    mov al, 'm'
    call print_char

    ; Set text color (dark gray #2D3436)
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

    ; === LEFT SIDE: Apple-style traffic light buttons ===
    ; Close button (red circle) at position 2
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '1'
    call print_char
    mov al, ';'
    call print_char
    mov al, '2'
    call print_char
    mov al, 'H'
    call print_char

    ; Draw close button (●)
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x8C
    call print_char

    ; Minimize button (yellow circle) at position 5
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '1'
    call print_char
    mov al, ';'
    call print_char
    mov al, '5'
    call print_char
    mov al, 'H'
    call print_char

    ; Draw minimize button (●)
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x8C
    call print_char

    ; Maximize button (green circle) at position 8
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '1'
    call print_char
    mov al, ';'
    call print_char
    mov al, '8'
    call print_char
    mov al, 'H'
    call print_char

    ; Draw maximize button (●)
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x8C
    call print_char

    ; === CENTER: Title text (centered, slightly left) ===
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '1'
    call print_char
    mov al, ';'
    call print_char
    mov al, '2'
    call print_char
    mov al, '5'
    call print_char
    mov al, 'H'
    call print_char

    ; Print title - "chymCode"
    mov rsi, .title_text
    call print_string

.title_text:
    db "  chymCode - Material 3 Expressive", 0

    ; === RIGHT SIDE: Window control buttons ===
    ; Set position to right side (column 72)
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '1'
    call print_char
    mov al, ';'
    call print_char
    mov al, '7'
    call print_char
    mov al, '2'
    call print_char
    mov al, 'H'
    call print_char

    ; Minimize button (purple dash)
    mov al, 0xE2
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0x94
    call print_char
    call print_char         ; extra dash for longer line

    ; Space
    call print_char

    ; Maximize button (green hollow rectangle)
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x81
    call print_char
    mov al, ' '
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x84
    call print_char

    ; Space
    call print_char

    ; Close button (red ×)
    mov al, 0xC3
    call print_char
    mov al, 0x97
    call print_char

    ; Reset colors
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '0'
    call print_char
    mov al, 'm'
    call print_char

    ; Draw thin mint green separator line
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '2'
    call print_char
    mov al, ';'
    call print_char
    mov al, '1'
    call print_char
    mov al, 'm'
    call print_char

    ; Set separator color to mint green
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '9'
    call print_char
    mov al, '2'
    call print_char
    mov al, 'm'
    call print_char

    ; Draw line at row 2
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '2'
    call print_char
    mov al, ';'
    call print_char
    mov al, '1'
    call print_char
    mov al, 'H'
    call print_char

    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x94
    call print_char
    mov al, 0x80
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
    pop rcx
    pop rbx
    pop rax
    ret

render_syntax:
    push rax
    push rbx

    leave
    ret

; ============================================================
;           Input Handler
; ============================================================

editor_read_key:
    xor rax, rax
    xor rdi, rdi
    mov rsi, key_buffer
    mov rdx, 16
    syscall

    movzx rax, byte [key_buffer]
    ret

editor_process_key:
    push rax

    cmp byte [key_buffer], 0x1B
    je .handle_escape

    cmp byte [key_buffer], 'q' & 0x1F
    je .handle_ctrl_q

    cmp byte [key_buffer], 's' & 0x1F
    je .handle_ctrl_s

    cmp byte [key_buffer], 'p' & 0x1F
    je .handle_ctrl_p

    cmp byte [key_buffer], '.'
    je .handle_ctrl_dot

    cmp byte [key_buffer], 0x0D
    je .handle_enter

    cmp byte [key_buffer], 0x7F
    je .handle_backspace

    call editor_insert_char

    pop rax
    ret

.handle_escape:
    mov byte [editor.mode], 0
    jmp .done

.handle_ctrl_q:
    call editor_cleanup
    mov rax, 60
    xor rdi, rdi
    syscall

.handle_ctrl_s:
    call editor_save
    jmp .done

.handle_ctrl_p:
    call command_palette
    jmp .done

.handle_ctrl_dot:
    call ai_assistant
    jmp .done

.handle_enter:
    call editor_insert_newline
    jmp .done

.handle_backspace:
    call editor_delete_char
    jmp .done

.done:
    pop rax
    ret

editor_cleanup:
    push rax

    movzx eax, word [editor.numlines]
    mov rdi, rax
    shl rdi, 4
    call chymcode_free

    pop rax
    ret

editor_save:
    push rax
    push rbx

    mov byte [editor.dirty], 0

    pop rbx
    pop rax
    ret

command_palette:
    push rax

    mov rsi, cmd_palette_msg
    call print_string

    pop rax
    ret

cmd_palette_msg:
    db "Command Palette - Type command name...",10,0

ai_assistant:
    push rax

    mov rsi, ai_welcome_msg
    call print_string

    pop rax
    ret

ai_welcome_msg:
    db "AI Assistant ready. Ask me anything!",10,0

editor_insert_newline:
    push rax

    leave
    ret

; ============================================================
;           Utility Functions
; ============================================================

clear_screen:
    push rax

    mov rax, 0x1B
    call print_char
    mov al, '['
    call print_char
    mov al, '2'
    call print_char
    mov al, 'J'
    call print_char

    mov rax, 0x1B
    call print_char
    mov al, '['
    call print_char
    mov al, 'H'
    call print_char

    pop rax
    ret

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

print_char:
    push rax
    push rdi
    push rsi
    push rdx

    mov rsi, char_buf
    mov byte [rsi], al
    mov rax, 1
    mov rdi, 1
    mov rdx, 1
    syscall

    pop rdx
    pop rsi
    pop rdi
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

; ============================================================
;           Global Data
; ============================================================

section .data

editor: istruc editor_state
    at editor_state.cx, dw 0
    at editor_state.cy, dw 0
    at editor_state.screen_cx, dw 0
    at editor_state.rowoff, dw 0
    at editor_state.coloff, dw 0
    at editor_state.numlines, dw 0
    at editor_state.dirty, db 0
    at editor_state.filename, dq 0
    at editor_state.tab_size, db 4
    at editor_state.mode, db 0
iend

key_buffer: db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
char_buf: db 0

code_mem_ready: db 0
code_base_addr: dq 0x40000000
code_mapped_size: dq 0
thread_local_tcache: dq 0

%macro istruc 1
    db 0
%endmacro

%macro iend 0
%endmacro
