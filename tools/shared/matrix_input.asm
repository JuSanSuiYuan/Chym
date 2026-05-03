; ============================================================
;           Liquid Glass Matrix Input Component
;           Material 3 Expressive + Morandi Style
;           Version: 2026.3.12
; ============================================================

; ============================================================
;           Constants
; ============================================================

%define MATRIX_COLLAPSED_SIZE   48         ; Collapsed button size
%define MATRIX_EXPANDED_ROWS    8          ; Default expanded rows
%define MATRIX_EXPANDED_COLS    8          ; Default expanded cols
%define MATRIX_CELL_WIDTH       12         ; Cell character width
%define MATRIX_CELL_HEIGHT       2         ; Cell visual height

; Liquid glass colors (Mint Green)
%define LIQUID_GLASS_BG        0x4028C896    ; 半透明薄荷绿 (RGBA)
%define LIQUID_GLASS_BORDER    0xFF98D8C8    ; 薄荷绿边框
%define LIQUID_GLASS_GLOW      0x6098D8C8    ; 发光效果
%define MATRIX_CELL_BG         0xFFE8F5E9    ; 单元格背景
%define MATRIX_CELL_SELECT     0xFFB8E6D4    ; 选中单元格

; Mouse button codes
%define MOUSE_LEFT             0x01
%define MOUSE_DOUBLE_CLICK     0x200       ; Double click flag

; ============================================================
;           Data Structures
; ============================================================

struc matrix_state
    .collapsed:       db 1           ; 1 = collapsed, 0 = expanded
    .rows:           db 8           ; Current rows
    .cols:           db 8           ; Current cols
    .cursor_row:     db 0           ; Current cursor row
    .cursor_col:     db 0           ; Current cursor col
    .select_start_row: db 0         ; Selection start
    .select_start_col: db 0
    .select_end_row:   db 0
    .select_end_col:   db 0
    .data_ptr:       dq 0           ; Matrix data pointer
    .visible:        db 0           ; Is visible
    .x:              dw 0           ; X position
    .y:              dw 0           ; Y position
ends

; ============================================================
;           Section .data
; ============================================================
section .data

matrix_title:
    db " Matrix Input ", 0

matrix_placeholder:
    db "[ Click to add matrix ]", 0

matrix_header_row:
    db "     ", 0
    times MATRIX_EXPANDED_COLS db 0
    db "  ", 10, 0

; ============================================================
;           Export Functions
; ============================================================

section .text

global matrix_init
global matrix_toggle
global matrix_expand
global matrix_collapse
global matrix_render
global matrix_handle_input
global matrix_check_hotkey
global matrix_check_click
global matrix_get_value

; ============================================================
;           State Variables
; ============================================================

matrix_state_data:
    istruc matrix_state
        at matrix_state.collapsed, db 1
        at matrix_state.rows, db MATRIX_EXPANDED_ROWS
        at matrix_state.cols, db MATRIX_EXPANDED_COLS
        at matrix_state.cursor_row, db 0
        at matrix_state.cursor_col, db 0
        at matrix_state.select_start_row, db 0
        at matrix_state.select_start_col, db 0
        at matrix_state.select_end_row, db 0
        at matrix_state.select_end_col, db 0
        at matrix_state.data_ptr, dq 0
        at matrix_state.visible, db 0
        at matrix_state.x, dw 0
        at matrix_state.y, dw 0
    iend

; ============================================================
;           Hotkey Detection
; ============================================================

; matrix_check_hotkey - Check if Ctrl+Alt+Tab is pressed
; Input: rdi = key code
; Output: rax = 1 if hotkey triggered, 0 otherwise
matrix_check_hotkey:
    push rdx

    ; Check for Tab (0x09) with Ctrl and Alt
    cmp edi, 0x09
    jne .not_hotkey

    ; In real implementation, would check modifier flags
    ; For now, simplified check
    mov eax, 1
    jmp .done

.not_hotkey:
    xor eax, eax

.done:
    pop rdx
    ret

; ============================================================
;           Click Detection
; ============================================================

; matrix_check_click - Check if click is on matrix
; Input: rdi = x, rsi = y, rdx = flags
; Output: rax = 1 if clicked on matrix, 0 otherwise
matrix_check_click:
    push rbx
    push rcx

    movzx rax, word [matrix_state_data + matrix_state.x]
    movzx rcx, word [matrix_state_data + matrix_state.y]

    ; Check if collapsed
    cmp byte [matrix_state_data + matrix_state.collapsed], 1
    je .check_collapsed

    ; Check if in expanded area
    ; Expanded size = rows * CELL_HEIGHT + header
    movzx rbx, byte [matrix_state_data + matrix_state.rows]
    imul rbx, MATRIX_CELL_HEIGHT
    add rbx, 3                      ; +3 for header rows

    cmp rsi, rcx
    jl .not_clicked
    add rcx, rbx
    cmp rsi, rcx
    jge .not_clicked

    ; Check columns
    movzx rbx, byte [matrix_state_data + matrix_state.cols]
    imul rbx, MATRIX_CELL_WIDTH
    add rbx, 10                     ; +10 for row numbers

    movzx rcx, word [matrix_state_data + matrix_state.x]
    cmp rdi, rcx
    jl .not_clicked
    add rcx, rbx
    cmp rdi, rcx
    jge .not_clicked

    mov eax, 1
    jmp .done

.check_collapsed:
    cmp rsi, rcx
    jl .not_clicked
    cmp rsi, rcx
    add rcx, MATRIX_COLLAPSED_SIZE
    cmp rsi, rcx
    jge .not_clicked

    movzx rbx, word [matrix_state_data + matrix_state.x]
    cmp rdi, rbx
    jl .not_clicked
    cmp rdi, rbx
    add rbx, MATRIX_COLLAPSED_SIZE
    cmp rdi, rbx
    jge .not_clicked

    mov eax, 1

.not_clicked:
    xor eax, eax

.done:
    pop rcx
    pop rbx
    ret

; ============================================================
;           Toggle Functions
; ============================================================

; matrix_toggle - Toggle collapsed/expanded state
matrix_toggle:
    cmp byte [matrix_state_data + matrix_state.collapsed], 1
    je .expand
    jmp .collapse

; matrix_expand - Expand to grid view
matrix_expand:
    push rax

    mov byte [matrix_state_data + matrix_state.collapsed], 0
    mov byte [matrix_state_data + matrix_state.visible], 1

    call matrix_render_expanded

    pop rax
    ret

; matrix_collapse - Collapse to button
matrix_collapse:
    push rax

    mov byte [matrix_state_data + matrix_state.collapsed], 1

    call matrix_render_collapsed

    pop rax
    ret

; ============================================================
;           Render Functions
; ============================================================

; matrix_render - Main render dispatcher
matrix_render:
    push rax

    cmp byte [matrix_state_data + matrix_state.visible], 1
    jne .not_visible

    cmp byte [matrix_state_data + matrix_state.collapsed], 1
    je .render_collapsed
    call matrix_render_expanded
    jmp .done

.render_collapsed:
    call matrix_render_collapsed

.not_visible:
.done:
    pop rax
    ret

; matrix_render_collapsed - Render collapsed liquid glass button
matrix_render_collapsed:
    push rax
    push rdx

    ; Position cursor
    movzx rdx, word [matrix_state_data + matrix_state.x]
    movzx rax, word [matrix_state_data + matrix_state.y]
    call goto_xy

    ; Draw liquid glass effect (simplified VT100)
    ; Background with mint green tint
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

    ; Top rounded border
    mov al, ' '
    call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x8A
    call print_char
    times (MATRIX_COLLAPSED_SIZE - 4) mov al, 0xE2; call print_char; mov al, 0x94; call print_char; mov al, 0x80; call print_char
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x8B
    call print_char

    ; Middle line with placeholder
    call print_char
    mov rsi, matrix_placeholder
    call print_string
    times (MATRIX_COLLAPSED_SIZE - 20) call print_char

    ; Bottom rounded border
    call print_newline
    mov al, ' '
    mov al, 0xE2
    call print_char
    mov al, 0x97
    call print_char
    mov al, 0x94
    call print_char
    times (MATRIX_COLLAPSED_SIZE - 4) mov al, 0xE2; call print_char; mov al, 0x94; call print_char; mov al, 0x80; call print_char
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

; matrix_render_expanded - Render Excel-like grid
matrix_render_expanded:
    push rax
    push rbx
    push rcx
    push rdx

    ; Position at matrix location
    movzx rdx, word [matrix_state_data + matrix_state.x]
    movzx rax, word [matrix_state_data + matrix_state.y]
    call goto_xy

    ; Draw header bar with mint green background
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
    mov al, 'm'
    call print_char

    ; Title
    mov rsi, matrix_title
    call print_string

    ; Close button (×)
    mov al, ' '
    mov al, 0xC3
    call print_char
    mov al, 0x97
    call print_char

    ; Reset
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '0'
    call print_char
    call print_char
    call print_char
    mov al, 'm'
    call print_char

    call print_newline

    ; Column headers (A, B, C, ...)
    mov al, ' '
    call print_char
    times 4 call print_char

    movzx cx, byte [matrix_state_data + matrix_state.cols]
    xor bx, bx

.col_header_loop:
    mov al, 'A'
    add al, bl
    call print_char
    times (MATRIX_CELL_WIDTH - 1) call print_char
    inc bl
    loop .col_header_loop

    call print_newline

    ; Grid separator
    mov al, ' '
    call print_char
    times 4 call print_char
    mov al, 0xC3
    call print_char
    mov al, 0xC4
    call print_char

    movzx cx, byte [matrix_state_data + matrix_state.cols]
.col_sep_loop:
    times MATRIX_CELL_WIDTH mov al, 0xC4; call print_char
    mov al, 0xC2
    call print_char
    loop .col_sep_loop

    call print_newline

    ; Rows with cells
    movzx dx, byte [matrix_state_data + matrix_state.rows]
    xor si, si

.row_loop:
    ; Row number
    mov al, ' '
    call print_char
    movzx ax, si
    inc ax
    call print_dec

    ; Vertical separator
    mov al, ' '
    call print_char
    mov al, 0xB3
    call print_char

    ; Cells
    movzx cx, byte [matrix_state_data + matrix_state.cols]
    xor bx, bx

.cell_loop:
    ; Check if current cell is selected
    cmp bl, byte [matrix_state_data + matrix_state.cursor_col]
    jne .not_selected
    cmp sil, byte [matrix_state_data + matrix_state.cursor_row]
    jne .not_selected

    ; Highlight selected cell
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '4'
    call print_char
    mov al, '6
    mov al, 'm'
    call print_char
    jmp .draw_cell

.not_selected:
    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char
    mov al, '0'
    call print_char
    mov al, 'm'
    call print_char

.draw_cell:
    times MATRIX_CELL_WIDTH call print_char
    inc bx
    loop .cell_loop

    ; Vertical line at end
    mov al, ' '
    call print_char
    mov al, 0xB3
    call print_char

    call print_newline

    ; Row separator
    mov al, ' '
    call print_char
    times 4 call print_char
    mov al, 0xC3
    call print_char

    movzx cx, byte [matrix_state_data + matrix_state.cols]
    movzx dx, byte [matrix_state_data + cursor_row]
    cmp sil, dx
    jne .normal_sep

.row_sep_loop:
    mov al, 0xC4
    call print_char
    mov al, 0xC1
    call print_char
    loop .row_sep_loop
    jmp .sep_done

.normal_sep:
    times (MATRIX_CELL_WIDTH + 1) mov al, 0xC4; call print_char

.sep_done:
    mov al, 0xC0
    call print_char

    call print_newline

    inc si
    movzx dx, byte [matrix_state_data + matrix_state.rows]
    cmp si, dx
    jl .row_loop

    ; Bottom border
    mov al, ' '
    call print_char
    times 4 call print_char
    mov al, 0xC3
    call print_char
    movzx cx, byte [matrix_state_data + matrix_state.cols]
.bottom_loop:
    times MATRIX_CELL_WIDTH mov al, 0xC4; call print_char
    mov al, 0xC2
    call print_char
    loop .bottom_loop
    mov al, 0xC4
    call print_char
    mov al, 0xD9
    call print_char

    call print_newline

    ; Info line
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

    mov rsi, .info_text
    call print_string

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

.info_text:
    db " Ctrl+Enter to confirm | Double-click to collapse ", 0

cursor_row: db 0

print_newline:
    push rax
    mov al, 10
    call print_char
    pop rax
    ret

; ============================================================
;           Input Handling
; ============================================================

; matrix_handle_input - Handle keyboard input when expanded
; Input: rdi = key code
; Output: rax = 1 if handled, 0 otherwise
matrix_handle_input:
    push rdx

    cmp byte [matrix_state_data + matrix_state.visible], 0
    je .not_handled

    cmp byte [matrix_state_data + matrix_state.collapsed], 1
    je .not_handled

    ; Arrow keys
    cmp edi, 0x48                    ; Up
    je .handle_up
    cmp edi, 0x50                   ; Down
    je .handle_down
    cmp edi, 0x4B                   ; Left
    je .handle_left
    cmp edi, 0x4D                   ; Right
    je .handle_right

    ; Enter
    cmp edi, 0x0D
    je .handle_enter

    ; Escape
    cmp edi, 0x1B
    je .handle_escape

    jmp .not_handled

.handle_up:
    movzx eax, byte [matrix_state_data + matrix_state.cursor_row]
    test eax, eax
    jz .done
    dec eax
    mov [matrix_state_data + matrix_state.cursor_row], al
    jmp .handled

.handle_down:
    movzx eax, byte [matrix_state_data + matrix_state.cursor_row]
    movzx edx, byte [matrix_state_data + matrix_state.rows]
    dec edx
    cmp al, dl
    jge .done
    inc eax
    mov [matrix_state_data + matrix_state.cursor_row], al
    jmp .handled

.handle_left:
    movzx eax, byte [matrix_state_data + matrix_state.cursor_col]
    test eax, eax
    jz .done
    dec eax
    mov [matrix_state_data + matrix_state.cursor_col], al
    jmp .handled

.handle_right:
    movzx eax, byte [matrix_state_data + matrix_state.cursor_col]
    movzx edx, byte [matrix_state_data + matrix_state.cols]
    dec edx
    cmp al, dl
    jge .done
    inc eax
    mov [matrix_state_data + matrix_state.cursor_col], al
    jmp .handled

.handle_enter:
    ; Confirm and collapse
    call matrix_collapse
    mov eax, 1
    jmp .done

.handle_escape:
    ; Cancel and collapse
    call matrix_collapse
    mov eax, 1
    jmp .done

.handled:
    call matrix_render_expanded
    mov eax, 1
    jmp .done

.not_handled:
    xor eax, eax

.done:
    pop rdx
    ret

; ============================================================
;           Utility Functions
; ============================================================

goto_xy:
    push rax

    mov al, VT100_ESC
    call print_char
    mov al, '['
    call print_char

    ; Y coordinate
    movzx rax, ax
    call print_dec

    mov al, ';'
    call print_char

    ; X coordinate
    movzx rax, dx
    call print_dec

    mov al, 'H'
    call print_char

    pop rax
    ret

print_dec:
    push rax
    push rbx
    push rcx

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

    pop rcx
    pop rbx
    pop rax
    ret

print_char:
    push rdi
    mov rdi, 1
    mov byte [char_buf], al
    mov rsi, char_buf
    mov rdx, 1
    mov rax, 1
    syscall
    pop rdi
    ret

print_string:
    push rax
    push rdx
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

char_buf: db 0

; ============================================================
;           Initialization
; ============================================================

matrix_init:
    push rax

    ; Initialize state
    mov byte [matrix_state_data + matrix_state.collapsed], 1
    mov byte [matrix_state_data + matrix_state.rows], MATRIX_EXPANDED_ROWS
    mov byte [matrix_state_data + matrix_state.cols], MATRIX_EXPANDED_COLS
    mov byte [matrix_state_data + matrix_state.visible], 0

    pop rax
    ret

; ============================================================
;           Get Value
; ============================================================

; matrix_get_value - Get matrix value as string
; Input: rdi = buffer, rsi = max length
; Output: rax = actual length
matrix_get_value:
    push rbx
    push rcx
    push rdx

    ; TODO: Implement actual matrix data extraction
    ; For now, return placeholder

    mov rdi, buffer
    mov rsi, .placeholder
    call strlen

    pop rdx
    pop rcx
    pop rbx
    ret

.placeholder:
    db "[1,2;3,4]", 0

buffer: times 256 db 0

%macro istruc 1
    db 0
%endmacro

%macro iend 0
%endmacro
