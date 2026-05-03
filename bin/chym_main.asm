; chym_main.asm - Chym 入口点和运行时
; Version: 2026.4.14
; 功能: Hello World 输出演示
section .data
    chym_version: db "Chym Compiler v1.0.0", 10, 0
    chym_copyright: db "Copyright (C) 2026 Chym Team", 10, 0
    hello_world: db "Hello, World!", 10, 0
    hello_len: equ $ - hello_world
    has_avx2: db 0
    has_avx512: db 0
    has_sse4: db 0

section .text
    global main

main:
    push rbp
    mov rbp, rsp

    ; 检查 CPU 功能
    call chym_runtime_cpu_capabilities

    ; 打印版本信息
    lea rdi, [rel chym_version]
    call print_string

    ; 打印 Hello World
    lea rdi, [rel hello_world]
    mov rsi, hello_len
    call print_string_n

    ; 打印版权信息
    lea rdi, [rel chym_copyright]
    call print_string

    xor eax, eax
    leave
    ret

; ============================================================
;           运行时函数
; ============================================================

; chym_runtime_malloc - 内存分配
; param rdi: 分配大小
; return rax: 分配地址
chym_runtime_malloc:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov rax, rdi
    add rax, 15
    and rax, -16
    leave
    ret

; chym_runtime_cpu_capabilities - 检查 CPU 功能
chym_runtime_cpu_capabilities:
    push rbp
    mov rbp, rsp

    mov eax, 1
    cpuid

    and ecx, 0x18000000
    cmp ecx, 0x18000000
    je has_avx_label

    mov byte [rel has_avx2], 0
    mov byte [rel has_avx512], 0
    mov byte [rel has_sse4], 0
    jmp done_label

has_avx_label:
    mov byte [rel has_avx2], 1

    mov eax, 7
    xor ecx, ecx
    cpuid

    and ebx, 0x20000000
    cmp ebx, 0x20000000
    je has_avx512_label

    mov byte [rel has_avx512], 0
    jmp done_label

has_avx512_label:
    mov byte [rel has_avx512], 1

done_label:
    mov eax, 1
    leave
    ret

; print_string - 打印空终止字符串
; param rdi: 字符串地址
print_string:
    push rbp
    mov rbp, rsp
    mov rsi, rdi
    xor rax, rax
    mov rdi, 1
    xor rdx, rdx

.count_loop:
    cmp byte [rsi + rdx], 0
    je .done_count
    inc rdx
    jmp .count_loop

.done_count:
    cmp rdx, 0
    je .end
    mov rax, 1
    syscall

.end:
    leave
    ret

; print_string_n - 打印指定长度字符串
; param rdi: 字符串地址
; param rsi: 字符串长度
print_string_n:
    push rbp
    mov rbp, rsp

    mov rdx, rsi
    mov rsi, rdi
    mov rdi, 1
    mov rax, 1
    syscall

    leave
    ret

; print_i32 - 打印 32 位整数
; param rdi: 整数 value
print_i32:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-16], rdi

    cmp rdi, 0
    jge .positive

    mov rdi, 45
    call print_char
    neg dword [rbp-16]

.positive:
    mov eax, [rbp-16]
    mov ecx, 0
    mov ebx, 10

.div_loop:
    xor edx, edx
    div ebx
    push rdx
    inc ecx
    cmp eax, 0
    jne .div_loop

    mov eax, ecx
    mov [rbp-8], eax

.char_loop:
    dec dword [rbp-8]
    pop rdi
    add rdi, 48
    call print_char
    cmp dword [rbp-8], 0
    jne .char_loop

    mov rdi, 10
    call print_char

    leave
    ret

; print_char - 打印单个字符
; param rdi: 字符 ASCII
print_char:
    push rbp
    mov rbp, rsp
    sub rsp, 16

    mov [rbp-8], rdi
    mov rdx, 1
    lea rsi, [rbp-8]
    mov rdi, 1
    mov rax, 1
    syscall

    leave
    ret

; chym_runtime_exit - 退出程序
; param rdi: 退出码
chym_runtime_exit:
    mov rax, 60
    syscall
    ret
