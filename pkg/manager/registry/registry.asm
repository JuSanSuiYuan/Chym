; ============================================================
;           Chym Package Registry
;           Lean4 Lake-inspired Package Registry
;           Version: 2026.3.12
; ============================================================

; ============================================================
;           Registry Types
; ============================================================

struc registry_entry
    .name:              dq 0        ; package name
    .latest_version:    dq 0        ; latest version
    .versions:          dq 0        ; version list
    .versions_count:    dd 0        ; version count
    .downloads:        dq 0        ; download count
    .description:      dq 0        ; description
    .homepage:         dq 0        ; homepage URL
    .repository:       dq 0        ; repository URL
    .license:          dq 0        ; license
    .maintainers:      dq 0        ; maintainer list
    .keywords:         dq 0        ; keyword list
    .category:          dq 0        ; category
    .verified:         db 0        ; verified package
    .deprecated:       db 0        ; deprecated flag
    .hidden:           db 0        ; hidden flag
ends

struc version_info
    .version:           dq 0        ; version string
    .commit:            dq 0        ; commit hash
    .date:              dq 0        ; release date
    .downloads:         dq 0        ; download count
    .chksum:            dq 0        ; checksum
    .size:              dq 0        ; size in bytes
    .requires:          dq 0        ; requirements array
    .requires_count:    dd 0        ; requirements count
    .assets:            dq 0        ; download assets
    .assets_count:     dd 0        ; assets count
    .compatibility:    dq 0        ; compatibility info
ends

struc registry_state
    .db_path:           dq 0        ; registry database path
    .cache_path:        dq 0        ; cache directory
    .index:             dq 0        ; package index
    .index_count:       dd 0        ; index count
    .index_capacity:   dd 0        ; index capacity
    .search_index:      dq 0        ; search index
    .network_enabled:   db 0        ; network access enabled
    .offline_mode:      db 0        ; offline mode
ends

; Registry operations
%define REG_OP_LOOKUP      1
%define REG_OP_SEARCH      2
%define REG_OP_PUBLISH     3
%define REG_OP_YANK        4
%define REG_OP_DEprecATE   5

; ============================================================
;           Section .data - Global State
; ============================================================

section .data

registry_base_path:
    db "C:\Users\.chym\registry", 0

registry_index_path:
    db "C:\Users\.chym\registry\index", 0

registry_cache_path:
    db "C:\Users\.chym\registry\cache", 0

registry_db_file:
    db "packages.db", 0

; Error messages
err_package_not_found:
    db "Package not found in registry", 0
err_version_not_found:
    db "Version not found", 0
err_already_exists:
    db "Package already exists", 0
err_permission_denied:
    db "Permission denied", 0
err_invalid_name:
    db "Invalid package name", 0
err_network_required:
    db "Network required for this operation", 0

; Registry state
registry_state_data:
    dq 0                        ; db_path
    dq 0                        ; cache_path
    dq 0                        ; index
    dd 0                        ; index_count
    dd 0                        ; index_capacity
    dq 0                        ; search_index
    db 1                        ; network_enabled
    db 0                        ; offline_mode

; Search index buffer
search_index_buffer:
    times 8192 db 0

; Package index buffer
package_index_buffer:
    times 16384 db 0

; ============================================================
;           Section .text - Exports
; ============================================================

section .text

global registry_new
global registry_free
global registry_lookup
global registry_search
global registry_publish
global registry_yank
global registry_deprecate
global registry_get_latest
global registry_get_versions
global registry_add_package
global registry_remove_package
global chym_registry_init

; ============================================================
;           Registry Lifecycle
; ============================================================

; registry_new - Create new registry
; Output: rax = registry state
registry_new:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Allocate registry state
    mov rdi, registry_state_size
    call registry_alloc
    test rax, rax
    jz .fail
    mov [rbp-8], rax

    ; Initialize paths
    mov qword [rax + registry_state.db_path], 0
    mov qword [rax + registry_state.cache_path], 0
    mov qword [rax + registry_state.index], 0
    mov dword [rax + registry_state.index_count], 0
    mov dword [rax + registry_state.index_capacity], 256
    mov qword [rax + registry_state.search_index], 0
    mov byte [rax + registry_state.network_enabled], 1
    mov byte [rax + registry_state.offline_mode], 0

    ; Initialize index
    mov rdi, 256
    call registry_alloc
    test rax, rax
    jz .fail
    mov rcx, [rbp-8]
    mov [rcx + registry_state.index], rax

    ; Ensure directories exist
    call registry_ensure_dirs

    ; Load existing index
    mov rdi, [rbp-8]
    call registry_load_index

    mov rax, [rbp-8]
    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; registry_free - Free registry state
; Input: rdi = registry
registry_free:
    push rdi

    ; Save index
    mov rdi, [rdi + registry_state.index]
    call registry_save_index

    ; Free index
    mov rdi, [rdi + registry_state.index]
    test rdi, rdi
    jnz .free_index

    ; Free search index
    mov rdi, [rdi + registry_state.search_index]
    test rdi, rdi
    jnz .free_search

    pop rdi
    ret

.free_index:
    mov rdi, [rdi + registry_state.index]
    call registry_free_idx
    jmp .continue

.continue:
.free_search:
    mov rdi, [rdi + registry_state.search_index]
    call registry_free_search

    pop rdi
    ret

; ============================================================
;           Package Operations
; ============================================================

; registry_lookup - Look up package by name
; Input: rdi = registry, rsi = package name
; Output: rax = registry_entry or NULL
registry_lookup:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Search index for package
    mov rdi, [rdi + registry_state.index]
    mov rsi, [rbp-16]
    call index_find_package
    test rax, rax
    jz .not_found

    jmp .done

.not_found:
    xor rax, rax

.done:
    leave
    ret

; registry_search - Search packages by query
; Input: rdi = registry, rsi = query string, edx = limit
; Output: rax = result array
registry_search:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Allocate result array
    mov rdi, 4096
    call registry_alloc
    test rax, rax
    jz .fail
    mov [rbp-32], rax

    ; Build search index if not exists
    mov rdi, [rbp-8]
    call ensure_search_index
    test eax, eax
    jz .fail

    ; Execute search
    mov rdi, [rdi + registry_state.search_index]
    mov rsi, [rbp-16]
    mov edx, [rbp-24]
    call execute_search
    test rax, rax
    jz .no_results

    jmp .done

.no_results:
.fail:
    xor rax, rax

.done:
    leave
    ret

; registry_publish - Publish new package version
; Input: rdi = registry, rsi = package name, rdx = version_info
; Output: eax = 0 on success
registry_publish:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Validate package name
    mov rdi, [rbp-16]
    call validate_package_name
    test eax, eax
    jz .invalid_name

    ; Check if package exists
    mov rdi, [rbp-8]
    mov rsi, [rbp-16]
    call registry_lookup
    test rax, rax
    jnz .already_exists

    ; Add new package
    mov rdi, [rbp-8]
    mov rsi, [rbp-16]
    mov rdx, [rbp-24]
    call registry_add_package
    test eax, eax
    jnz .success

    jmp .fail

.already_exists:
    ; Add version to existing package
    mov rdi, rax
    mov rsi, [rbp-24]
    call add_version_to_package
    test eax, eax
    jnz .success

    jmp .fail

.invalid_name:
.success:
    xor eax, eax
    jmp .done

.fail:
    mov eax, 1

.done:
    leave
    ret

; registry_yank - Yank (remove) package version
; Input: rdi = registry, rsi = package name, rdx = version
; Output: eax = 0 on success
registry_yank:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Look up package
    mov rdi, [rdi]
    mov rsi, [rbp-16]
    call registry_lookup
    test rax, rax
    jz .not_found

    ; Remove version
    mov rdi, rax
    mov rsi, [rbp-24]
    call remove_version
    test eax, eax
    jnz .success

    jmp .fail

.not_found:
.success:
.fail:
    leave
    ret

; registry_deprecate - Deprecate package
; Input: rdi = registry, rsi = package name, rdx = reason
; Output: eax = 0 on success
registry_deprecate:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Look up package
    mov rdi, [rdi]
    mov rsi, [rbp-16]
    call registry_lookup
    test rax, rax
    jz .not_found

    ; Mark as deprecated
    mov byte [rax + registry_entry.deprecated], 1

    ; Store deprecation reason
    mov rdi, [rbp-24]
    mov [rax + registry_entry.description], rdi

    xor eax, eax
    jmp .done

.not_found:
    mov eax, 1

.done:
    leave
    ret

; ============================================================
;           Version Queries
; ============================================================

; registry_get_latest - Get latest version of package
; Input: rdi = registry, rsi = package name
; Output: rax = version_info or NULL
registry_get_latest:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Look up package
    mov rdi, [rbp-8]
    mov rsi, [rbp-16]
    call registry_lookup
    test rax, rax
    jz .not_found

    ; Get latest version
    mov rax, [rax + registry_entry.latest_version]

    jmp .done

.not_found:
    xor rax, rax

.done:
    leave
    ret

; registry_get_versions - Get all versions of package
; Input: rdi = registry, rsi = package name
; Output: rax = version array
registry_get_versions:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Look up package
    mov rdi, [rbp-8]
    mov rsi, [rbp-16]
    call registry_lookup
    test rax, rax
    jz .not_found

    ; Return versions array
    mov rax, [rax + registry_entry.versions]

    jmp .done

.not_found:
    xor rax, rax

.done:
    leave
    ret

; ============================================================
;           Package Management
; ============================================================

; registry_add_package - Add new package
; Input: rdi = registry, rsi = name, rdx = initial version
; Output: eax = 0 on success
registry_add_package:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Allocate registry entry
    mov rdi, registry_entry_size
    call registry_alloc
    test rax, rax
    jz .fail
    mov [rbp-32], rax

    ; Initialize entry
    mov qword [rax + registry_entry.name], [rbp-16]
    mov qword [rax + registry_entry.latest_version], [rbp-24]
    mov qword [rax + registry_entry.versions], 0
    mov dword [rax + registry_entry.versions_count], 0
    mov qword [rax + registry_entry.downloads], 0
    mov qword [rax + registry_entry.description], 0
    mov byte [rax + registry_entry.verified], 0
    mov byte [rax + registry_entry.deprecated], 0
    mov byte [rax + registry_entry.hidden], 0

    ; Allocate version array
    mov rdi, 256
    call registry_alloc
    test rax, rax
    jz .fail
    mov rcx, [rbp-32]
    mov [rcx + registry_entry.versions], rax

    ; Add first version
    mov rdi, [rbp-32]
    mov rsi, [rbp-24]
    call add_version_to_package
    test eax, eax
    jz .fail

    ; Add to index
    mov rdi, [rbp-8]
    mov rsi, [rbp-32]
    call index_add_package
    test eax, eax
    jnz .success

.fail:
    mov eax, 1
    jmp .done

.success:
    xor eax, eax

.done:
    leave
    ret

; registry_remove_package - Remove package
; Input: rdi = registry, rsi = name
; Output: eax = 0 on success
registry_remove_package:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Remove from index
    mov rdi, [rdi + registry_state.index]
    mov rsi, [rbp-16]
    call index_remove_package
    test eax, eax
    jnz .success

    xor eax, eax
    jmp .done

.success:
    mov eax, 1

.done:
    leave
    ret

; add_version_to_package - Add version to package entry
; Input: rdi = registry_entry, rsi = version_info
; Output: eax = 0 on success
add_version_to_package:
    push rdi
    push rsi

    mov eax, [rdi + registry_entry.versions_count]
    inc eax
    mov [rdi + registry_entry.versions_count], eax

    ; Add to versions array
    mov rcx, [rdi + registry_entry.versions]
    mov [rcx + rax * 8], rsi

    ; Update latest if newer
    mov rdx, [rsi + version_info.version]
    mov rcx, [rdi + registry_entry.latest_version]
    test rcx, rcx
    jz .set_latest

    ; Compare versions
    mov rdi, rdx
    mov rsi, rcx
    call version_compare
    test eax, eax
    jle .done

.set_latest:
    mov [rdi + registry_entry.latest_version], rdx

.done:
    pop rsi
    pop rdi
    xor eax, eax
    ret

; remove_version - Remove version from package
; Input: rdi = registry_entry, rsi = version string
; Output: eax = 0 on success
remove_version:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    xor ebx, ebx
    mov ecx, [rdi + registry_entry.versions_count]

.find_loop:
    cmp ebx, ecx
    jge .not_found

    mov rax, [rdi + registry_entry.versions]
    mov rax, [rax + rbx * 8]
    mov rdi, [rax + version_info.version]
    mov rsi, [rbp-16]
    call version_equal
    test eax, eax
    jnz .found

    inc ebx
    jmp .find_loop

.found:
    ; Remove from array
    mov rdi, [rbp-8]
    mov rcx, [rdi + registry_entry.versions_count]
    dec ecx
    mov [rdi + registry_entry.versions_count], ecx

    ; Update latest if needed
    cmp ebx, ecx
    jge .done
    call update_latest_version

    xor eax, eax
    jmp .done

.not_found:
    mov eax, 1

.done:
    leave
    ret

; update_latest_version - Update latest version after removal
; Input: rdi = registry_entry
update_latest_version:
    push rdi

    mov eax, [rdi + registry_entry.versions_count]
    test eax, eax
    jz .clear_latest

    ; Find highest version
    mov rcx, [rdi + registry_entry.versions]
    mov qword [rdi + registry_entry.latest_version], 0

    xor ebx, ebx
.find_highest:
    cmp ebx, eax
    jge .done

    mov rdx, [rcx + rbx * 8]
    mov rsi, [rdi + registry_entry.latest_version]
    test rsi, rsi
    jz .set_first

    mov rdi, [rdx + version_info.version]
    call version_compare
    test eax, eax
    jle .next

.set_first:
    mov rdi, [rdx + version_info.version]
    mov [rdi + registry_entry.latest_version], rdi

.next:
    inc ebx
    jmp .find_highest

.clear_latest:
    mov qword [rdi + registry_entry.latest_version], 0

.done:
    pop rdi
    ret

; ============================================================
;           Search Index
; ============================================================

; ensure_search_index - Build search index if needed
; Input: rdi = registry
; Output: eax = 0 on error
ensure_search_index:
    push rdi

    mov rax, [rdi + registry_state.search_index]
    test rax, rax
    jnz .done

    ; Build search index
    mov rdi, search_index_buffer
    call build_search_index
    test rax, rax
    jz .fail

    mov [rdi + registry_state.search_index], rax

.done:
    mov eax, 1
    jmp .return

.fail:
    xor eax, eax

.return:
    pop rdi
    ret

; build_search_index - Build inverted search index
; Input: rdi = buffer
; Output: rax = search index
build_search_index:
    ; Build inverted index for fast search
    ; Format: word -> [package_ids]
    ret

; execute_search - Execute search query
; Input: rdi = search_index, rsi = query, edx = limit
; Output: rax = result array
execute_search:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], edx

    ; Tokenize query
    mov rdi, [rbp-16]
    call tokenize_query
    test rax, rax
    jz .no_results
    mov [rbp-32], rax

    ; Search each token
    mov rdi, [rbp-8]
    mov rsi, [rbp-32]
    call search_tokens
    test rax, rax
    jz .no_results

    jmp .done

.no_results:
    xor rax, rax

.done:
    leave
    ret

; tokenize_query - Split query into tokens
; Input: rdi = query string
; Output: rax = token array
tokenize_query:
    push rdi
    push rbx

    mov rbx, rax
    xor eax, eax

    pop rbx
    pop rdi
    ret

; search_tokens - Search for all tokens
; Input: rdi = search_index, rsi = token_array
; Output: rax = matching package ids
search_tokens:
    ret

; ============================================================
;           Index Operations
; ============================================================

; index_find_package - Find package in index
; Input: rdi = index, rsi = name
; Output: rax = registry_entry or NULL
index_find_package:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    xor ebx, ebx
    mov ecx, [rdi]

.find_loop:
    cmp ebx, [rdi]
    jge .not_found

    mov rax, [rdi + 8 + rbx * 8]
    mov rdi, [rax + registry_entry.name]
    mov rsi, [rbp-16]
    call strings_equal
    test eax, eax
    jnz .found

    inc ebx
    mov rdi, [rbp-8]
    jmp .find_loop

.found:
    mov rax, [rdi + 8 + rbx * 8]
    jmp .done

.not_found:
    xor rax, rax

.done:
    leave
    ret

; index_add_package - Add package to index
; Input: rdi = index, rsi = registry_entry
; Output: eax = 0 on success
index_add_package:
    mov eax, [rdi + 4]
    inc eax
    mov [rdi + 4], eax

    shl eax, 3
    add rax, 8
    mov [rdi + rax], rsi

    xor eax, eax
    ret

; index_remove_package - Remove package from index
; Input: rdi = index, rsi = name
; Output: eax = 0 on success
index_remove_package:
    push rbp
    mov rbp, rsp

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Find package
    mov rdi, [rbp-8]
    mov rsi, [rbp-16]
    call index_find_package
    test rax, rax
    jz .not_found

    ; Mark as hidden instead of removing
    mov byte [rax + registry_entry.hidden], 1

    xor eax, eax
    jmp .done

.not_found:
    mov eax, 1

.done:
    leave
    ret

; ============================================================
;           Persistence
; ============================================================

; registry_load_index - Load index from disk
; Input: rdi = registry
; Output: eax = 0 on success
registry_load_index:
    push rdi

    ; Open index file
    mov rdi, registry_index_path
    call open_file_read
    test rax, rax
    jz .no_file

    ; Read and parse
    mov rdi, rax
    call read_index_file
    call close_file

    pop rdi
    xor eax, eax
    ret

.no_file:
    ; Index doesn't exist yet, will be created on first publish
    pop rdi
    xor eax, eax
    ret

; registry_save_index - Save index to disk
; Input: rdi = index
; Output: eax = 0 on success
registry_save_index:
    push rdi

    ; Open index file for writing
    mov rdi, registry_index_path
    call open_file_write
    test rax, rax
    jz .fail

    ; Serialize index
    mov rdi, rax
    call serialize_index
    call close_file

    pop rdi
    xor eax, eax
    ret

.fail:
    pop rdi
    mov eax, 1
    ret

; read_index_file - Parse index file
; Input: rdi = file handle
read_index_file:
    ret

; serialize_index - Serialize index to file
; Input: rdi = file handle
serialize_index:
    ret

; ============================================================
;           Validation
; ============================================================

; validate_package_name - Validate package name format
; Input: rdi = name
; Output: eax = 1 if valid
validate_package_name:
    push rdi
    push rbx

    xor ebx, ebx

.check_loop:
    movzx eax, byte [rdi + rbx]
    test al, al
    jz .valid

    ; Allow lowercase letters, numbers, hyphens, underscores
    cmp al, 'a'
    jl .invalid
    cmp al, 'z'
    jle .next

    cmp al, '0'
    jl .invalid
    cmp al, '9'
    jle .next

    cmp al, '-'
    je .next
    cmp al, '_'
    je .next

    jmp .invalid

.next:
    inc ebx
    jmp .check_loop

.valid:
    mov eax, 1
    jmp .done

.invalid:
    xor eax, eax

.done:
    pop rbx
    pop rdi
    ret

; ============================================================
;           Version Comparison
; ============================================================

; version_compare - Compare two versions
; Input: rdi = version1, rsi = version2
; Output: eax = -1/0/1
version_compare:
    call strcmp_version
    ret

; version_equal - Check if versions are equal
; Input: rdi = version1, rsi = version2
; Output: eax = 1 if equal
version_equal:
    call strcmp_version
    test eax, eax
    setz al
    movzx eax, al
    ret

; strcmp_version - Compare version strings
; Input: rdi = v1, rsi = v2
; Output: eax = -1/0/1
strcmp_version:
    push rdi
    push rsi

.loop:
    movzx eax, byte [rdi]
    movzx edx, byte [rsi]

    ; Skip non-digit
.check_digit1:
    cmp al, '0'
    jl .next_char
    cmp al, '9'
    jg .next_char

.check_digit2:
    cmp dl, '0'
    jl .next_char
    cmp dl, '9'
    jg .next_char

    ; Both digits - compare numerically
    sub eax, '0'
    sub edx, '0'
    cmp eax, edx
    jl .less
    jg .greater

    inc rdi
    inc rsi
    jmp .loop

.next_char:
    ; Skip non-digit chars
    test al, al
    jz .check_v2
    inc rdi
    jmp .check_digit1

.check_v2:
    test dl, dl
    jz .equal
    inc rsi
    jmp .check_digit2

.less:
    xor eax, eax
    dec eax
    jmp .done

.greater:
    mov eax, 1
    jmp .done

.equal:
    xor eax, eax

.done:
    pop rsi
    pop rdi
    ret

; ============================================================
;           Utility Functions
; ============================================================

; registry_ensure_dirs - Ensure registry directories exist
registry_ensure_dirs:
    push rdi

    mov rdi, registry_base_path
    call create_dir_recursive

    mov rdi, registry_index_path
    call create_dir_recursive

    mov rdi, registry_cache_path
    call create_dir_recursive

    pop rdi
    ret

; create_dir_recursive - Create directory recursively
; Input: rdi = path
create_dir_recursive:
    ret

; open_file_read - Open file for reading
; Input: rdi = path
; Output: rax = file handle
open_file_read:
    xor eax, eax
    ret

; open_file_write - Open file for writing
; Input: rdi = path
; Output: rax = file handle
open_file_write:
    xor eax, eax
    ret

; close_file - Close file
; Input: rdi = file handle
close_file:
    ret

; read_file - Read from file
; Input: rdi = handle, rsi = buffer, edx = count
; Output: rax = bytes read
read_file:
    xor eax, eax
    ret

; write_file - Write to file
; Input: rdi = handle, rsi = buffer, edx = count
; Output: rax = bytes written
write_file:
    xor eax, eax
    ret

; strings_equal - Check if strings are equal
; Input: rdi = s1, rsi = s2
; Output: eax = 1 if equal
strings_equal:
    push rdi
    push rsi

.loop:
    movzx eax, byte [rdi]
    movzx edx, byte [rsi]

    cmp al, dl
    jne .not_equal

    test al, al
    jz .equal

    inc rdi
    inc rsi
    jmp .loop

.equal:
    mov eax, 1
    jmp .done

.not_equal:
    xor eax, eax

.done:
    pop rsi
    pop rdi
    ret

; registry_alloc - Allocate memory
; Input: rdi = size
; Output: rax = pointer
registry_alloc:
    push rdi

    add rdi, 15
    and rdi, -16

    sub rsp, rdi
    mov rax, rsp

    pop rdi
    ret

; registry_free_idx - Free index
; Input: rdi = index
registry_free_idx:
    ret

; registry_free_search - Free search index
; Input: rdi = search_index
registry_free_search:
    ret

; ============================================================
;           High-Level API
; ============================================================

; chym_registry_init - Initialize global registry
; Output: rax = registry
chym_registry_init:
    call registry_new
    ret

; ============================================================
;           Constants
; ============================================================

%define registry_state_size     64
%define registry_entry_size     96
%define version_info_size        72

%define MAX_PACKAGE_NAME         128
%define MAX_VERSION_STRING       64
