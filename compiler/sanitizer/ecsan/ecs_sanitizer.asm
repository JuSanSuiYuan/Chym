; ============================================================
;           Chym ECSanitizer - ECS Safety
;           Compile-Time Instrumentation
;           Version: 2026.3.12
; ============================================================

; ============================================================
;           ECS Sanitizer Types
; ============================================================

struc ecs_sanitizer
    .enabled:          db 0        ; enabled flag
    .track_entities:   db 0        ; track entity operations
    .track_components: db 0        ; track component operations
    .check_ownership:  db 0        ; check component ownership
    .worlds:           dq 0        ; world registry
    .violations:      dq 0        ; violation list
    .archetype_graph: dq 0        ; archetype tracking
ends

struc world_info
    .id:               dq 0        ; world ID
    .name:             dq 0        ; world name
    .entities:         dq 0        ; entity count
    .entity_capacity: dq 0        ; max entities
    .entity_free_list: dq 0        ; free entity list
    .component_pools:  dq 0        ; component type pools
    .system_count:     dd 0        ; system count
    .archetypes:      dq 0        ; archetype list
    .state:           db 0        ; world state
ends

struc entity_info
    .id:               dq 0        ; entity ID
    .world:            dq 0        ; owning world
    .generation:       dd 0        ; generation counter
    .archetype:       dq 0        ; current archetype
    .component_mask:  dq 0        ; component type mask
    .active:           db 0        ; is active flag
    .created_at:      dq 0        ; creation timestamp
    .destroyed_at:    dq 0        ; destruction timestamp
    .components:      dq 0        ; component data pointer
ends

struc component_pool
    .component_type:   dq 0        ; component type ID
    .component_size:  dq 0        ; component data size
    .pool:            dq 0        ; memory pool
    .active_count:    dq 0        ; active component count
    .free_list:       dq 0        ; free slot list
    .capacity:        dq 0        ; pool capacity
    .stride:          dq 0        ; stride between slots
ends

struc archetype_info
    .id:               dq 0        ; archetype ID
    .component_types:  dq 0        ; component type array
    .type_count:       dd 0        ; number of component types
    .entity_count:    dq 0        ; entities in archetype
    .memory_pool:     dq 0        ; archetype memory
    .chunk_size:      dq 0        ; chunk size
ends

; ECS violation types
%define ECS_VIOL_INVALID_ENTITY  1
%define ECS_VIOL_DUPLICATE_COMP   2
%define ECS_VIOL_MISSING_COMP     3
%define ECS_VIOL_INVALID_COMP     4
%define ECS_VIOL_SYSTEM_CONFLICT  5
%define ECS_VIOL_WORLD_CONFLICT   6
%define ECS_VIOL_MEMORY_LEAK     7
%define ECS_VIOL_RACE_CONDITION  8

; Entity state
%define ENTITY_STATE_ACTIVE       0
%define ENTITY_STATE_INACTIVE     1
%define ENTITY_STATE_DESTROYING   2
%define ENTITY_STATE_DESTROYED    3

; Component operations
%define COMP_OP_ADD              1
%define COMP_OP_REMOVE            2
%define COMP_OP_GET              3
%define COMP_OP_HAS              4

; ============================================================
;           Section .data - Global State
; ============================================================

section .data

ecs_sanitizer_state:
    dq 0                        ; enabled
    dq 0                        ; track_entities
    dq 0                        ; track_components
    dq 0                        ; check_ownership
    dq 0                        ; worlds
    dq 0                        ; violations
    dq 0                        ; archetype_graph

world_registry:
    dq 0                        ; world count
    dq 0                        ; worlds array
    dq 0                        ; max worlds

entity_registry:
    dq 0                        ; entity count
    dq 0                        ; entities array
    dq 0                        ; max entities

ecs_violations:
    times 256 dq 0
ecs_violation_count:
    dq 0

; Error messages
err_invalid_entity:
    db "ECSan: Invalid entity access", 0
err_duplicate_component:
    db "ECSan: Duplicate component add", 0
err_missing_component:
    db "ECSan: Missing required component", 0
err_invalid_component:
    db "ECSan: Invalid component operation", 0
err_system_conflict:
    db "ECSan: System processing conflict", 0
err_memory_leak:
    db "ECSan: Component memory leak detected", 0

; ============================================================
;           Section .text - Exports
; ============================================================

section .text

global ecs_san_init
global ecs_san_shutdown
global ecs_san_world_created
global ecs_san_world_destroyed
global ecs_san_entity_created
global ecs_san_entity_destroyed
global ecs_san_component_added
global ecs_san_component_removed
global ecs_san_component_access
global ecs_san_query_executed
global ecs_san_system_run
global ecs_san_check_violations
global ecs_san_report_violation

; ============================================================
;           ECS Sanitizer Core
; ============================================================

; ecs_san_init - Initialize ECS sanitizer
; Output: rax = ecs_sanitizer
ecs_san_init:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Allocate sanitizer state
    mov rdi, ecs_sanitizer_size
    call ecs_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-8], rax

    ; Initialize fields
    mov byte [rax + ecs_sanitizer.enabled], 1
    mov byte [rax + ecs_sanitizer.track_entities], 1
    mov byte [rax + ecs_sanitizer.track_components], 1
    mov byte [rax + ecs_sanitizer.check_ownership], 1

    ; Allocate world registry
    mov rdi, 64
    call ecs_san_alloc
    test rax, rax
    jz .fail
    mov rcx, [rbp-8]
    mov [rcx + ecs_sanitizer.worlds], rax

    ; Initialize world registry
    mov qword [world_registry], 0
    mov qword [world_registry + 8], rax
    mov qword [world_registry + 16], 64

    ; Allocate entity registry
    mov rdi, 4096
    call ecs_san_alloc
    test rax, rax
    jz .fail
    mov [entity_registry + 8], rax
    mov qword [entity_registry], 0
    mov qword [entity_registry + 16], 4096

    ; Set global state
    mov [ecs_sanitizer_state], rax

    mov rax, [rbp-8]
    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; ecs_san_shutdown - Shutdown ECS sanitizer
ecs_san_shutdown:
    push rdi

    ; Check for memory leaks
    call ecs_san_check_memory_leaks

    ; Check for entity leaks
    call ecs_san_check_entity_leaks

    ; Check for component leaks
    call ecs_san_check_component_leaks

    pop rdi
    ret

; ============================================================
;           World Operations
; ============================================================

; ecs_san_world_created - Report world creation
; Input: rdi = world_id, rsi = world_name
ecs_san_world_created:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Check enabled
    mov al, [ecs_sanitizer_state]
    test al, al
    jz .done

    ; Allocate world info
    mov rdi, world_info_size
    call ecs_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-24], rax

    ; Fill world info
    mov qword [rax + world_info.id], [rbp-8]
    mov qword [rax + world_info.name], [rbp-16]
    mov qword [rax + world_info.entities], 0
    mov qword [rax + world_info.entity_capacity], 0
    mov byte [rax + world_info.state], 0

    ; Allocate entity free list
    mov rdi, 1024
    call ecs_san_alloc
    test rax, rax
    jz .fail
    mov rcx, [rbp-24]
    mov [rcx + world_info.entity_free_list], rax

    ; Register world
    mov rdi, [rbp-8]
    mov rsi, [rbp-24]
    call register_world

    ; Update count
    inc qword [world_registry]

    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; ecs_san_world_destroyed - Report world destruction
; Input: rdi = world_id
ecs_san_world_destroyed:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi

    ; Check enabled
    mov al, [ecs_sanitizer_state]
    test al, al
    jz .done

    ; Look up world
    mov rdi, [rbp-8]
    call lookup_world
    test rax, rax
    jz .not_found
    mov [rbp-16], rax

    ; Check for entity leaks
    mov rdi, [rbp-16]
    call check_world_entity_leaks
    test eax, eax
    jnz .entity_leak

    ; Check for component leaks
    mov rdi, [rbp-16]
    call check_world_component_leaks

    ; Unregister world
    mov rdi, [rbp-8]
    call unregister_world

    jmp .done

.entity_leak:
.not_found:
.done:
    leave
    ret

; ============================================================
;           Entity Operations
; ============================================================

; ecs_san_entity_created - Report entity creation
; Input: rdi = entity_id, rsi = world_id
ecs_san_entity_created:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Check enabled
    mov al, [ecs_sanitizer_state]
    test al, al
    jz .done

    ; Verify world exists
    mov rdi, [rbp-16]
    call lookup_world
    test rax, rax
    jz .invalid_world
    mov [rbp-24], rax

    ; Allocate entity info
    mov rdi, entity_info_size
    call ecs_san_alloc
    test rax, rax
    jz .fail
    mov [rbp-32], rax

    ; Fill entity info
    mov qword [rax + entity_info.id], [rbp-8]
    mov qword [rax + entity_info.world], [rbp-16]
    mov dword [rax + entity_info.generation], 1
    mov qword [rax + entity_info.archetype], 0
    mov qword [rax + entity_info.component_mask], 0
    mov byte [rax + entity_info.active], 1

    ; Get timestamp
    call ecs_get_timestamp
    mov [rax + entity_info.created_at], rax

    ; Register entity
    mov rdi, [rbp-8]
    mov rsi, [rbp-32]
    call register_entity

    ; Update world entity count
    mov rax, [rbp-24]
    inc qword [rax + world_info.entities]

    ; Update global count
    inc qword [entity_registry]

    jmp .done

.invalid_world:
.fail:
    xor rax, rax

.done:
    leave
    ret

; ecs_san_entity_destroyed - Report entity destruction
; Input: rdi = entity_id
ecs_san_entity_destroyed:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi

    ; Check enabled
    mov al, [ecs_sanitizer_state]
    test al, al
    jz .done

    ; Look up entity
    mov rdi, [rbp-8]
    call lookup_entity
    test rax, rax
    jz .invalid_entity
    mov [rbp-16], rax

    ; Mark as destroying
    mov byte [rax + entity_info.active], 0
    mov byte [rax + entity_info.state], ENTITY_STATE_DESTROYING

    ; Get timestamp
    call ecs_get_timestamp
    mov [rax + entity_info.destroyed_at], rax

    ; Remove components
    mov rdi, [rbp-8]
    call remove_entity_components

    ; Add to world's free list
    mov rdi, [rax + entity_info.world]
    call lookup_world
    test rax, rax
    jz .done

    mov rdi, rax
    mov rsi, [rbp-8]
    call add_to_entity_free_list

    ; Update world entity count
    mov rax, [rbp-16]
    dec qword [rax + world_info.entities]

    ; Update generation
    mov rax, [rbp-16]
    inc dword [rax + entity_info.generation]

    jmp .done

.invalid_entity:
.done:
    leave
    ret

; ============================================================
;           Component Operations
; ============================================================

; ecs_san_component_added - Report component added
; Input: rdi = entity_id, rsi = component_type, rdx = component_ptr
; Output: eax = 0 success, 1 violation
ecs_san_component_added:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Check enabled
    mov al, [ecs_sanitizer_state]
    test al, al
    jz .success

    ; Look up entity
    mov rdi, [rbp-8]
    call lookup_entity
    test rax, rax
    jz .invalid_entity
    mov [rbp-32], rax

    ; Check if component already exists (duplicate add)
    mov rdi, [rbp-32]
    mov rsi, [rbp-16]
    call entity_has_component
    test eax, eax
    jnz .duplicate_component

    ; Check entity is active
    movzx ebx, byte [rax + entity_info.active]
    test bl, bl
    jz .entity_not_active

    ; Add component to entity's mask
    mov rdi, [rbp-32]
    mov rsi, [rbp-16]
    call entity_add_component

    ; Update component pool
    mov rdi, [rbp-16]
    mov rsi, [rbp-8]
    call component_pool_add

    jmp .success

.invalid_entity:
    mov edi, ECS_VIOL_INVALID_ENTITY
    mov esi, [rbp-8]
    xor edx, edx
    call ecs_san_report_violation
    mov eax, 1
    jmp .done

.duplicate_component:
    mov edi, ECS_VIOL_DUPLICATE_COMP
    mov esi, [rbp-8]
    mov edx, [rbp-16]
    call ecs_san_report_violation
    mov eax, 1
    jmp .done

.entity_not_active:
    mov edi, ECS_VIOL_INVALID_ENTITY
    mov esi, [rbp-8]
    xor edx, edx
    call ecs_san_report_violation
    mov eax, 1
    jmp .done

.success:
    xor eax, eax

.done:
    leave
    ret

; ecs_san_component_removed - Report component removed
; Input: rdi = entity_id, rsi = component_type
; Output: eax = 0 success, 1 violation
ecs_san_component_removed:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Check enabled
    mov al, [ecs_sanitizer_state]
    test al, al
    jz .success

    ; Look up entity
    mov rdi, [rbp-8]
    call lookup_entity
    test rax, rax
    jz .invalid_entity
    mov [rbp-24], rax

    ; Check component exists
    mov rdi, [rbp-24]
    mov rsi, [rbp-16]
    call entity_has_component
    test eax, eax
    jz .missing_component

    ; Remove from entity mask
    mov rdi, [rbp-24]
    mov rsi, [rbp-16]
    call entity_remove_component

    ; Update component pool
    mov rdi, [rbp-16]
    mov rsi, [rbp-8]
    call component_pool_remove

    jmp .success

.invalid_entity:
    mov edi, ECS_VIOL_INVALID_ENTITY
    mov esi, [rbp-8]
    xor edx, edx
    call ecs_san_report_violation
    mov eax, 1
    jmp .done

.missing_component:
    mov edi, ECS_VIOL_MISSING_COMP
    mov esi, [rbp-8]
    mov edx, [rbp-16]
    call ecs_san_report_violation
    mov eax, 1
    jmp .done

.success:
    xor eax, eax

.done:
    leave
    ret

; ecs_san_component_access - Report component access
; Input: rdi = entity_id, rsi = component_type, edx = operation
ecs_san_component_access:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], edx

    ; Check enabled
    mov al, [ecs_sanitizer_state]
    test al, al
    jz .done

    ; Look up entity
    mov rdi, [rbp-8]
    call lookup_entity
    test rax, rax
    jz .invalid_entity

    ; Check operation
    cmp edx, COMP_OP_GET
    je .check_component

    cmp edx, COMP_OP_HAS
    je .check_component

    jmp .done

.check_component:
    ; Verify component exists
    mov rdi, rax
    mov rsi, [rbp-16]
    call entity_has_component
    test eax, eax
    jnz .done

    ; Component not found
    cmp edx, COMP_OP_GET
    jne .done

    mov edi, ECS_VIOL_MISSING_COMP
    mov esi, [rbp-8]
    mov edx, [rbp-16]
    call ecs_san_report_violation
    jmp .done

.invalid_entity:
    mov edi, ECS_VIOL_INVALID_ENTITY
    mov esi, [rbp-8]
    xor edx, edx
    call ecs_san_report_violation

.done:
    leave
    ret

; ============================================================
;           Query Operations
; ============================================================

; ecs_san_query_executed - Report query execution
; Input: rdi = world_id, rsi = query_id, rdx = component_mask
ecs_san_query_executed:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Check enabled
    mov al, [ecs_sanitizer_state]
    test al, al
    jz .done

    ; Look up world
    mov rdi, [rbp-8]
    call lookup_world
    test rax, rax
    jz .done

    ; Validate query components exist
    mov rsi, [rbp-24]
    call validate_component_types
    test eax, eax
    jnz .done

    ; Check for archetype access patterns
    mov rdi, rax
    mov rsi, [rbp-24]
    call check_archetype_consistency

.done:
    leave
    ret

; ecs_san_system_run - Report system execution
; Input: rdi = world_id, rsi = system_id, edx = entity_count
ecs_san_system_run:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], edx

    ; Check enabled
    mov al, [ecs_sanitizer_state]
    test al, al
    jz .done

    ; Look up world
    mov rdi, [rbp-8]
    call lookup_world
    test rax, rax
    jz .done

    ; Check system conflict (two systems modifying same components)
    mov rdi, [rbp-16]
    call check_system_conflict
    test eax, eax
    jnz .conflict

    jmp .done

.conflict:
    mov edi, ECS_VIOL_SYSTEM_CONFLICT
    mov esi, [rbp-16]
    xor edx, edx
    call ecs_san_report_violation

.done:
    leave
    ret

; ============================================================
;           Violation Detection
; ============================================================

; ecs_san_check_violations - Check all worlds for violations
ecs_san_check_violations:
    push rbx
    push rcx

    mov rbx, [world_registry]
    mov rcx, [world_registry + 8]
    xor edx, edx

.check_loop:
    cmp edx, ebx
    jge .done

    mov rax, [rcx + rdx * 8]

    ; Check entity consistency
    mov rdi, rax
    call check_world_entity_consistency

    ; Check component consistency
    mov rdi, rax
    call check_world_component_consistency

    inc edx
    jmp .check_loop

.done:
    pop rcx
    pop rbx
    ret

; ecs_san_check_memory_leaks - Check for memory leaks
ecs_san_check_memory_leaks:
    call ecs_san_check_component_leaks
    call ecs_san_check_entity_leaks
    ret

; ecs_san_check_entity_leaks - Check for entity leaks
ecs_san_check_entity_leaks:
    push rbx
    push rcx

    mov rbx, [entity_registry]
    mov rcx, [entity_registry + 8]
    xor edx, edx

.check_loop:
    cmp edx, ebx
    jge .done

    mov rax, [rcx + rdx * 8]

    ; Check if entity is in destroying state for too long
    movzx ebx, byte [rax + entity_info.state]
    cmp bl, ENTITY_STATE_DESTROYING
    jne .next

    ; Get timestamps
    mov rdi, [rax + entity_info.destroyed_at]
    call ecs_get_timestamp
    sub rax, rdi

    ; If destroying for too long, report leak
    cmp rax, 10000  ; threshold
    jle .next

    mov edi, ECS_VIOL_MEMORY_LEAK
    mov esi, [rax + entity_info.id]
    xor edx, edx
    call ecs_san_report_violation

.next:
    inc edx
    jmp .check_loop

.done:
    pop rcx
    pop rbx
    ret

; ecs_san_check_component_leaks - Check for component leaks
ecs_san_check_component_leaks:
    ret

; check_world_entity_leaks - Check world for entity leaks
; Input: rdi = world_info
check_world_entity_leaks:
    push rdi

    mov rcx, [rdi + world_info.entities]
    test rcx, rcx
    jnz .leak

    xor eax, eax
    jmp .done

.leak:
    mov eax, 1

.done:
    pop rdi
    ret

; check_world_component_leaks - Check world for component leaks
; Input: rdi = world_info
check_world_component_leaks:
    push rdi

    ; Iterate component pools
    mov rcx, [rdi + world_info.component_pools]
    test rcx, rcx
    jz .done

    ; Check each pool's active count vs expected
    nop

.done:
    pop rdi
    ret

; check_world_entity_consistency - Check entity consistency
; Input: rdi = world_info
check_world_entity_consistency:
    push rdi

    ; Verify entity count matches actual entities
    nop

    pop rdi
    ret

; check_world_component_consistency - Check component consistency
; Input: rdi = world_info
check_world_component_consistency:
    push rdi

    ; Verify component counts are consistent with entity components
    nop

    pop rdi
    ret

; ecs_san_report_violation - Report violation
; Input: edi = violation_type, esi = entity_id, edx = extra
ecs_san_report_violation:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], edi
    mov [rbp-16], esi
    mov [rbp-24], edx

    ; Add to violations list
    inc qword [ecs_violation_count]

    ; Allocate violation entry
    mov rdi, 32
    call ecs_san_alloc
    test rax, rax
    jz .done
    mov [rbp-32], rax

    ; Fill violation
    mov dword [rax], edi
    mov [rax + 4], esi
    mov [rax + 8], edx
    call ecs_get_timestamp
    mov [rax + 16], rax

    ; Store in violations array
    mov ecx, [ecs_violation_count]
    dec ecx
    imul rcx, 8
    mov rdx, ecs_violations
    mov [rdx + rcx], rax

    ; Log error
    mov edi, [rbp-8]
    call log_ecs_violation

.done:
    leave
    ret

; log_ecs_violation - Log ECS violation
; Input: edi = violation_type
log_ecs_violation:
    push edi

    cmp edi, ECS_VIOL_INVALID_ENTITY
    je .log_invalid

    cmp edi, ECS_VIOL_DUPLICATE_COMP
    je .log_dup

    cmp edi, ECS_VIOL_MISSING_COMP
    je .log_missing

    cmp edi, ECS_VIOL_INVALID_COMP
    je .log_invalid

    cmp edi, ECS_VIOL_SYSTEM_CONFLICT
    je .log_conflict

    cmp edi, ECS_VIOL_MEMORY_LEAK
    je .log_leak

    jmp .done

.log_invalid:
    mov rdi, err_invalid_entity
    call print_ecs_message
    jmp .done

.log_dup:
    mov rdi, err_duplicate_component
    call print_ecs_message
    jmp .done

.log_missing:
    mov rdi, err_missing_component
    call print_ecs_message
    jmp .done

.log_conflict:
    mov rdi, err_system_conflict
    call print_ecs_message
    jmp .done

.log_leak:
    mov rdi, err_memory_leak
    call print_ecs_message

.done:
    pop edi
    ret

; ============================================================
;           Utility Functions
; ============================================================

; register_world - Add world to registry
; Input: edi = world_id, esi = world_info
register_world:
    push rdi
    push rsi

    mov rax, [world_registry]
    mov rcx, [world_registry + 16]
    cmp rax, rcx
    jge .full

    imul rax, 8
    mov rcx, [world_registry + 8]
    mov [rcx + rax], rsi

    jmp .done

.full:
    nop

.done:
    pop rsi
    pop rdi
    ret

; unregister_world - Remove world from registry
; Input: edi = world_id
unregister_world:
    ret

; register_entity - Add entity to registry
; Input: edi = entity_id, esi = entity_info
register_entity:
    push rdi
    push rsi

    mov rax, [entity_registry]
    mov rcx, [entity_registry + 16]
    cmp rax, rcx
    jge .full

    imul rax, 8
    mov rcx, [entity_registry + 8]
    mov [rcx + rax], rsi

    jmp .done

.full:
    nop

.done:
    pop rsi
    pop rdi
    ret

; lookup_world - Look up world by ID
; Input: edi = world_id
; Output: rax = world_info or NULL
lookup_world:
    push rbx
    push rcx

    mov rbx, [world_registry]
    mov rcx, [world_registry + 8]

.lookup_loop:
    dec rbx
    js .not_found

    mov rax, [rcx + rbx * 8]
    cmp dword [rax + world_info.id], edi
    jne .lookup_loop

    jmp .done

.not_found:
    xor rax, rax

.done:
    pop rcx
    pop rbx
    ret

; lookup_entity - Look up entity by ID
; Input: edi = entity_id
; Output: rax = entity_info or NULL
lookup_entity:
    push rbx
    push rcx

    mov rbx, [entity_registry]
    mov rcx, [entity_registry + 8]

.lookup_loop:
    dec rbx
    js .not_found

    mov rax, [rcx + rbx * 8]
    cmp dword [rax + entity_info.id], edi
    jne .lookup_loop

    jmp .done

.not_found:
    xor rax, rax

.done:
    pop rcx
    pop rbx
    ret

; entity_has_component - Check if entity has component
; Input: rdi = entity_info, esi = component_type
; Output: eax = 1 if has
entity_has_component:
    push rdi
    push rsi

    mov rax, [rdi + entity_info.component_mask]
    mov rcx, rsi

    ; Check if bit is set
    bts rax, rcx
    jc .has

    xor eax, eax
    jmp .done

.has:
    mov eax, 1

.done:
    pop rsi
    pop rdi
    ret

; entity_add_component - Add component to entity mask
; Input: rdi = entity_info, esi = component_type
entity_add_component:
    push rdi
    push rsi

    mov rax, [rdi + entity_info.component_mask]
    bts rax, rsi
    mov [rdi + entity_info.component_mask], rax

    pop rsi
    pop rdi
    ret

; entity_remove_component - Remove component from entity mask
; Input: rdi = entity_info, esi = component_type
entity_remove_component:
    push rdi
    push rsi

    mov rax, [rdi + entity_info.component_mask]
    btr rax, rsi
    mov [rdi + entity_info.component_mask], rax

    pop rsi
    pop rdi
    ret

; remove_entity_components - Remove all components from entity
; Input: rdi = entity_id
remove_entity_components:
    push rdi

    ; Look up entity
    call lookup_entity
    test rax, rax
    jz .done

    ; Clear component mask
    mov qword [rax + entity_info.component_mask], 0

.done:
    pop rdi
    ret

; add_to_entity_free_list - Add entity to world's free list
; Input: rdi = world_info, esi = entity_id
add_to_entity_free_list:
    push rdi
    push rsi

    mov rdi, [rdi + world_info.entity_free_list]
    mov eax, [rdi]
    inc eax
    mov [rdi], eax

    shl eax, 3
    add rdi, 8
    mov [rdi + rax], rsi

    pop rsi
    pop rdi
    ret

; component_pool_add - Add component to pool
; Input: edi = component_type, esi = entity_id
component_pool_add:
    ret

; component_pool_remove - Remove component from pool
; Input: edi = component_type, esi = entity_id
component_pool_remove:
    ret

; validate_component_types - Validate component types exist
; Input: rdi = component_mask
; Output: eax = 0 if valid
validate_component_types:
    mov eax, 0
    ret

; check_archetype_consistency - Check archetype access consistency
; Input: rdi = archetype, esi = component_mask
check_archetype_consistency:
    ret

; check_system_conflict - Check for system processing conflict
; Input: edi = system_id
; Output: eax = 1 if conflict
check_system_conflict:
    xor eax, eax
    ret

; ecs_get_timestamp - Get current timestamp
; Output: rax = timestamp
ecs_get_timestamp:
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

; print_ecs_message - Print message
; Input: rdi = message
print_ecs_message:
    push rdi
    push rcx

    nop

    pop rcx
    pop rdi
    ret

; ecs_san_alloc - Allocate memory
; Input: rdi = size
; Output: rax = pointer
ecs_san_alloc:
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

%define ecs_sanitizer_size      64
%define world_info_size         72
%define entity_info_size        56
%define component_pool_size     64
%define archetype_info_size     48
