; ============================================================
;           Chym ActorSanitizer - Actor Safety
;           Compile-Time Instrumentation
;           Version: 2026.3.12
; ============================================================

; ============================================================
;           Actor Sanitizer Types
; ============================================================

struc actor_sanitizer
    .enabled:          db 0        ; enabled flag
    .track_messages:   db 0        ; track message passes
    .check_deadlock:   db 0        ; check for deadlocks
    .message_log:      dq 0        ; message log buffer
    .actor_graph:     dq 0        ; actor communication graph
    .violations:      dq 0        ; violation list
    .deadlock_timeout: dq 0        ; deadlock detection timeout
ends

struc actor_info
    .id:               dq 0        ; actor ID
    .name:             dq 0        ; actor name
    .mailbox_size:    dq 0        ; mailbox capacity
    .mailbox_used:    dq 0        ; current mailbox usage
    .state:           dq 0        ; actor state pointer
    .linked_actors:   dq 0        ; linked actor IDs
    .linked_count:     dd 0        ; linked actor count
    .monitored_by:    dq 0        ; monitor actor ID
    .spawned_by:      dq 0        ; parent actor ID
    .spawned_actors:  dq 0        ; child actor IDs
    .spawned_count:    dd 0        ; child count
    .message_count:    dq 0        ; messages processed
    .error_count:     dq 0        ; errors encountered
    .state_type:      db 0        ; actor state type
    .behavior:        dq 0        ; behavior function
ends

struc message_info
    .id:              dq 0        ; message ID
    .from_actor:      dq 0        ; sender actor ID
    .to_actor:        dq 0        ; receiver actor ID
    .type:            dq 0        ; message type
    .size:            dq 0        ; message size
    .timestamp:       dq 0        ; send timestamp
    .delivery_time:   dq 0        ; delivery timestamp
    .status:          db 0        ; delivery status
ends

; Actor state types
%define ACTOR_STATE_NORMAL      0
%define ACTOR_STATE_BUSY         1
%define ACTOR_STATE_WAITING      2
%define ACTOR_STATE_TERMINATING  3
%define ACTOR_STATE_DEAD         4

; Message status
%define MSG_STATUS_PENDING       0
%define MSG_STATUS_DELIVERED     1
%define MSG_STATUS_PROCESSED     2
%define MSG_STATUS_FAILED        3

; Violation types
%define VIOLATION_DEADLOCK       1
%define VIOLATION_MEMORY_LEAK    2
%define VIOLATION_INVALID_LINK   3
%define VIOLATION_UNHANDLED_MSG  4
%define VIOLATION_MAILBOX_OVERFLOW 5
%define VIOLATION_RACE_CONDITION 6

; ============================================================
;           Section .data - Global State
; ============================================================

section .data

actor_sanitizer_state:
    dq 0                        ; enabled
    dq 0                        ; track_messages
    dq 0                        ; check_deadlock
    dq 0                        ; message_log
    dq 0                        ; actor_graph
    dq 0                        ; violations
    dq 1000                     ; deadlock_timeout

actor_registry:
    dq 0                        ; actor count
    dq 0                        ; actors array
    dq 0                        ; max_actors

message_log_buffer:
    times 8192 dq 0
message_log_head:
    dq 0
message_log_tail:
    dq 0
message_log_count:
    dq 0

actor_violations:
    times 256 dq 0
violation_count:
    dq 0

deadlock_detected:
    db 0

; Error messages
err_deadlock:
    db "ActorSan: Potential deadlock detected", 0
err_mailbox_overflow:
    db "ActorSan: Mailbox overflow", 0
err_invalid_link:
    db "ActorSan: Invalid actor link", 0
err_unhandled_message:
    db "ActorSan: Unhandled message type", 0
err_race_condition:
    db "ActorSan: Potential race condition", 0

; ============================================================
;           Section .text - Exports
; ============================================================

section .text

global actor_san_init
global actor_san_shutdown
global actor_san_actor_created
global actor_san_actor_linked
global actor_san_actor_terminated
global actor_san_message_sent
global actor_san_message_received
global actor_san_check_deadlock
global actor_san_report_violation
global actor_san_mailbox_push
global actor_san_mailbox_pop

; ============================================================
;           Actor Sanitizer Core
; ============================================================

; actor_san_init - Initialize actor sanitizer
; Output: rax = actor_sanitizer
actor_san_init:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Allocate sanitizer state
    mov rdi, actor_sanitizer_size
    call actor_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-8], rax

    ; Initialize fields
    mov byte [rax + actor_sanitizer.enabled], 1
    mov byte [rax + actor_sanitizer.track_messages], 1
    mov byte [rax + actor_sanitizer.check_deadlock], 1
    mov qword [rax + actor_sanitizer.deadlock_timeout], 1000

    ; Allocate message log
    mov rdi, 8192
    call actor_san_alloc
    test rax, rax
    jz .fail
    mov rcx, [rbp-8]
    mov [rcx + actor_sanitizer.message_log], rax

    ; Allocate actor graph
    mov rdi, actor_graph_size
    call actor_san_alloc
    test rax, rax
    jz .fail
    mov rcx, [rbp-8]
    mov [rcx + actor_sanitizer.actor_graph], rax

    ; Initialize actor registry
    mov qword [actor_registry], 0
    mov rdi, 256
    call actor_san_alloc
    test rax, rax
    jz .fail
    mov [actor_registry + 8], rax
    mov qword [actor_registry + 16], 256

    ; Initialize message log
    mov qword [message_log_head], 0
    mov qword [message_log_tail], 0
    mov qword [message_log_count], 0

    ; Set global state
    mov [actor_sanitizer_state], rax

    mov rax, [rbp-8]
    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; actor_san_shutdown - Shutdown actor sanitizer
actor_san_shutdown:
    ; Check for remaining violations
    mov rdi, [actor_sanitizer_state]
    test rdi, rdi
    jz .done

    ; Check for deadlocks
    mov byte [rdi + actor_sanitizer.check_deadlock], 1
    call actor_san_check_deadlock

.done:
    ret

; ============================================================
;           Actor Lifecycle Events
; ============================================================

; actor_san_actor_created - Report actor creation
; Input: rdi = actor_id, rsi = actor_name, edx = mailbox_size
actor_san_actor_created:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], edx

    ; Check enabled
    mov al, [actor_sanitizer_state]
    test al, al
    jz .done

    ; Allocate actor info
    mov rdi, actor_info_size
    call actor_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-32], rax

    ; Fill actor info
    mov qword [rax + actor_info.id], [rbp-8]
    mov qword [rax + actor_info.name], [rbp-16]
    mov qword [rax + actor_info.mailbox_size], [rbp-24]
    mov qword [rax + actor_info.mailbox_used], 0
    mov qword [rax + actor_info.mailbox_used], 0
    mov byte [rax + actor_info.state], ACTOR_STATE_NORMAL
    mov qword [rax + actor_info.message_count], 0
    mov qword [rax + actor_info.error_count], 0

    ; Add to registry
    mov rdi, [rbp-8]
    mov rsi, [rbp-32]
    call register_actor

    ; Update actor count
    inc qword [actor_registry]

    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; actor_san_actor_linked - Report actor linking
; Input: rdi = actor1_id, rsi = actor2_id
actor_san_actor_linked:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Check enabled
    mov al, [actor_sanitizer_state]
    test al, al
    jz .done

    ; Verify both actors exist
    mov rdi, [rbp-8]
    call lookup_actor
    test rax, rax
    jz .invalid_link
    mov [rbp-24], rax

    mov rdi, [rbp-16]
    call lookup_actor
    test rax, rax
    jz .invalid_link

    ; Add to actor1's linked actors
    mov rdi, [rbp-24]
    mov eax, [rdi + actor_info.linked_count]
    inc eax
    mov [rdi + actor_info.linked_count], eax

    ; Add bidirectional link in graph
    mov rdi, [actor_sanitizer_state]
    mov rdi, [rdi + actor_sanitizer.actor_graph]
    mov rsi, [rbp-8]
    mov rdx, [rbp-16]
    call graph_add_edge

    jmp .done

.invalid_link:
    mov rdi, VIOLATION_INVALID_LINK
    mov rsi, [rbp-8]
    mov rdx, [rbp-16]
    call actor_san_report_violation

.done:
    leave
    ret

; actor_san_actor_terminated - Report actor termination
; Input: rdi = actor_id
actor_san_actor_terminated:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi

    ; Check enabled
    mov al, [actor_sanitizer_state]
    test al, al
    jz .done

    ; Look up actor
    mov rdi, [rbp-8]
    call lookup_actor
    test rax, rax
    jz .not_found
    mov [rbp-16], rax

    ; Update state to dead
    mov byte [rax + actor_info.state], ACTOR_STATE_DEAD

    ; Check linked actors
    movzx ecx, byte [rax + actor_info.linked_count]
    test ecx, ecx
    jz .no_links

    mov rdi, [rax + actor_info.linked_actors]
    xor ebx, ebx
.link_loop:
    cmp ebx, ecx
    jge .no_links

    ; Report linked actor termination
    mov rsi, [rdi + rbx * 8]
    call actor_san_linked_terminated

    inc ebx
    jmp .link_loop

.no_links:
    ; Notify spawner if exists
    mov rdi, [rbp-16]
    mov rdi, [rdi + actor_info.spawned_by]
    test rdi, rdi
    jnz .notify_spawner

    jmp .done

.notify_spawner:
    call actor_san_child_terminated

.not_found:
.done:
    leave
    ret

; actor_san_linked_terminated - Notify linked actor terminated
; Input: rdi = linked_actor_id
actor_san_linked_terminated:
    push rdi

    ; Look up linked actor
    call lookup_actor
    test rax, rax
    jz .done

    ; Increment error count
    inc qword [rax + actor_info.error_count]

    ; Check if trap should be triggered
    cmp qword [rax + actor_info.error_count], 1
    jg .escalate

    jmp .done

.escalate:
    ; This would trigger trap exit in real implementation
    ; For now just log
    nop

.done:
    pop rdi
    ret

; actor_san_child_terminated - Notify child actor terminated
; Input: rdi = parent_actor_id, rsi = child_actor_id
actor_san_child_terminated:
    push rdi
    push rsi

    ; Look up parent
    call lookup_actor
    test rax, rax
    jz .done
    mov [rbp-16], rax

    ; Decrement spawned count
    mov eax, [rax + actor_info.spawned_count]
    test eax, eax
    jz .done
    dec eax
    mov [rax + actor_info.spawned_count], eax

.done:
    pop rsi
    pop rdi
    ret

; ============================================================
;           Message Events
; ============================================================

; actor_san_message_sent - Report message sent
; Input: rdi = from_actor, rsi = to_actor, rdx = msg_type
actor_san_message_sent:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Check enabled
    mov al, [actor_sanitizer_state]
    test al, al
    jz .done

    ; Verify sender exists
    mov rdi, [rbp-8]
    call lookup_actor
    test rax, rax
    jz .invalid_sender
    mov [rbp-32], rax

    ; Verify receiver exists
    mov rdi, [rbp-16]
    call lookup_actor
    test rax, rax
    jz .invalid_receiver
    mov [rbp-40], rax

    ; Create message info
    mov rdi, message_info_size
    call actor_san_alloc
    test rax, rax
    jz .done
    mov [rbp-48], rax

    ; Fill message info
    mov qword [rax + message_info.from_actor], [rbp-8]
    mov qword [rax + message_info.to_actor], [rbp-16]
    mov qword [rax + message_info.type], [rbp-24]
    mov byte [rax + message_info.status], MSG_STATUS_PENDING

    ; Get timestamp
    call get_timestamp
    mov [rax + message_info.timestamp], rax

    ; Add to message log
    mov rdi, [rbp-48]
    call log_message

    ; Increment receiver mailbox
    mov rax, [rbp-40]
    inc qword [rax + actor_info.mailbox_used]

    ; Check mailbox overflow
    mov rdi, [rbp-40]
    call check_mailbox_overflow

    jmp .done

.invalid_sender:
.invalid_receiver:
    mov rdi, VIOLATION_INVALID_LINK
    mov rsi, [rbp-8]
    mov rdx, [rbp-16]
    call actor_san_report_violation

.done:
    leave
    ret

; actor_san_message_received - Report message received
; Input: rdi = actor_id, rsi = msg_type
actor_san_message_received:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Check enabled
    mov al, [actor_sanitizer_state]
    test al, al
    jz .done

    ; Look up actor
    mov rdi, [rbp-8]
    call lookup_actor
    test rax, rax
    jz .done
    mov [rbp-24], rax

    ; Update actor state
    mov byte [rax + actor_info.state], ACTOR_STATE_BUSY

    ; Increment message count
    inc qword [rax + actor_info.message_count]

    ; Decrement mailbox
    dec qword [rax + actor_info.mailbox_used]

    ; Find and update message log entry
    mov rdi, [rbp-8]
    mov rsi, [rbp-16]
    call update_message_received

    jmp .done

.done:
    leave
    ret

; ============================================================
;           Mailbox Operations
; ============================================================

; actor_san_mailbox_push - Report message queued to mailbox
; Input: rdi = actor_id
actor_san_mailbox_push:
    push rdi

    ; Look up actor
    call lookup_actor
    test rax, rax
    jz .done

    ; Increment mailbox usage
    inc qword [rax + actor_info.mailbox_used]

    ; Check overflow
    mov rdi, rax
    call check_mailbox_overflow

.done:
    pop rdi
    ret

; actor_san_mailbox_pop - Report message dequeued from mailbox
; Input: rdi = actor_id
actor_san_mailbox_pop:
    push rdi

    ; Look up actor
    call lookup_actor
    test rax, rax
    jz .done

    ; Decrement mailbox usage
    mov rax, [rax + actor_info.mailbox_used]
    test rax, rax
    jz .already_empty
    dec qword [rax + actor_info.mailbox_used]

.already_empty:
.done:
    pop rdi
    ret

; check_mailbox_overflow - Check if mailbox exceeded capacity
; Input: rdi = actor_info
check_mailbox_overflow:
    push rdi

    mov rsi, [rdi + actor_info.mailbox_used]
    mov rdx, [rdi + actor_info.mailbox_size]
    cmp rsi, rdx
    jle .ok

    ; Overflow detected
    mov rcx, [rdi + actor_info.id]
    mov rdi, VIOLATION_MAILBOX_OVERFLOW
    call actor_san_report_violation

.ok:
    pop rdi
    ret

; ============================================================
;           Deadlock Detection
; ============================================================

; actor_san_check_deadlock - Check for potential deadlocks
; Output: eax = 1 if deadlock detected
actor_san_check_deadlock:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Check enabled
    mov al, [actor_sanitizer_state]
    test al, al
    jz .not_enabled

    ; Build wait graph
    mov rdi, [actor_sanitizer_state]
    mov rdi, [rdi + actor_sanitizer.actor_graph]
    call build_wait_graph
    test eax, eax
    jnz .graph_built

.not_enabled:
    xor eax, eax
    jmp .done

.graph_built:
    ; Detect cycles in wait graph
    mov rdi, [actor_sanitizer_state]
    mov rdi, [rdi + actor_sanitizer.actor_graph]
    call detect_cycle
    test eax, eax
    jnz .deadlock_found

    ; No deadlock
    xor eax, eax
    jmp .done

.deadlock_found:
    mov byte [deadlock_detected], 1
    mov rdi, err_deadlock
    call actor_san_report_violation
    mov eax, 1

.done:
    leave
    ret

; build_wait_graph - Build actor wait-for graph
; Input: rdi = actor_graph
; Output: eax = 0 on success
build_wait_graph:
    ; Iterate through actors and their wait states
    ; Build edges: actor -> actor it's waiting on

    mov rdi, [actor_registry + 8]  ; actors array
    mov ecx, [actor_registry]     ; actor count
    xor ebx, ebx

.actor_loop:
    cmp ebx, ecx
    jge .done

    ; Check if actor is waiting
    mov rax, [rdi + rbx * 8]
    movzx edx, byte [rax + actor_info.state]
    cmp dl, ACTOR_STATE_WAITING
    jne .next_actor

    ; Actor is waiting - add edge to wait target
    ; (In real impl, would track what actor is waiting on)
    nop

.next_actor:
    inc ebx
    jmp .actor_loop

.done:
    xor eax, eax
    ret

; detect_cycle - Detect cycle in graph using DFS
; Input: rdi = actor_graph
; Output: eax = 1 if cycle found
detect_cycle:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi

    ; Initialize visited and recursion stack
    mov rdi, 256
    call actor_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-16], rax

    mov rdi, 256
    call actor_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-24], rax

    ; DFS from each unvisited node
    xor ebx, ebx
    mov ecx, [actor_registry]
.dfs_loop:
    cmp ebx, ecx
    jge .no_cycle

    mov rdi, [rbp-16]
    cmp byte [rdi + rbx], 0
    jnz .next_node

    mov rdi, [rbp-8]
    mov rsi, rbx
    mov rdx, [rbp-16]
    mov rcx, [rbp-24]
    call dfs_visit
    test eax, eax
    jnz .found_cycle

.next_node:
    inc ebx
    jmp .dfs_loop

.no_cycle:
    xor eax, eax
    jmp .done

.found_cycle:
    mov eax, 1

.done:
    leave
    ret

.fail:
    xor eax, eax
    ret

; dfs_visit - DFS visit for cycle detection
; Input: rdi = graph, rsi = node, rdx = visited, rcx = rec_stack
; Output: eax = 1 if cycle found
dfs_visit:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx
    mov [rbp-32], rcx

    ; Mark visited
    mov byte [rdx + rsi], 1

    ; Mark in recursion stack
    mov byte [rcx + rsi], 1

    ; For each neighbor
    ; (simplified - real impl would iterate edges)
    nop

    ; Remove from recursion stack
    mov byte [rcx + rsi], 0

    xor eax, eax
    leave
    ret

; ============================================================
;           Violation Reporting
; ============================================================

; actor_san_report_violation - Report a violation
; Input: rdi = violation_type, rsi = actor1, rdx = actor2
actor_san_report_violation:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], edi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Add to violations list
    mov rax, [violation_count]
    inc rax
    mov [violation_count], rax

    ; Store violation info
    mov rdi, 32
    call actor_san_alloc
    test rax, rax
    jz .done
    mov [rax], edi          ; violation type
    mov [rax + 8], rsi      ; actor1
    mov [rax + 16], rdx     ; actor2
    call get_timestamp
    mov [rax + 24], rax     ; timestamp

    ; Add to violation array
    mov ecx, [violation_count]
    dec ecx
    imul rcx, 8
    mov rdx, actor_violations
    mov [rdx + rcx], rax

    ; Log error
    mov edi, [rbp-8]
    call log_violation

.done:
    leave
    ret

; log_violation - Log violation message
; Input: edi = violation_type
log_violation:
    push edi

    cmp edi, VIOLATION_DEADLOCK
    je .log_deadlock

    cmp edi, VIOLATION_MAILBOX_OVERFLOW
    je .log_mailbox

    cmp edi, VIOLATION_INVALID_LINK
    je .log_link

    cmp edi, VIOLATION_UNHANDLED_MSG
    je .log_unhandled

    cmp edi, VIOLATION_RACE_CONDITION
    je .log_race

    jmp .done

.log_deadlock:
    mov rdi, err_deadlock
    call print_message
    jmp .done

.log_mailbox:
    mov rdi, err_mailbox_overflow
    call print_message
    jmp .done

.log_link:
    mov rdi, err_invalid_link
    call print_message
    jmp .done

.log_unhandled:
    mov rdi, err_unhandled_message
    call print_message
    jmp .done

.log_race:
    mov rdi, err_race_condition
    call print_message

.done:
    pop edi
    ret

; ============================================================
;           Utility Functions
; ============================================================

; register_actor - Add actor to registry
; Input: rdi = actor_id, rsi = actor_info
register_actor:
    push rdi
    push rsi

    mov rax, [actor_registry]
    mov rcx, [actor_registry + 16]
    cmp rax, rcx
    jge .full

    imul rax, 8
    mov rcx, [actor_registry + 8]
    mov [rcx + rax], rsi

    jmp .done

.full:
    ; Registry full - should not happen
    nop

.done:
    pop rsi
    pop rdi
    ret

; lookup_actor - Look up actor by ID
; Input: rdi = actor_id
; Output: rax = actor_info or NULL
lookup_actor:
    push rbx
    push rcx

    mov rbx, [actor_registry]
    mov rcx, [actor_registry + 8]

.lookup_loop:
    dec rbx
    js .not_found

    mov rax, [rcx + rbx * 8]
    cmp [rax + actor_info.id], rdi
    jne .lookup_loop

    jmp .done

.not_found:
    xor rax, rax

.done:
    pop rcx
    pop rbx
    ret

; log_message - Add message to log
; Input: rdi = message_info
log_message:
    push rdi

    mov rax, [message_log_count]
    inc rax
    mov [message_log_count], rax

    ; Add to circular buffer
    mov rcx, [message_log_tail]
    imul rcx, 8
    mov rdx, message_log_buffer
    mov [rdx + rcx], rdi

    ; Advance tail
    mov rax, [message_log_tail]
    inc rax
    and rax, 1023  ; buffer size - 1
    mov [message_log_tail], rax

.done:
    pop rdi
    ret

; update_message_received - Update message status
; Input: rdi = actor_id, rsi = msg_type
update_message_received:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Search message log for matching message
    mov rbx, [message_log_head]
    mov rcx, [message_log_count]
    mov rdx, message_log_buffer

.search_loop:
    cmp rbx, rcx
    jge .not_found

    mov rax, [rdx + rbx * 8]
    cmp [rax + message_info.to_actor], [rbp-8]
    jne .next

    cmp [rax + message_info.type], [rbp-16]
    jne .next

    ; Found message - update status
    mov byte [rax + message_info.status], MSG_STATUS_PROCESSED
    call get_timestamp
    mov [rax + message_info.delivery_time], rax
    jmp .found

.next:
    inc rbx
    jmp .search_loop

.found:
.not_found:
    leave
    ret

; graph_add_edge - Add edge to actor graph
; Input: rdi = graph, rsi = from_actor, rdx = to_actor
graph_add_edge:
    push rdi
    push rsi
    push rdx

    ; Simplified - add to adjacency list
    nop

    pop rdx
    pop rsi
    pop rdi
    ret

; get_timestamp - Get current timestamp
; Output: rax = timestamp
get_timestamp:
    push rcx
    push rdx

    ; Use rdtsc or system time
    xor eax, eax
    cpuid
    rdtsc
    shl rdx, 32
    or rax, rdx

    pop rdx
    pop rcx
    ret

; print_message - Print message to output
; Input: rdi = message string
print_message:
    push rdi
    push rcx

    ; Simplified - in real impl would use proper I/O
    nop

    pop rcx
    pop rdi
    ret

; actor_san_alloc - Allocate memory
; Input: rdi = size
; Output: rax = pointer
actor_san_alloc:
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

%define actor_sanitizer_size    64
%define actor_info_size         96
%define message_info_size       72
%define actor_graph_size        256
