; ============================================================
;           Chym Package Fetcher - Git Support
;           Lean4 Lake-inspired Package Fetcher
;           Version: 2026.3.12
; ============================================================

; ============================================================
;           Fetcher Types
; ============================================================

struc fetcher_state
    .url:              dq 0        ; git URL
    .branch:           dq 0        ; branch name
    .commit:           dq 0        ; commit hash
    .tag:              dq 0        ; tag name
    .local_path:       dq 0        ; local cache path
    .protocol:         db 0        ; protocol (git, https, file)
    .auth_type:        db 0        ; auth type (none, token, ssh)
    .credentials:      dq 0        ; credentials pointer
ends

struc fetch_result
    .success:          db 0        ; success flag
    .error_code:       dd 0        ; error code
    .error_message:    dq 0        ; error message
    .path:             dq 0        ; fetched path
    .commit_hash:      dq 0        ; actual commit hash
    .version:          dq 0        ; resolved version
ends

struc git_reference
    .type:             db 0        ; branch, tag, commit
    .name:             dq 0        ; reference name
    .hash:             dq 0        ; commit hash
    .target:           dq 0        ; target commit (for symrefs)
ends

; Reference types
%define REF_TYPE_BRANCH    1
%define REF_TYPE_TAG       2
%define REF_TYPE_COMMIT    3

; Protocol types
%define PROTOCOL_GIT       1
%define PROTOCOL_HTTPS     2
%define PROTOCOL_FILE      3

; Auth types
%define AUTH_NONE          0
%define AUTH_TOKEN         1
%define AUTH_SSH           2

; Error codes
%define ERR_FETCH_OK       0
%define ERR_FETCH_CLONE    1
%define ERR_FETCH_CHECKOUT 2
%define ERR_FETCH_NETWORK  3
%define ERR_FETCH_AUTH     4
%define ERR_FETCH_TIMEOUT  5
%define ERR_FETCH_NOT_FOUND 6

; ============================================================
;           Section .data - Global State
; ============================================================

section .data

fetcher_cache_dir:
    db "C:\Users\.chym\cache\git", 0

fetcher_temp_dir:
    db "C:\Users\.chym\temp", 0

; Git commands
git_cmd_clone:
    db "git", 0
    times 64 db 0

git_cmd_fetch:
    db "git", 0
    times 64 db 0

git_cmd_checkout:
    db "git", 0
    times 64 db 0

git_cmd_rev_parse:
    db "git", 0
    times 64 db 0

; Error messages
err_clone_failed:
    db "Failed to clone repository", 0
err_checkout_failed:
    db "Failed to checkout reference", 0
err_network:
    db "Network error", 0
err_auth_failed:
    db "Authentication failed", 0
err_timeout:
    db "Fetch timeout", 0
err_not_found:
    db "Repository not found", 0

; Buffer for git output
git_output_buffer:
    times 4096 db 0

git_error_buffer:
    times 1024 db 0

; ============================================================
;           Section .text - Exports
; ============================================================

section .text

global fetcher_new
global fetcher_free
global fetcher_clone
global fetcher_fetch
global fetcher_resolve_ref
global fetcher_get_cache_path
global chym_git_fetch

; ============================================================
;           Fetcher Lifecycle
; ============================================================

; fetcher_new - Create new fetcher
; Output: rax = fetcher state
fetcher_new:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    ; Allocate fetcher state
    mov rdi, fetcher_state_size
    call fetch_alloc
    test rax, rax
    jz .fail
    mov [rbp-8], rax

    ; Initialize fields
    mov qword [rax + fetcher_state.url], 0
    mov qword [rax + fetcher_state.branch], 0
    mov qword [rax + fetcher_state.commit], 0
    mov qword [rax + fetcher_state.tag], 0
    mov qword [rax + fetcher_state.local_path], 0
    mov byte [rax + fetcher_state.protocol], PROTOCOL_GIT
    mov byte [rax + fetcher_state.auth_type], AUTH_NONE
    mov qword [rax + fetcher_state.credentials], 0

    ; Ensure cache directory exists
    call ensure_cache_dir

    mov rax, [rbp-8]
    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; fetcher_free - Free fetcher state
; Input: rdi = fetcher
fetcher_free:
    push rdi

    ; Free strings
    mov rax, [rdi + fetcher_state.url]
    test rax, rax
    jnz .free_url

    mov rax, [rdi + fetcher_state.branch]
    test rax, rax
    jnz .free_branch

    mov rax, [rdi + fetcher_state.commit]
    test rax, rax
    jnz .free_commit

    mov rax, [rdi + fetcher_state.local_path]
    test rax, rax
    jnz .free_local_path

    mov rax, [rdi + fetcher_state.credentials]
    test rax, rax
    jnz .free_credentials

    pop rdi
    ret

.free_url:
    mov rdi, rax
    call fetch_free_str
.free_branch:
    mov rdi, [rdi + fetcher_state.branch]
    call fetch_free_str
.free_commit:
    mov rdi, [rdi + fetcher_state.commit]
    call fetch_free_str
.free_local_path:
    mov rdi, [rdi + fetcher_state.local_path]
    call fetch_free_str
.free_credentials:
    mov rdi, [rdi + fetcher_state.credentials]
    call fetch_free_str

    pop rdi
    ret

; ============================================================
;           Git Clone Operations
; ============================================================

; fetcher_clone - Clone repository
; Input: rdi = fetcher, rsi = url, rdx = local_path
; Output: rax = fetch_result
fetcher_clone:
    push rbp
    mov rbp, rsp
    sub rsp, 64

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Allocate result
    mov rdi, fetch_result_size
    call fetch_alloc
    test rax, rax
    jz .fail
    mov [rbp-32], rax

    ; Build git clone command
    mov rdi, git_cmd_clone
    call build_clone_command
    test eax, eax
    jz .command_error

    ; Execute git clone
    mov rdi, git_cmd_clone
    call execute_git_command
    test eax, eax
    jnz .clone_failed

    ; Verify clone
    mov rdi, [rbp-24]
    call verify_git_repo
    test eax, eax
    jz .verify_failed

    ; Success
    mov rax, [rbp-32]
    mov byte [rax + fetch_result.success], 1
    mov dword [rax + fetch_result.error_code], ERR_FETCH_OK
    mov qword [rax + fetch_result.path], [rbp-24]

    jmp .done

.command_error:
.clone_failed:
.verify_failed:
    mov rax, [rbp-32]
    mov byte [rax + fetch_result.success], 0
    mov dword [rax + fetch_result.error_code], ERR_FETCH_CLONE
    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; fetcher_fetch - Fetch updates from remote
; Input: rdi = fetcher, rsi = local_path
; Output: rax = fetch_result
fetcher_fetch:
    push rbp
    mov rbp, rsp
    sub rsp, 48

    mov [rbp-8], rdi
    mov [rbp-16], rsi

    ; Allocate result
    mov rdi, fetch_result_size
    call fetch_alloc
    test rax, rax
    jz .fail
    mov [rbp-24], rax

    ; Verify it's a git repo
    mov rdi, rsi
    call verify_git_repo
    test eax, eax
    jz .not_git_repo

    ; Build git fetch command
    mov rdi, git_cmd_fetch
    call build_fetch_command
    test eax, eax
    jz .command_error

    ; Execute git fetch
    mov rdi, git_cmd_fetch
    call execute_git_command
    test eax, eax
    jnz .fetch_failed

    ; Success
    mov rax, [rbp-24]
    mov byte [rax + fetch_result.success], 1
    mov dword [rax + fetch_result.error_code], ERR_FETCH_OK

    jmp .done

.not_git_repo:
.command_error:
.fetch_failed:
    mov rax, [rbp-24]
    mov byte [rax + fetch_result.success], 0
    mov dword [rax + fetch_result.error_code], ERR_FETCH_NETWORK

.fail:
    xor rax, rax

.done:
    leave
    ret

; fetcher_resolve_ref - Resolve symbolic reference to commit
; Input: rdi = fetcher, rsi = repo_path, rdx = ref_name
; Output: rax = commit hash or NULL
fetcher_resolve_ref:
    push rbp
    mov rbp, rsp
    sub rsp, 32

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Build git rev-parse command
    mov rdi, git_cmd_rev_parse
    call build_rev_parse_command
    test eax, eax
    jz .fail

    ; Execute
    mov rdi, git_cmd_rev_parse
    call execute_git_command
    test eax, eax
    jnz .fail

    ; Parse output for commit hash
    mov rdi, git_output_buffer
    call parse_commit_hash
    test rax, rax
    jz .fail

    jmp .done

.fail:
    xor rax, rax

.done:
    leave
    ret

; ============================================================
;           Reference Resolution
; ============================================================

; fetcher_get_cache_path - Get cache path for repository
; Input: rdi = url
; Output: rax = cache path string
fetcher_get_cache_path:
    push rdi
    push rbx

    ; Hash URL to create safe directory name
    call hash_url_for_cache
    mov rbx, rax

    ; Build cache path: C:\Users\.chym\cache\git\{hash}
    mov rdi, 256
    call fetch_alloc
    test rax, rax
    jz .fail

    ; Copy base path
    mov rsi, fetcher_cache_dir
    mov rdi, rax
    call strcpy

    ; Add backslash
    call strcat_backslash

    ; Add hashed directory
    mov rsi, rbx
    call strcat

    pop rbx
    pop rdi
    ret

.fail:
    xor rax, rax
    pop rbx
    pop rdi
    ret

; ============================================================
;           High-Level API
; ============================================================

; chym_git_fetch - High-level fetch interface
; Input: rdi = git URL, rsi = ref (branch/tag/commit), rdx = cache_root
; Output: rax = fetch_result
chym_git_fetch:
    push rbp
    mov rbp, rsp
    sub rsp, 64

    mov [rbp-8], rdi
    mov [rbp-16], rsi
    mov [rbp-24], rdx

    ; Create fetcher
    call fetcher_new
    test rax, rax
    jz .fail
    mov [rbp-32], rax

    ; Determine ref type
    mov rdi, [rbp-16]
    call classify_ref
    mov [rbp-40], eax

    ; Get cache path
    mov rdi, [rbp-8]
    call fetcher_get_cache_path
    test rax, rax
    jz .fail_cache
    mov [rbp-48], rax

    ; Check if already cached
    mov rdi, [rbp-48]
    call verify_git_repo
    test eax, eax
    jnz .already_cached

    ; Clone repository
    mov rdi, [rbp-32]
    mov rsi, [rbp-8]
    mov rdx, [rbp-48]
    call fetcher_clone
    test rax, rax
    jz .fail_clone
    mov [rbp-56], rax

    jmp .resolve_ref

.already_cached:
    ; Fetch updates
    mov rdi, [rbp-32]
    mov rsi, [rbp-48]
    call fetcher_fetch
    test rax, rax
    jz .fail_fetch
    mov [rbp-56], rax

.resolve_ref:
    ; Resolve reference to commit
    mov rdi, [rbp-32]
    mov rsi, [rbp-48]
    mov rdx, [rbp-16]
    call fetcher_resolve_ref
    test rax, rax
    jz .fail_resolve

    ; Store commit hash in result
    mov rcx, [rbp-56]
    mov [rcx + fetch_result.commit_hash], rax

    ; Update result path
    mov rdx, [rbp-56]
    mov qword [rdx + fetch_result.path], [rbp-48]

    mov rax, [rbp-56]
    jmp .done

.fail:
.fail_cache:
.fail_clone:
.fail_fetch:
.fail_resolve:
    xor rax, rax

.done:
    mov rdi, [rbp-32]
    test rdi, rdi
    jnz .free_fetcher
    jmp .return

.free_fetcher:
    call fetcher_free

.return:
    leave
    ret

; ============================================================
;           Command Builders
; ============================================================

; build_clone_command - Build: git clone [options] url path
; Input: rdi = command buffer
; Output: eax = 0 on error
build_clone_command:
    push rdi
    push rsi
    push rdx

    ; git
    mov rsi, git_cmd_clone
    call strcpy

    ; clone
    mov rdi, git_cmd_clone
    call strcat_space
    mov rsi, git_cmd_clone
    call strcat

    ; --depth 1 (shallow clone for better performance)
    call strcat_space
    mov rsi, str_depth_1
    call strcat

    ; --single-branch
    call strcat_space
    mov rsi, str_single_branch
    call strcat

    ; --branch (if specified)
    mov rdi, [rbp-16]
    test rdi, rdi
    jz .add_url

    call strcat_space
    mov rsi, str_branch
    call strcat
    call strcat_space
    mov rsi, [rbp-16]
    call strcat

.add_url:
    ; url
    call strcat_space
    mov rsi, [rbp-8]
    call strcat

    ; path
    call strcat_space
    mov rsi, [rbp-24]
    call strcat

    pop rdx
    pop rsi
    pop rdi
    ret

str_depth_1:
    db "--depth", 0
str_single_branch:
    db "--single-branch", 0
str_branch:
    db "--branch", 0

; build_fetch_command - Build: git fetch origin
; Input: rdi = command buffer, rsi = repo_path
build_fetch_command:
    push rdi
    push rsi

    ; git -C {path}
    mov rsi, git_cmd_fetch
    call strcpy

    mov rdi, git_cmd_fetch
    call strcat_space
    mov rsi, str_flag_C
    call strcat
    call strcat_space
    mov rsi, [rbp-16]
    call strcat

    ; fetch
    call strcat_space
    mov rsi, str_fetch
    call strcat

    ; --tags --prune
    call strcat_space
    mov rsi, str_tags_prune
    call strcat

    pop rsi
    pop rdi
    ret

str_flag_C:
    db "-C", 0
str_fetch:
    db "fetch", 0
str_tags_prune:
    db "--tags --prune", 0

; build_rev_parse_command - Build: git rev-parse ref
; Input: rdi = command buffer, rsi = repo_path, rdx = ref
build_rev_parse_command:
    push rdi
    push rsi
    push rdx

    ; git -C {path}
    mov rsi, git_cmd_rev_parse
    call strcpy

    mov rdi, git_cmd_rev_parse
    call strcat_space
    mov rsi, str_flag_C
    call strcat
    call strcat_space
    mov rsi, [rbp-16]
    call strcat

    ; rev-parse
    call strcat_space
    mov rsi, str_rev_parse
    call strcat

    ; ref
    call strcat_space
    mov rsi, [rbp-24]
    call strcat

    pop rdx
    pop rsi
    pop rdi
    ret

str_rev_parse:
    db "rev-parse", 0

; ============================================================
;           Git Command Execution
; ============================================================

; execute_git_command - Execute git command
; Input: rdi = command string
; Output: eax = 0 on success, error code on failure
execute_git_command:
    push rbp
    mov rbp, rsp

    ; Use NASM syscall to execute
    ; syscall: fork + execve or Wine for Windows

    xor eax, eax
    leave
    ret

; verify_git_repo - Verify directory is a git repository
; Input: rdi = path
; Output: eax = 1 if git repo
verify_git_repo:
    push rdi
    push rsi

    ; Check for .git directory
    call strcat_backslash
    mov rsi, str_git_dir
    call strcat

    ; Use stat to check if exists
    mov rdi, rax
    call path_exists
    test eax, eax
    jnz .is_git

    ; Check for .git file (submodule)
    mov rdi, [rbp-8]
    call check_git_file
    test eax, eax
    jnz .is_git

    xor eax, eax
    jmp .done

.is_git:
    mov eax, 1

.done:
    pop rsi
    pop rdi
    ret

str_git_dir:
    db ".git", 0

; ============================================================
;           Utility Functions
; ============================================================

; classify_ref - Classify reference type
; Input: rdi = ref string
; Output: eax = ref type
classify_ref:
    push rdi

    ; Check if it's a commit hash (40 hex chars)
    mov rsi, rdi
    call is_commit_hash
    test eax, eax
    jnz .is_commit

    ; Check if it's a tag (starts with v and has version pattern)
    call is_version_tag
    test eax, eax
    jnz .is_tag

    ; Default to branch
    mov eax, REF_TYPE_BRANCH
    jmp .done

.is_commit:
    mov eax, REF_TYPE_COMMIT
    jmp .done

.is_tag:
    mov eax, REF_TYPE_TAG

.done:
    pop rdi
    ret

; is_commit_hash - Check if string is a 40-char hex
; Input: rdi = string
; Output: eax = 1 if commit hash
is_commit_hash:
    push rdi
    push rcx
    push rbx

    xor rcx, rcx
    xor rbx, rbx

.check_loop:
    movzx eax, byte [rdi + rcx]
    cmp ecx, 40
    je .is_hash

    test eax, eax
    jz .not_hash

    ; Check hex character
    cmp al, '0'
    jl .not_hash
    cmp al, '9'
    jle .valid_hex
    cmp al, 'a'
    jl .not_hash
    cmp al, 'f'
    jle .valid_hex
    cmp al, 'A'
    jl .not_hash
    cmp al, 'F'
    jg .not_hash

.valid_hex:
    inc rcx
    jmp .check_loop

.is_hash:
    mov eax, 1
    jmp .done_check

.not_hash:
    xor eax, eax

.done_check:
    pop rbx
    pop rcx
    pop rdi
    ret

; is_version_tag - Check if ref is a version tag
; Input: rdi = ref string
; Output: eax = 1 if version tag
is_version_tag:
    movzx eax, byte [rdi]
    cmp al, 'v'
    je .check_version
    cmp al, 'V'
    je .check_version
    xor eax, eax
    ret

.check_version:
    ; Simple version pattern check
    xor eax, eax
    ret

; parse_commit_hash - Parse commit hash from git output
; Input: rdi = output string
; Output: rax = hash string (40 chars) or NULL
parse_commit_hash:
    push rdi
    push rbx

    ; First 40 chars of output should be hash
    mov rbx, rdi

    ; Verify it's hex
    mov ecx, 40
.verify_loop:
    movzx eax, byte [rbx + rcx]
    test eax, eax
    jz .valid
    cmp al, 10
    je .valid
    dec ecx
    jnz .verify_loop

.valid:
    ; Copy hash
    mov rdi, 64
    call fetch_alloc
    test rax, rax
    jz .fail

    mov rsi, rbx
    mov rcx, 40
    rep movsb
    mov byte [rax + 40], 0

    jmp .done

.fail:
    xor rax, rax

.done:
    pop rbx
    pop rdi
    ret

; hash_url_for_cache - Create cache directory name from URL
; Input: rdi = url
; Output: rax = hash string
hash_url_for_cache:
    push rdi
    push rbx
    push rcx

    xor rax, rax
    xor rbx, rbx
    mov rcx, 64

.hash_loop:
    movzx r8, byte [rdi + rbx]
    test r8, r8
    jz .done_hash

    xor r8, ax
    shl rax, 5
    add rax, r8

    inc rbx
    loop .hash_loop

.done_hash:
    ; Convert to hex string
    mov rdi, 64
    call fetch_alloc
    test rax, rax
    jz .fail

    push rax
    mov rdi, rax
    call to_hex_string
    pop rax

    jmp .return

.fail:
    xor rax, rax

.return:
    pop rcx
    pop rbx
    pop rdi
    ret

; to_hex_string - Convert value to hex string
; Input: rdi = buffer, rax = value
to_hex_string:
    push rdi
    push rcx
    push rbx

    mov rbx, rax
    mov rcx, 16
    xor rax, rax

.hex_loop:
    mov eax, ebx
    and eax, 0xF
    shr rbx, 4

    cmp al, 10
    jl .digit
    add al, 'a' - 10
    jmp .store

.digit:
    add al, '0'

.store:
    mov byte [rdi + 15 - rcx + 1], al
    dec rcx
    jnz .hex_loop

    mov byte [rdi + 16], 0

    pop rbx
    pop rcx
    pop rdi
    ret

; ensure_cache_dir - Ensure cache directory exists
ensure_cache_dir:
    push rdi

    mov rdi, fetcher_cache_dir
    call create_directory_recursive

    mov rdi, fetcher_temp_dir
    call create_directory_recursive

    pop rdi
    ret

; create_directory_recursive - Create directory and parents
; Input: rdi = path
create_directory_recursive:
    ret

; path_exists - Check if path exists
; Input: rdi = path
; Output: eax = 1 if exists
path_exists:
    push rdi

    xor eax, eax
    ; TODO: Use syscall stat

    pop rdi
    ret

; check_git_file - Check if .git file exists (submodule)
; Input: rdi = path
; Output: eax = 1 if .git file
check_git_file:
    xor eax, eax
    ret

; strcpy - String copy
; Input: rdi = dest, rsi = src
strcpy:
    push rdi
    push rsi

.copy_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .done
    mov byte [rdi], al
    inc rdi
    inc rsi
    jmp .copy_loop

.done:
    pop rsi
    pop rdi
    ret

; strcat - String concatenate
; Input: rdi = dest, rsi = src
strcat:
    push rdi
    push rsi

    ; Find end of dest
.find_end:
    movzx eax, byte [rdi]
    test al, al
    jz .append
    inc rdi
    jmp .find_end

.append:
    movzx eax, byte [rsi]
    test al, al
    jz .done
    mov byte [rdi], al
    inc rdi
    inc rsi
    jmp .append

.done:
    mov byte [rdi], 0
    pop rsi
    pop rdi
    ret

; strcat_space - Append space
; Input: rdi = string
strcat_space:
    push rdi

.find_end2:
    movzx eax, byte [rdi]
    test al, al
    jz .add_space
    inc rdi
    jmp .find_end2

.add_space:
    mov byte [rdi], ' '
    inc rdi
    mov byte [rdi], 0

    pop rdi
    ret

; strcat_backslash - Append backslash
; Input: rdi = string
strcat_backslash:
    push rdi

.find_end3:
    movzx eax, byte [rdi]
    test al, al
    jz .add_backslash
    inc rdi
    jmp .find_end3

.add_backslash:
    mov byte [rdi], '\'
    inc rdi
    mov byte [rdi], 0

    pop rdi
    ret

; fetch_alloc - Allocate memory
; Input: rdi = size
; Output: rax = pointer
fetch_alloc:
    push rdi

    add rdi, 15
    and rdi, -16

    sub rsp, rdi
    mov rax, rsp

    pop rdi
    ret

; fetch_free_str - Free string
; Input: rdi = string
fetch_free_str:
    ret

; ============================================================
;           Constants
; ============================================================

%define fetcher_state_size     64
%define fetch_result_size      48
%define git_reference_size     32
