; ============================================================
;           Chym ChannelSanitizer - Channel Safety
;           Compile-Time Instrumentation
;           Version: 2026.3.12
; ============================================================

; ============================================================
;           Channel Sanitizer Types
; ============================================================

struc channel_sanitizer
    .enabled:          db 0        ; enabled flag
    .track_operations: db 0        ; track channel operations
    .check_capacity:   db 0        ; check channel capacity
    .detect_leaks:     db 0        ; detect channel leaks
    .channels:         dq 0        ; channel registry
    .buffer_log:      dq 0        ; operation buffer log
    .violations:      dq 0        ; violation list
ends

struc channel_info
    .id:               dq 0        ; channel ID
    .name:             dq 0        ; channel name
    .channel_type:     db 0        ; type (send/recv/both)
    .direction:        db 0        ; direction
    .capacity:        dq 0        ; buffer capacity (0 = infinite)
    .buffer_used:     dq 0        ; current buffer usage
    .buffer:          dq 0        ; message buffer
    .send_count:      dq 0        ; total sends
    .recv_count:      dq 0        ; total receives
    .close_count:     dq 0        ; close count
    .owner_actor:     dq 0        ; owning actor
    .linked_channels:  dq 0        ; linked channel IDs
    .state:           db 0        ; channel state
ends

struc buffer_entry
    .message:          dq 0        ; message pointer
    .size:            dq 0        ; message size
    .timestamp:       dq 0        ; send timestamp
    .sender:          dq 0        ; sender actor ID
    .status:          db 0        ; entry status
ends

; Channel types
%define CHAN_TYPE_UNBUFFERED     0
%define CHAN_TYPE_BUFFERED       1
%define CHAN_TYPE_DROPPING       2
%define CHAN_TYPE_SLIDING        3

; Channel direction
%define CHAN_DIR_SEND            1
%define CHAN_DIR_RECV            2
%define CHAN_DIR_BOTH            3

; Channel state
%define CHAN_STATE_OPEN          0
%define CHAN_STATE_CLOSING       1
%define CHAN_STATE_CLOSED        2
%define CHAN_STATE_INVALID       3

; Channel violations
%define CHAN_VIOL_SEND_CLOSED    1
%define CHAN_VIOL_RECV_CLOSED    2
%define CHAN_VIOL_OVERFLOW       3
%define CHAN_VIOL_DEADLOCK       4
%define CHAN_VIOL_DOUBLE_CLOSE   5
%define CHAN_VIOL_RACE_COND      6

; ============================================================
;           Section .data - Global State
; ============================================================

section .data

channel_sanitizer_state:
    dq 0                        ; enabled
    dq 0                        ; track_operations
    dq 0                        ; check_capacity
    dq 0                        ; detect_leaks
    dq 0                        ; channels
    dq 0                        ; buffer_log
    dq 0                        ; violations

channel_registry:
    dq 0                        ; channel count
    dq 0                        ; channels array
    dq 0                        ; max channels

channel_buffer_log:
    times 4096 dq 0
channel_log_head:
    dq 0
channel_log_tail:
    dq 0
channel_log_count:
    dq 0

channel_violations:
    times 256 dq 0
channel_violation_count:
    dq 0

; Error messages
err_send_on_closed:
    db "ChannelSan: Send on closed channel", 0
err_recv_on_closed:
    db "ChannelSan: Receive on closed channel", 0
err_channel_overflow:
    db "ChannelSan: Channel buffer overflow", 0
err_double_close:
    db "ChannelSan: Double close detected", 0
err_channel_deadlock:
    db "ChannelSan: Channel deadlock detected", 0

; ============================================================
;           Section .text - Exports
; ============================================================

section .text

global channel_san_init
global channel_san_shutdown
global channel_san_create
global channel_san_close
global channel_san_send
global channel_san_recv
global channel_san_select
global channel_san_check_violations
global channel_san_report_violation

; ============================================================
;           Channel Sanitizer Core
; ============================================================

; channel_san_init - Initialize channel sanitizer
; Output: rax = channel_sanitizer
channel_san_init:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Allocate sanitizer state
    mov rdi, channel_sanitizer_size
    call channel_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-8], rax

    ; Initialize fields
    mov byte [rax + channel_sanitizer.enabled], 1
    mov byte [rax + channel_sanitizer.track_operations], 1
    mov byte [rax + channel_sanitizer.check_capacity], 1
    mov byte [rax + channel_sanitizer.detect_leaks], 1

    ; Allocate channel registry
    mov rdi, 256
    call channel_san_alloc
    test rax, rax
    jz .fail
    mov rcx, [rbp-8]
    mov [rcx + channel_sanitizer.channels], rax

    ; Initialize registry
    mov qword [channel_registry], 0
    mov qword [channel_registry + 8], rax
    mov qword [channel_registry + 16], 256

    ; Initialize buffer log
    mov qword [channel_log_head], 0
    mov qword [channel_log_tail], 0
    mov qword [channel_log_count], 0

    ; Set global state
    mov [channel_sanitizer_state], rax

    mov rax, [rbp-8]
    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; channel_san_shutdown - Shutdown channel sanitizer
channel_san_shutdown:
    push rdi

    ; Check for leaks
    mov al, [channel_sanitizer_state + 4]
    test al, al
    jz .done

    call channel_san_check_leaks

.done:
    pop rdi
    ret

; ============================================================
;           Channel Lifecycle
; ============================================================

; channel_san_create - Report channel creation
; Input: rdi = channel_id, rsi = channel_type, edx = capacity
channel_san_create:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], edx

    ; Check enabled
    mov al, [channel_sanitizer_state]
    test al, al
    jz .done

    ; Allocate channel info
    mov rdi, channel_info_size
    call channel_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-32], rax

    ; Fill channel info
    mov qword [rax + channel_info.id], [rbp-8]
    mov byte [rax + channel_info.channel_type], [rbp-16]
    mov qword [rax + channel_info.capacity], [rbp-24]
    mov qword [rax + channel_info.buffer_used], 0
    mov qword [rax + channel_info.send_count], 0
    mov qword [rax + channel_info.recv_count], 0
    mov qword [rax + channel_info.close_count], 0
    mov byte [rax + channel_info.state], CHAN_STATE_OPEN

    ; Allocate buffer if buffered
    movzx eax, byte [rbp-16]
    cmp al, CHAN_TYPE_UNBUFFERED
    je .skip_buffer

    mov rdi, [rbp-24]
    imul rdi, buffer_entry_size
    call channel_san_alloc
    test rax, rax
    jz .fail
    mov rcx, [rbp-32]
    mov [rcx + channel_info.buffer], rax

.skip_buffer:
    ; Register channel
    mov rdi, [rbp-8]
    mov rsi, [rbp-32]
    call register_channel

    ; Update count
    inc qword [channel_registry]

    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; channel_san_close - Report channel close
; Input: rdi = channel_id
channel_san_close:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi

    ; Check enabled
    mov al, [channel_sanitizer_state]
    test al, al
    jz .done

    ; Look up channel
    mov rdi, [rbp-8]
    call lookup_channel
    test rax, rax
    jz .not_found
    mov [rbp-16], rax

    ; Check if already closed
    movzx ebx, byte [rax + channel_info.state]
    cmp bl, CHAN_STATE_CLOSED
    je .already_closed

    cmp bl, CHAN_STATE_CLOSING
    je .already_closing

    ; Update state
    mov byte [rax + channel_info.state], CHAN_STATE_CLOSING
    inc qword [rax + channel_info.close_count]

    ; Check for buffered messages
    mov rcx, [rax + channel_info.buffer_used]
    test rcx, rcx
    jnz .has_buffered

    ; All messages drained, close now
    mov byte [rax + channel_info.state], CHAN_STATE_CLOSED
    jmp .done

.has_buffered:
    ; Will close when buffer drains
    jmp .done

.already_closed:
    mov rdi, CHAN_VIOL_DOUBLE_CLOSE
    mov rsi, [rbp-8]
    call channel_san_report_violation
    jmp .done

.already_closing:
    ; Already closing
    jmp .done

.not_found:
.done:
    leave
    ret

; ============================================================
;           Channel Operations
; ============================================================

; channel_san_send - Report channel send
; Input: rdi = channel_id, rsi = actor_id, rdx = message_size
; Output: eax = 0 success, 1 violation
channel_san_send:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Check enabled
    mov al, [channel_sanitizer_state]
    test al, al
    jz .success

    ; Look up channel
    mov rdi, [rbp-8]
    call lookup_channel
    test rax, rax
    jz .not_found
    mov [rbp-32], rax

    ; Check if channel is closed
    movzx ebx, byte [rax + channel_info.state]
    cmp bl, CHAN_STATE_CLOSED
    je .send_on_closed

    cmp bl, CHAN_STATE_CLOSING
    je .send_on_closing

    ; Check capacity
    movzx eax, byte [rax + channel_info.channel_type]
    cmp al, CHAN_TYPE_UNBUFFERED
    je .unbuffered_send

    ; Buffered channel
    mov rcx, [rax + channel_info.buffer_used]
    mov r8, [rax + channel_info.capacity]
    cmp rcx, r8
    jge .overflow

    ; Add to buffer
    mov rdi, [rbp-32]
    mov rsi, [rbp-16]
    mov rdx, [rbp-24]
    call channel_buffer_add
    test eax, eax
    jnz .fail

.unbuffered_send:
    ; Unbuffered - check for waiting receiver
    ; In real impl, would check select state
    nop

    ; Increment send count
    mov rax, [rbp-32]
    inc qword [rax + channel_info.send_count]

    ; Log operation
    movzx edi, byte [rax + channel_info.channel_type]
    call log_channel_operation

.success:
    xor eax, eax
    jmp .done

.send_on_closed:
    mov rdi, CHAN_VIOL_SEND_CLOSED
    mov rsi, [rbp-8]
    xor edx, edx
    call channel_san_report_violation
    mov eax, 1
    jmp .done

.send_on_closing:
    ; Allow send on closing channel until fully closed
    jmp .success

.overflow:
    mov rdi, CHAN_VIOL_OVERFLOW
    mov rsi, [rbp-8]
    xor edx, edx
    call channel_san_report_violation
    mov eax, 1
    jmp .done

.not_found:
.fail:
    mov eax, 1

.done:
    leave
    ret

; channel_san_recv - Report channel receive
; Input: rdi = channel_id, rsi = actor_id
; Output: eax = 0 success, 1 violation
channel_san_recv:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Check enabled
    mov al, [channel_sanitizer_state]
    test al, al
    jz .success

    ; Look up channel
    mov rdi, [rbp-8]
    call lookup_channel
    test rax, rax
    jz .not_found
    mov [rbp-32], rax

    ; Check if channel is closed
    movzx ebx, byte [rax + channel_info.state]
    cmp bl, CHAN_STATE_CLOSED
    je .recv_on_closed

    ; Check if channel is closing
    cmp bl, CHAN_STATE_CLOSING
    je .check_closing

    ; Check buffer
    movzx eax, byte [rax + channel_info.channel_type]
    cmp al, CHAN_TYPE_UNBUFFERED
    je .unbuffered_recv

    ; Buffered channel
    mov rcx, [rax + channel_info.buffer_used]
    test rcx, rcx
    jz .buffer_empty

    ; Remove from buffer
    mov rdi, [rbp-32]
    call channel_buffer_remove
    test eax, eax
    jnz .fail

.unbuffered_recv:
    ; Unbuffered - would block waiting for sender
    ; In real impl, check select state
    nop

    ; Increment recv count
    mov rax, [rbp-32]
    inc qword [rax + channel_info.recv_count]

    ; Check if channel should close now
    cmp bl, CHAN_STATE_CLOSING
    jne .success

    ; Check if buffer is empty
    mov rcx, [rax + channel_info.buffer_used]
    test rcx, rcx
    jnz .success

    ; Buffer empty, close channel
    mov byte [rax + channel_info.state], CHAN_STATE_CLOSED
    jmp .success

.recv_on_closed:
    mov rdi, CHAN_VIOL_RECV_CLOSED
    mov rsi, [rbp-8]
    xor edx, edx
    call channel_san_report_violation
    mov eax, 1
    jmp .done

.check_closing:
    ; Allow recv on closing channel until buffer empty
    mov rcx, [rax + channel_info.buffer_used]
    test rcx, rcx
    jnz .unbuffered_recv

    ; Buffer empty, treat as closed
    mov byte [rax + channel_info.state], CHAN_STATE_CLOSED
    mov rdi, CHAN_VIOL_RECV_CLOSED
    mov rsi, [rbp-8]
    xor edx, edx
    call channel_san_report_violation
    mov eax, 1
    jmp .done

.buffer_empty:
    ; Would block waiting for message
    ; In real impl, register as waiting
    jmp .success

.success:
    xor eax, eax
    jmp .done

.not_found:
.fail:
    mov eax, 1

.done:
    leave
    ret

; ============================================================
;           Select Statement
; ============================================================

; channel_san_select - Report select statement
; Input: rdi = select_id, rsi = channel_count
channel_san_select:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Check enabled
    mov al, [channel_sanitizer_state]
    test al, al
    jz .done

    ; For each channel in select:
    ; - Check if any are ready (buffered messages)
    ; - Check for deadlock if none ready
    ; - Track which branch selected

    mov rcx, [rbp-16]
    xor ebx, ebx
    mov rdx, [rbp-8]

.check_loop:
    cmp ebx, ecx
    jge .done_checking

    ; Check channel [rdx + rbx*8]
    ; - Is it ready?
    ; - Is it closed?

    inc ebx
    jmp .check_loop

.done_checking:
    ; No ready channels - potential deadlock
    ; In real impl, would analyze for deadlock

.done:
    leave
    ret

; ============================================================
;           Buffer Operations
; ============================================================

; channel_buffer_add - Add message to channel buffer
; Input: rdi = channel_info, rsi = sender_id, rdx = message_size
; Output: eax = 0 success
channel_buffer_add:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Allocate buffer entry
    mov rdi, buffer_entry_size
    call channel_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-32], rax

    ; Fill entry
    mov qword [rax + buffer_entry.sender], [rbp-16]
    mov qword [rax + buffer_entry.size], [rbp-24]
    call get_timestamp_channel
    mov [rax + buffer_entry.timestamp], rax
    mov byte [rax + buffer_entry.status], 0

    ; Add to buffer
    mov rdi, [rbp-8]
    mov rsi, [rbp-32]
    call buffer_enqueue
    test eax, eax
    jnz .fail

    ; Increment buffer used
    mov rax, [rbp-8]
    inc qword [rax + channel_info.buffer_used]

    xor eax, eax
    jmp .done

.fail:
    mov eax, 1

.done:
    leave
    ret

; channel_buffer_remove - Remove message from channel buffer
; Input: rdi = channel_info
; Output: eax = 0 success
channel_buffer_remove:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi

    ; Check buffer not empty
    mov rax, [rdi + channel_info.buffer_used]
    test rax, rax
    jz .empty

    ; Remove from buffer
    mov rdi, [rdi + channel_info.buffer]
    call buffer_dequeue
    test eax, eax
    jnz .fail

    ; Decrement buffer used
    mov rax, [rbp-8]
    dec qword [rax + channel_info.buffer_used]

    ; If channel was closing and buffer now empty, close
    movzx ebx, byte [rax + channel_info.state]
    cmp bl, CHAN_STATE_CLOSING
    jne .done

    mov rcx, [rax + channel_info.buffer_used]
    test rcx, rcx
    jnz .done

    mov byte [rax + channel_info.state], CHAN_STATE_CLOSED

    xor eax, eax
    jmp .done

.empty:
.fail:
    mov eax, 1

.done:
    leave
    ret

; buffer_enqueue - Add entry to buffer
; Input: rdi = buffer, rsi = entry
buffer_enqueue:
    push rdi
    push rsi

    ; Get buffer count
    mov rax, [rdi]
    inc rax
    mov [rdi], rax

    ; Store entry
    shl rax, 3
    add rdi, 8
    mov [rdi + rax], rsi

    pop rsi
    pop rdi
    xor eax, eax
    ret

; buffer_dequeue - Remove entry from buffer
; Input: rdi = buffer
; Output: rax = entry
buffer_dequeue:
    ; Get first entry
    mov rax, [rdi + 8]  ; first entry

    ; Shift entries
    dec qword [rdi]
    mov rcx, [rdi]
    shl rcx, 3
    add rcx, 8
    lea rdi, [rdi + 8]
    mov rsi, rdi
    inc rsi
    rep movsb

    ret

; ============================================================
;           Violation Detection
; ============================================================

; channel_san_check_violations - Check all channels for violations
channel_san_check_violations:
    push rbp
    mov rbp, rsp

    ; Check each channel
    mov rbx, [channel_registry]
    mov rcx, [channel_registry + 8]
    xor edx, edx

.check_loop:
    cmp edx, ebx
    jge .done

    mov rax, [rcx + rdx * 8]

    ; Check for violations
    movzx edi, byte [rax + channel_info.state]

    inc edx
    jmp .check_loop

.done:
    leave
    ret

; channel_san_check_leaks - Check for channel leaks
channel_san_check_leaks:
    push rbx
    push rcx

    mov rbx, [channel_registry]
    mov rcx, [channel_registry + 8]
    xor edx, edx

.check_loop:
    cmp edx, ebx
    jge .done

    mov rax, [rcx + rdx * 8]

    ; Check if channel was never closed
    movzx edi, byte [rax + channel_info.state]
    cmp dil, CHAN_STATE_OPEN
    jne .next

    ; Open channel with no messages - potential leak
    mov rdi, [rax + channel_info.id]
    ; TODO: report leak

.next:
    inc edx
    jmp .check_loop

.done:
    pop rcx
    pop rbx
    ret

; channel_san_report_violation - Report violation
; Input: edi = violation_type, esi = channel_id, edx = actor_id
channel_san_report_violation:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], edi
    mov [rbp-16], esi
    mov [rbp-24], edx

    ; Add to violations list
    mov rax, [channel_violation_count]
    inc rax
    mov [channel_violation_count], rax

    ; Allocate violation entry
    mov rdi, 32
    call channel_san_alloc
    test rax, rax
    jz .done
    mov [rbp-32], rax

    ; Fill violation
    mov dword [rax], edi
    mov [rax + 4], esi
    mov [rax + 8], edx
    call get_timestamp_channel
    mov [rax + 16], rax

    ; Store in violations array
    mov ecx, [channel_violation_count]
    dec ecx
    imul rcx, 8
    mov rdx, channel_violations
    mov [rdx + rcx], rax

    ; Log error
    mov edi, [rbp-8]
    call log_channel_violation

.done:
    leave
    ret

; log_channel_violation - Log channel violation
; Input: edi = violation_type
log_channel_violation:
    push edi

    cmp edi, CHAN_VIOL_SEND_CLOSED
    je .log_send_closed

    cmp edi, CHAN_VIOL_RECV_CLOSED
    je .log_recv_closed

    cmp edi, CHAN_VIOL_OVERFLOW
    je .log_overflow

    cmp edi, CHAN_VIOL_DOUBLE_CLOSE
    je .log_double_close

    cmp edi, CHAN_VIOL_DEADLOCK
    je .log_deadlock

    jmp .done

.log_send_closed:
    mov rdi, err_send_on_closed
    call print_channel_message
    jmp .done

.log_recv_closed:
    mov rdi, err_recv_on_closed
    call print_channel_message
    jmp .done

.log_overflow:
    mov rdi, err_channel_overflow
    call print_channel_message
    jmp .done

.log_double_close:
    mov rdi, err_double_close
    call print_channel_message
    jmp .done

.log_deadlock:
    mov rdi, err_channel_deadlock
    call print_channel_message

.done:
    pop edi
    ret

; log_channel_operation - Log channel operation
; Input: edi = channel_type
log_channel_operation:
    push rdi

    ; Add to circular buffer
    mov rax, [channel_log_count]
    inc rax
    mov [channel_log_count], rax

    mov rcx, [channel_log_tail]
    imul rcx, 8
    mov rdx, channel_buffer_log
    mov [rdx + rcx], rdi

    mov rax, [channel_log_tail]
    inc rax
    and rax, 511  ; buffer size - 1
    mov [channel_log_tail], rax

    pop rdi
    ret

; ============================================================
;           Utility Functions
; ============================================================

; register_channel - Add channel to registry
; Input: edi = channel_id, esi = channel_info
register_channel:
    push rdi
    push rsi

    mov rax, [channel_registry]
    mov rcx, [channel_registry + 16]
    cmp rax, rcx
    jge .full

    imul rax, 8
    mov rcx, [channel_registry + 8]
    mov [rcx + rax], rsi

    jmp .done

.full:
    nop

.done:
    pop rsi
    pop rdi
    ret

; lookup_channel - Look up channel by ID
; Input: edi = channel_id
; Output: rax = channel_info or NULL
lookup_channel:
    push rbx
    push rcx

    mov rbx, [channel_registry]
    mov rcx, [channel_registry + 8]

.lookup_loop:
    dec rbx
    js .not_found

    mov rax, [rcx + rbx * 8]
    cmp dword [rax + channel_info.id], edi
    jne .lookup_loop

    jmp .done

.not_found:
    xor rax, rax

.done:
    pop rcx
    pop rbx
    ret

; get_timestamp_channel - Get current timestamp
; Output: rax = timestamp
get_timestamp_channel:
    push rcx
    push rdx

    xor eax, eax
    cpuid
    rdtsc
    shl rdx, 32
    or rax, rdx

    pop rdx
    pop rcx
    ret

; print_channel_message - Print message
; Input: rdi = message
print_channel_message:
    push rdi
    push rcx

    nop

    pop rcx
    pop rdi
    ret

; channel_san_alloc - Allocate memory
; Input: rdi = size
; Output: rax = pointer
channel_san_alloc:
    push rdi

    add rdi, 15
    and rdi, -16

    sub rsp, rdi
    mov rax, rsp

    pop rdi
    ret

; ============================================================
;           Constants
; ============================================================

%define channel_sanitizer_size   64
%define channel_info_size        88
%define buffer_entry_size        40
