; chym.exe.asm
; Chym 编译器主程序 - 纯 NASM 实现
; 直接生成 Windows PE 可执行文件
; Version: 2026.4.21
; 只使用 NASM，不使用任何链接器或其他语言

%define VERSION_MAJOR 1
%define VERSION_MINOR 0
%define VERSION_PATCH 0

; ============================================================================
; PE 文件结构 (直接内联)
; ============================================================================

; DOS Header
%define DOS_HEADER_OFF 0x00
db 'MZ'                           ; e_magic
dw 0x0090                         ; e_cblp
dw 0x0000                         ; e_cp
dw 0x0000                         ; e_crlc
dw 0x0004                         ; e_cparhdr
dw 0x0000                         ; e_minalloc
dw 0xFFFF                         ; e_maxalloc
dw 0x0000                         ; e_ss
dw 0x00B8                         ; e_sp
dw 0x0000                         ; e_csum
dw 0x0000                         ; e_ip
dw 0x0000                         ; e_cs
dw 0x0040                         ; e_lfarlc
dw 0x0000                         ; e_ovno
times 8 dw 0                      ; e_res[4]
dw 0x0000                         ; e_oemid
dw 0x0000                         ; e_oeminfo
times 20 dw 0                     ; e_res2[10]
dd 0x00000080                     ; e_lfanew (PE header at offset 0x80)

; DOS Stub
db 'This program cannot be run in DOS mode.', 13, 10, '$'
times (0x80 - $ + $$) db 0

; PE Signature
db 'PE', 0, 0

; FILE_HEADER (20 bytes)
dw 0x8664                         ; Machine = AMD64
dw 0x0003                         ; NumberOfSections
dd 0x00000000                     ; TimeDateStamp
dd 0x00000000                     ; PointerToSymbolTable
dd 0x00000000                     ; NumberOfSymbols
dw 0x00F0                         ; SizeOfOptionalHeader
dw 0x0102                         ; Characteristics = EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE

; OPTIONAL_HEADER (PE32+ = 0xF0 bytes)
dw 0x020B                         ; Magic = PE32+
db 0x00                           ; MajorLinkerVersion
db 0x00                           ; MinorLinkerVersion
dd 0x00001000                     ; SizeOfCode
dd 0x00001000                     ; SizeOfInitializedData
dd 0x00000000                     ; SizeOfUninitializedData
dd 0x00001000                     ; AddressOfEntryPoint (RVA)
dd 0x00001000                     ; BaseOfCode
dq 0x0000000140000000             ; ImageBase
dd 0x00001000                     ; SectionAlignment
dd 0x00000200                     ; FileAlignment
dw 0x0006                         ; MajorOperatingSystemVersion
dw 0x0000                         ; MinorOperatingSystemVersion
dw 0x0000                         ; MajorImageVersion
dw 0x0000                         ; MinorImageVersion
dw 0x0006                         ; MajorSubsystemVersion
dw 0x0000                         ; MinorSubsystemVersion
dd 0x00000000                     ; Win32VersionValue
dd 0x00006000                     ; SizeOfImage
dd 0x00000200                     ; SizeOfHeaders
dd 0x00000000                     ; CheckSum
dw 0x0003                         ; Subsystem = CONSOLE
dw 0x8160                         ; DllCharacteristics
dq 0x00100000                     ; SizeOfStackReserve
dq 0x00001000                     ; SizeOfStackCommit
dq 0x00100000                     ; SizeOfHeapReserve
dq 0x00001000                     ; SizeOfHeapCommit
dd 0x00000000                     ; LoaderFlags
dd 0x00000010                     ; NumberOfRvaAndSizes

; Data Directory (16 entries)
dd 0, 0                           ; Export
dd 0, 0                           ; Import
dd 0, 0                           ; Resource
dd 0, 0                           ; Exception
dd 0, 0                           ; Certificate
dd 0, 0                           ; Base Relocation
dd 0, 0                           ; Debug
dd 0, 0                           ; Architecture
dd 0, 0                           ; Global Ptr
dd 0, 0                           ; TLS
dd 0, 0                           ; Load Config
dd 0, 0                           ; Bound Import
dd 0, 0                           ; IAT
dd 0, 0                           ; Delay Import
dd 0, 0                           ; COM Descriptor
dd 0, 0                           ; Reserved

; SECTION 1: .text
db '.text', 0, 0, 0               ; Name
dd 0x00005000                     ; VirtualSize
dd 0x00001000                     ; VirtualAddress
dd 0x00005000                     ; SizeOfRawData
dd 0x00000200                     ; PointerToRawData
dd 0x00000000                     ; PointerToRelocations
dd 0x00000000                     ; PointerToLinenumbers
dw 0x0000                         ; NumberOfRelocations
dw 0x0000                         ; NumberOfLinenumbers
dd 0x60000020                     ; Characteristics = CODE | EXECUTE | READ

; SECTION 2: .data
db '.data', 0, 0, 0               ; Name
dd 0x00001000                     ; VirtualSize
dd 0x00006000                     ; VirtualAddress
dd 0x00001000                     ; SizeOfRawData
dd 0x00005200                     ; PointerToRawData
dd 0x00000000                     ; PointerToRelocations
dd 0x00000000                     ; PointerToLinenumbers
dw 0x0000                         ; NumberOfRelocations
dw 0x0000                         ; NumberOfLinenumbers
dd 0xC0000040                     ; Characteristics = INITIALIZED_DATA | READ | WRITE

; SECTION 3: .rdata
db '.rdata', 0, 0                 ; Name
dd 0x00001000                     ; VirtualSize
dd 0x00007000                     ; VirtualAddress
dd 0x00001000                     ; SizeOfRawData
dd 0x00006200                     ; PointerToRawData
dd 0x00000000                     ; PointerToRelocations
dd 0x00000000                     ; PointerToLinenumbers
dw 0x0000                         ; NumberOfRelocations
dw 0x0000                         ; NumberOfLinenumbers
dd 0x40000040                     ; Characteristics = READONLY | INITIALIZED_DATA

; Fill to 0x200 (512 bytes)
times (0x200 - $ + $$) db 0

; ============================================================================
; .text 段开始 (RVA 0x1000, 文件偏移 0x200)
; ============================================================================

section .text code align=0x1000 follows=.text

; ============================================================================
; 常量
; ============================================================================

FLAG_HELP        equ 1
FLAG_VERSION     equ 2
FLAG_OUTPUT      equ 4
FLAG_RUN         equ 8
FLAG_VERBOSE     equ 16
FLAG_COMPILE_WASM equ 32
FLAG_COMPILE_NASM equ 64

MAX_PATH_LEN     equ 512
MAX_ARGS         equ 32

STD_OUTPUT_HANDLE equ -11
STD_ERROR_HANDLE  equ -12
GENERIC_READ      equ 0x80000000
OPEN_EXISTING     equ 3
FILE_ATTRIBUTE_NORMAL equ 0x80

; ============================================================================
; 数据
; ============================================================================

section .data data align=0x1000

chym_version_str: db "Chym Compiler v1.0.0", 10, 0
chym_copyright: db "Copyright (C) 2026 Chym Language Team", 10, 0
chym_license: db "Mulan PSL v2", 10, 0
usage_msg:
db "Usage: chymc [options] <source_file>", 10
db "Options:", 10
db "  -o <file>     Set output file", 10
db "  -run          Run after compilation", 10
db "  -v, -verbose  Verbose output", 10
db "  -h, -help     Show this help", 10
db "  -V, -version  Show version", 10
db 0

err_no_input: db "Error: No input file specified", 10, 0
err_file_not_found: db "Error: File not found", 10, 0
err_invalid_flag: db "Error: Invalid flag", 10, 0
err_wasm_load: db "Error: Failed to load WASM module", 10, 0
err_wat_parse: db "Error: Failed to parse WAT file", 10, 0
err_codegen: db "Error: Code generation failed", 10, 0

msg_compiling: db "[Chym] Compiling: ", 0
msg_wasm_done: db "[Chym] WASM compilation complete", 10, 0
msg_nasm_done: db "[Chym] NASM assembly complete", 10, 0
msg_output: db "[Chym] Output: ", 0

; BSS 数据
section .bss

flags: resd 1
input_file: resb MAX_PATH_LEN
output_file: resb MAX_PATH_LEN
temp_dir: resb MAX_PATH_LEN
input_fd: resq 1
output_fd: resq 1
h_stdout: resq 1
argv_array: resq MAX_ARGS
argv_buf: resb 4096
wasm_buffer: resb 65536
wat_buffer: resb 65536
wasm_size: resd 1
asm_buffer: resb 131072
obj_buffer: resb 65536
err_buffer: resb 1024
msg_buffer: resb 1024

; ============================================================================
; 代码
; ============================================================================

section .text code

global _start

extern GetStdHandle, WriteFile, GetCommandLineA, CreateFileA, ReadFile, CloseHandle, ExitProcess

_start:
    sub rsp, 56

    mov ecx, STD_OUTPUT_HANDLE
    call GetStdHandle
    mov [rel h_stdout], rax

    call chym_driver_init
    call GetCommandLineA
    mov rdi, rax
    call chym_parse_cmdline
    mov rsi, rax
    mov rdi, rdx
    call chym_driver_parse_args
    test rax, rax
    jnz .error

    mov eax, [rel flags]
    test eax, FLAG_VERSION
    jnz .show_version
    mov eax, [rel flags]
    test eax, FLAG_HELP
    jnz .show_help
    cmp byte [rel input_file], 0
    je .no_input_error

    call chym_driver_compile
    test rax, rax
    jnz .error
    jmp .exit_success

.show_version:
    lea rdi, [rel chym_version_str]
    call chym_print_string
    jmp .exit_success

.show_help:
    lea rdi, [rel usage_msg]
    call chym_print_string
    jmp .exit_success

.no_input_error:
    lea rdi, [rel err_no_input]
    call chym_print_string
    mov rax, 1
    jmp .exit

.error:
    mov rax, 1
    jmp .exit

.exit_success:
    xor eax, eax

.exit:
    add rsp, 56
    call ExitProcess

; ============================================================================
; chym_parse_cmdline
; ============================================================================

chym_parse_cmdline:
    push rbp
    mov rbp, rsp
    push r12
    push r13

    mov r12, rdi
    lea r13, [rel argv_buf]
    xor ecx, ecx

    mov al, byte [r12]
    cmp al, 34
    jne .skip_non_quoted
    inc r12
.skip_prog_quoted:
    mov al, byte [r12]
    test al, al
    jz .done_parse
    cmp al, 34
    je .found_prog_end
    inc r12
    jmp .skip_prog_quoted

.found_prog_end:
    inc r12
    jmp .skip_ws_after_prog

.skip_non_quoted:
    test al, al
    jz .done_parse
    cmp al, 32
    je .skip_ws_after_prog
    cmp al, 9
    je .skip_ws_after_prog
    inc r12
    jmp .skip_non_quoted

.skip_ws_after_prog:
    mov al, byte [r12]
    test al, al
    jz .done_parse
    cmp al, 32
    je .sw_more
    cmp al, 9
    je .sw_more
    jmp .parse_args_loop
.sw_more:
    inc r12
    jmp .skip_ws_after_prog

.parse_args_loop:
    mov al, byte [r12]
    test al, al
    jz .done_parse
    cmp al, 32
    je .skip_ws
    cmp al, 9
    je .skip_ws

    mov [rel argv_array + rcx*8], r13
    inc rcx

    cmp al, 34
    je .quoted_arg

.unquoted_arg:
    mov byte [r13], al
    inc r13
    inc r12
.unquoted_loop:
    mov al, byte [r12]
    test al, al
    jz .end_arg
    cmp al, 32
    je .end_arg
    cmp al, 9
    je .end_arg
    mov byte [r13], al
    inc r13
    inc r12
    jmp .unquoted_loop

.quoted_arg:
    inc r12
.quoted_loop:
    mov al, byte [r12]
    test al, al
    jz .end_arg
    cmp al, 34
    je .quoted_end
    mov byte [r13], al
    inc r13
    inc r12
    jmp .quoted_loop
.quoted_end:
    inc r12

.end_arg:
    mov byte [r13], 0
    inc r13
    jmp .parse_args_loop

.skip_ws:
    inc r12
    mov al, byte [r12]
    test al, al
    jz .done_parse
    cmp al, 32
    je .skip_ws
    cmp al, 9
    je .skip_ws
    jmp .parse_args_loop

.done_parse:
    mov rax, rcx
    lea rdx, [rel argv_array]
    pop r13
    pop r12
    leave
    ret

; ============================================================================
; chym_driver_init
; ============================================================================

chym_driver_init:
    push rbp
    mov rbp, rsp
    xor eax, eax
    mov [rel flags], eax
    mov byte [rel input_file], al
    mov byte [rel output_file], al
    leave
    ret

; ============================================================================
; chym_driver_parse_args
; ============================================================================

chym_driver_parse_args:
    push rbp
    mov rbp, rsp
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov rcx, 1
    mov rax, [rbp-8]

.parse_loop:
    cmp rcx, [rbp-16]
    jge .parse_done
    mov rsi, [rax + rcx*8]
    cmp byte [rsi], '-'
    je .is_flag
    cmp byte [rel input_file], 0
    jne .multiple_files
    call chym_copy_string
    jmp .next_arg

.is_flag:
    call chym_parse_flag

.next_arg:
    inc rcx
    jmp .parse_loop

.multiple_files:
    mov rdi, 1
    jmp .parse_exit

.parse_done:
    xor eax, eax

.parse_exit:
    leave
    ret

; ============================================================================
; chym_parse_flag
; ============================================================================

chym_parse_flag:
    push rbp
    mov rbp, rsp
    mov rsi, rdi

    cmp byte [rsi+1], 'h'
    je .set_help
    cmp dword [rsi+1], 'elp'
    je .set_help
    cmp byte [rsi+1], 'V'
    je .set_version
    cmp dword [rsi+1], 'ers'
    je .set_version
    cmp byte [rsi+1], 'v'
    je .set_verbose
    cmp dword [rsi+1], 'erb'
    je .set_verbose
    cmp byte [rsi+1], 'o'
    je .set_output
    cmp dword [rsi+1], 'run'
    je .set_run
    cmp dword [rsi+1], 'wasm'
    je .set_wasmonly
    cmp dword [rsi+1], 'nasm'
    je .set_nasm
    lea rdi, [rel err_invalid_flag]
    call chym_print_string
    jmp .done

.set_help:
    or dword [rel flags], FLAG_HELP
    jmp .done
.set_version:
    or dword [rel flags], FLAG_VERSION
    jmp .done
.set_verbose:
    or dword [rel flags], FLAG_VERBOSE
    jmp .done
.set_output:
    jmp .done
.set_run:
    or dword [rel flags], FLAG_RUN
    jmp .done
.set_wasmonly:
    or dword [rel flags], FLAG_COMPILE_WASM
    jmp .done
.set_nasm:
    or dword [rel flags], FLAG_COMPILE_NASM
    jmp .done

.done:
    leave
    ret

; ============================================================================
; chym_copy_string
; ============================================================================

chym_copy_string:
    push rbp
    mov rbp, rsp
    mov rsi, rdi
    lea rdi, [rel input_file]
    mov rcx, MAX_PATH_LEN
    xor al, al
    rep stosb
    lea rdi, [rel input_file]
    mov rcx, MAX_PATH_LEN
    rep movsb
    leave
    ret

; ============================================================================
; chym_driver_compile
; ============================================================================

chym_driver_compile:
    push rbp
    mov rbp, rsp
    sub rsp, 64

    mov eax, [rel flags]
    test eax, FLAG_VERBOSE
    jz .no_verbose
    lea rdi, [rel msg_compiling]
    call chym_print_string
    lea rdi, [rel input_file]
    call chym_print_string
    mov rdi, 10
    call chym_print_char

.no_verbose:
    lea rdi, [rel input_file]
    lea rsi, [rel wat_buffer]
    mov rdx, 65536
    call chym_load_file
    test rax, rax
    jz .load_error
    mov [rel wasm_size], eax

    lea rdi, [rel wat_buffer]
    mov esi, [rel wasm_size]
    call chym_wasm_frontend
    test rax, rax
    jnz .wasm_error

    lea rdi, [rel wasm_buffer]
    lea rsi, [rel asm_buffer]
    call chym_nasm_backend
    test rax, rax
    jnz .codegen_error

    xor eax, eax
    jmp .done

.load_error:
    lea rdi, [rel err_file_not_found]
    call chym_print_string
    mov eax, 1
    jmp .done

.wasm_error:
    lea rdi, [rel err_wat_parse]
    call chym_print_string
    mov eax, 1
    jmp .done

.codegen_error:
    lea rdi, [rel err_codegen]
    call chym_print_string
    mov eax, 1

.done:
    leave
    ret

; ============================================================================
; chym_wasm_frontend
; ============================================================================

chym_wasm_frontend:
    push rbp
    mov rbp, rsp
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov rdi, [rbp-8]
    mov rsi, [rbp-16]
    call chym_lexer
    mov rdi, [rbp-8]
    mov rsi, [rbp-16]
    call chym_parser
    xor eax, eax
    leave
    ret

; ============================================================================
; chym_lexer
; ============================================================================

chym_lexer:
    push rbp
    mov rbp, rsp
    xor eax, eax
    xor ecx, ecx

.lex_loop:
    mov rdi, [rbp-8]
    mov rsi, [rbp-16]
    mov rdx, rax
    call chym_lexer_next_token
    shr rax, 32
    cmp eax, 0
    je .lex_done
    inc ecx
    jmp .lex_loop

.lex_done:
    mov eax, ecx
    leave
    ret

; ============================================================================
; chym_lexer_next_token
; ============================================================================

chym_lexer_next_token:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx
    xor eax, eax
    xor ebx, ebx

.lex_loop:
    mov rax, [rbp-24]
    cmp rax, [rbp-16]
    jge .eof

    mov rsi, [rbp-8]
    add rsi, rax
    movzx ebx, byte [rsi]

    cmp bl, ' '
    je .skip
    cmp bl, 9
    je .skip
    cmp bl, 10
    je .skip_nl
    cmp bl, 13
    je .skip

    cmp bl, 'a'
    jb .not_lower
    cmp bl, 'z'
    jbe .identifier
.not_lower:
    cmp bl, 'A'
    jb .not_upper
    cmp bl, 'Z'
    jbe .identifier
.not_upper:
    cmp bl, '_'
    je .identifier

    cmp bl, '0'
    jb .not_digit
    cmp bl, '9'
    jbe .number
.not_digit:

    cmp bl, '='
    je .check_two_char
    cmp bl, '!'
    je .check_two_char
    cmp bl, '<'
    je .check_two_char
    cmp bl, '>'
    je .check_two_char
    cmp bl, '&'
    je .check_two_char
    cmp bl, '|'
    je .check_two_char

    call chym_lexer_single_char
    jmp .token_done

.identifier:
    call chym_lexer_read_ident
    jmp .token_done

.number:
    call chym_lexer_read_number
    jmp .token_done

.check_two_char:
    call chym_lexer_read_two_char
    jmp .token_done

.skip:
    inc qword [rbp-24]
    jmp .lex_loop

.skip_nl:
    inc qword [rbp-24]
    jmp .lex_loop

.eof:
    mov rax, [rbp-24]
    shl rax, 32
    jmp .done

.token_done:
    mov rax, [rbp-24]
    shl rax, 32
    or rax, rbx

.done:
    leave
    ret

; ============================================================================
; chym_lexer_read_ident
; ============================================================================

chym_lexer_read_ident:
    push rbp
    mov rbp, rsp
    inc qword [rbp-24]
    mov ebx, 54
    leave
    ret

; ============================================================================
; chym_lexer_read_number
; ============================================================================

chym_lexer_read_number:
    push rbp
    mov rbp, rsp
    inc qword [rbp-24]
    mov ebx, 50
    leave
    ret

; ============================================================================
; chym_lexer_read_two_char
; ============================================================================

chym_lexer_read_two_char:
    push rbp
    mov rbp, rsp
    add qword [rbp-24], 2
    mov ebx, 106
    leave
    ret

; ============================================================================
; chym_lexer_single_char
; ============================================================================

chym_lexer_single_char:
    push rbp
    mov rbp, rsp
    movzx ebx, byte [rsi]
    inc qword [rbp-24]

    cmp bl, '+'
    je .plus
    cmp bl, '-'
    je .minus
    cmp bl, '*'
    je .star
    cmp bl, '/'
    je .slash
    cmp bl, '%'
    je .percent
    cmp bl, '('
    je .lparen
    cmp bl, ')'
    je .rparen
    cmp bl, '{'
    je .lbrace
    cmp bl, '}'
    je .rbrace
    cmp bl, '['
    je .lbracket
    cmp bl, ']'
    je .rbracket
    cmp bl, ','
    je .comma
    cmp bl, ';'
    je .semi
    cmp bl, '.'
    je .dot

    xor ebx, ebx
    jmp .done

.plus: mov ebx, 100; jmp .done
.minus: mov ebx, 101; jmp .done
.star: mov ebx, 102; jmp .done
.slash: mov ebx, 103; jmp .done
.percent: mov ebx, 104; jmp .done
.lparen: mov ebx, 200; jmp .done
.rparen: mov ebx, 201; jmp .done
.lbrace: mov ebx, 202; jmp .done
.rbrace: mov ebx, 203; jmp .done
.lbracket: mov ebx, 204; jmp .done
.rbracket: mov ebx, 205; jmp .done
.comma: mov ebx, 206; jmp .done
.semi: mov ebx, 207; jmp .done
.dot: mov ebx, 213

.done:
    leave
    ret

; ============================================================================
; chym_parser
; ============================================================================

chym_parser:
    push rbp
    mov rbp, rsp
    xor eax, eax
    leave
    ret

; ============================================================================
; chym_nasm_backend
; ============================================================================

chym_nasm_backend:
    push rbp
    mov rbp, rsp
    xor eax, eax
    leave
    ret

; ============================================================================
; chym_load_file
; ============================================================================

chym_load_file:
    push rbp
    mov rbp, rsp
    sub rsp, 64
    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    mov rcx, [rbp-8]
    mov rdx, GENERIC_READ
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp+32], OPEN_EXISTING
    mov dword [rsp+40], FILE_ATTRIBUTE_NORMAL
    mov qword [rsp+48], 0
    call CreateFileA

    cmp rax, -1
    je .load_error

    mov [rbp-32], rax

    mov rcx, [rbp-32]
    mov rdx, [rbp-16]
    mov r8, [rbp-24]
    lea r9, [rbp-40]
    mov dword [rbp-40], 0
    mov qword [rsp+32], 0
    call ReadFile

    mov rcx, [rbp-32]
    call CloseHandle

    mov rax, [rbp-40]
    jmp .done

.load_error:
    xor eax, eax

.done:
    leave
    ret

; ============================================================================
; chym_print_string
; ============================================================================

chym_print_string:
    push rbp
    mov rbp, rsp
    sub rsp, 48
    mov [rbp-16], rdi
    call chym_strlen
    mov rcx, [rel h_stdout]
    mov rdx, [rbp-16]
    mov r8d, eax
    xor r9d, r9d
    lea rax, [rbp-24]
    mov [rsp+32], rax
    call WriteFile
    leave
    ret

; ============================================================================
; chym_print_char
; ============================================================================

chym_print_char:
    push rbp
    mov rbp, rsp
    sub rsp, 48
    mov byte [rbp-16], dil
    mov rcx, [rel h_stdout]
    lea rdx, [rbp-16]
    mov r8d, 1
    xor r9d, r9d
    lea rax, [rbp-24]
    mov [rsp+32], rax
    call WriteFile
    leave
    ret

; ============================================================================
; chym_strlen
; ============================================================================

chym_strlen:
    push rbp
    mov rbp, rsp
    xor eax, eax
.loop:
    cmp byte [rdi+rax], 0
    je .done
    inc rax
    jmp .loop
.done:
    leave
    ret

; ============================================================================
; .rdata 段
; ============================================================================

section .rdata data align=0x1000

db 0

; Fill to file alignment
times (0x6200 - $ + $$) db 0
