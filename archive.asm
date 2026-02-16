%include "iostr.inc"
%include "strings.inc"
%include "util.inc"
%include "ionum.inc"
%include "debug.inc"

; archive structture
; number of files 4 bytes
; then for each file we have
    ; path length 2 byte
    ; path
    ; original size 4 byte
    ; compressed size 4 bytes
    ; code table 1280 byte
    ; compressed data

; Windows API
extern __imp__FindFirstFileA@8
extern __imp__FindNextFileA@8
extern __imp__FindClose@4
extern __imp__CreateDirectoryA@8
extern __imp__GetFileAttributesA@4

%define FindFirstFileA [__imp__FindFirstFileA@8]
%define FindNextFileA [__imp__FindNextFileA@8]
%define FindClose [__imp__FindClose@4]
%define CreateDirectoryA [__imp__CreateDirectoryA@8]
%define GetFileAttributesA [__imp__GetFileAttributesA@4]

%define FILE_ATTRIBUTE_DIRECTORY 16
%define MAX_PATH 260

global archive_handle
global decompress_archive
global compress_auto

; comes from main.asm
extern arg_input
extern arg_output

; comes from fileio.asm
extern file_size
extern count_frequency_file
extern write_compressed_archive
extern decompress_file_data
extern build_decode_tree
extern compressed_size
extern frequency

; comes from huffman.asm
extern code_bits
extern code_lens
extern build_tree
extern generate_codes

section .bss
    archive_handle          resd    1
    file_count              resd    1
    current_file_path       resb    MAX_PATH
    path_length             resw    1
    archive_file_count      resd    1
    current_path_len        resw    1
    current_orig_size       resd    1
    current_comp_size       resd    1
    full_output_path        resb    MAX_PATH
    full_input_path         resb    MAX_PATH

section .data 
    search_pattern          db      "\*", 0
    backslash               db      "\", 0
    msg_comp                db      "Compressing: ", 0
    msg_count               db      "Counting files", 0
    msg_files               db      " files found", 0
    msg_decomp              db      "Decompressing: ", 0
    msg_file_count          db      " files in archive", 0
    msg_creating_dir        db      "Creating directory: ", 0

    %ifdef DEBUG
    dbg_freq                db      "  [1] count_frequency_file done", 0
    dbg_tree                db      "  [2] build_tree done", 0
    dbg_codes               db      "  [3] generate_codes done", 0
    dbg_size                db      "  [4] write size done", 0
    dbg_table               db      "  [5] write table done", 0
    dbg_data                db      "  [6] write data done", 0
    dbg_path_read           db      "  [1] path read", 0
    dbg_dir_created         db      "  [2] directories created", 0
    dbg_size_read           db      "  [3] size read: ", 0
    dbg_table_read          db      "  [4] code table read", 0
    dbg_tree_built          db      "  [5] decode tree built", 0
    dbg_decomp_done         db      "  [6] decompression done", 0
    %endif
    
section .text
; automatically decides if it should compress a directory
; or a single file
compress_auto:
    push    eax

    push    dword [arg_input]
    call    GetFileAttributesA

    cmp     eax, -1
    je      .error

    and     eax, FILE_ATTRIBUTE_DIRECTORY
    cmp     eax, 0
    je      .is_file

    ; is directory
    pop     eax
    call    compress_directory
    ret

    .is_file:
    pop     eax
    call    compress_file_single
    ret

    .error:
    pop     eax
    ret

; compresses a single file
; arg_input, arg_output
compress_file_single:
    push    eax
    push    ebx
    push    ecx

    ; open archive
    mov     eax, [arg_output]
    mov     ebx, 1
    call    fio_open
    mov     [archive_handle], eax

    ; write file count = 1
    mov     dword [file_count], 1
    mov     eax, [archive_handle]
    mov     ebx, file_count
    mov     ecx, 4
    call    fio_write

    ; compress single file
    mov     eax, [arg_input]
    call    compress_file

    ; close archive
    mov     eax, [archive_handle]
    call    fio_close

    pop     ecx
    pop     ebx
    pop     eax
    ret

; decompresses file file from arg_input
; arg_output not used because the decomped folder gets the original name
decompress_archive:
    push    eax
    push    ebx
    push    ecx
    push    edx
    push    esi
    push    edi

    ; open the input arhvice and store its handle
    mov     eax, [arg_input]
    mov     ebx, 0                      ; read mode
    call    fio_open
    mov     [archive_handle], eax

    ; read in archive_file_count
    mov     eax, [archive_handle]
    mov     ebx, archive_file_count
    mov     ecx, 4
    call    fio_read

    ; write out archive_file_count 
    mov     eax, [archive_file_count]
    call    WriteInt
    mov     esi, msg_file_count
    call    WriteLnStr

    mov     edi, 0                      ; EDI = counts how many files we processed so far

    .next_file:
    cmp     edi, [archive_file_count]   ; if we reached the file count = done
    jge     .done

    ; 1. read path length 2 bytes
    mov     eax, [archive_handle]
    mov     ebx, current_path_len
    mov     ecx, 2
    call    fio_read

    ; 2. read path
    movzx   ecx, word [current_path_len]
    mov     eax, [archive_handle]
    mov     ebx, current_file_path
    call    fio_read
    
    ; add null terminator
    movzx   eax, word [current_path_len]
    mov     byte [current_file_path + eax], 0

    ; write out filename
    mov     esi, msg_decomp
    call    WriteStr
    mov     esi, current_file_path
    call    WriteLnStr

    %ifdef DEBUG
    mov     esi, dbg_path_read
    call    WriteLnStr
    %endif

    ; 3. build full output path: arg_output + "\" + current_file_path
    push    edi
    mov     edi, full_output_path
    mov     byte [edi], 0
    mov     esi, [arg_output]
    call    StrCat
    mov     esi, backslash
    call    StrCat
    mov     esi, current_file_path
    call    StrCat
    pop     edi

    ; 4. create directories for full_output_path
    mov     esi, full_output_path
    call    create_directories_path

    %ifdef DEBUG
    mov     esi, dbg_dir_created
    call    WriteLnStr
    %endif

    ; 5. read original size 4 bytes
    mov     eax, [archive_handle]
    mov     ebx, current_orig_size
    mov     ecx, 4
    call    fio_read

    %ifdef DEBUG
    mov     esi, dbg_size_read
    call    WriteStr
    mov     eax, [current_orig_size]
    call    WriteInt
    call    NewLine
    %endif

    ; 6. read compressed size 4 bytes
    mov     eax, [archive_handle]
    mov     ebx, current_comp_size
    mov     ecx, 4
    call    fio_read

    %ifdef DEBUG
    mov     esi, dbg_size_read
    call    WriteStr
    mov     eax, [current_orig_size]
    call    WriteInt
    call    NewLine
    %endif

    ; 7. read code table
    mov     eax, [archive_handle]
    mov     ebx, code_lens
    mov     ecx, 256
    call    fio_read

    mov     eax, [archive_handle]
    mov     ebx, code_bits
    mov     ecx, 1024
    call    fio_read

    %ifdef DEBUG
    mov     esi, dbg_table_read
    call    WriteLnStr
    %endif

    ; 8. build decode tree
    call    build_decode_tree

    %ifdef DEBUG
    mov     esi, dbg_tree_built
    call    WriteLnStr
    %endif

    ; 9. decompress data
    mov     eax, full_output_path
    mov     ebx, [current_orig_size]
    mov     ecx, [current_comp_size]  
    call    decompress_file_data

    %ifdef DEBUG
    mov     esi, dbg_decomp_done
    call    WriteLnStr
    %endif

    inc     edi
    jmp     .next_file

    .done:
    ; close the archive
    mov     eax, [archive_handle]
    call    fio_close

    pop     edi
    pop     esi
    pop     edx
    pop     ecx
    pop     ebx
    pop     eax
    ret

; creates the directories based on current_file_path
create_directories_path:
    push    eax
    push    ebx
    push    ecx
    push    esi
    push    edi

    mov     edi, esi

    ; goes until slash, marks end of filename
    .find_slash:
    mov     al, [edi]
    cmp     al, 0
    je      .done                       ; end of path
    cmp     al, '\'
    je      .found_slash
    inc     edi
    jmp     .find_slash

    .found_slash:
    mov     byte [edi], 0               ; temporarly end string there
    
    ; create directory
    push    0                           ; lpSecurityAttributes = NULL
    push    esi                         ; lpPathName
    call    CreateDirectoryA
    
    ; recover the slash
    mov     byte [edi], '\'
    inc     edi
    jmp     .find_slash                 ; find next one

    .done:
    pop     edi
    pop     esi
    pop     ecx
    pop     ebx
    pop     eax
    ret

; arg_input = dir
; arg_output = archive
compress_directory:
    push    eax
    push    ebx
    push    esi

    mov     esi, msg_count
    call    WriteLnStr

    ; count how many files are int he directory
    mov     dword [file_count], 0
    mov     eax, [arg_input]
    mov     ebx, 0
    call    process_dir

    mov     eax, [file_count]
    call    WriteInt
    mov     esi, msg_files
    call    WriteLnStr

    ; open archive
    mov     eax, [arg_output]
    mov     ebx, 1
    call    fio_open
    mov     [archive_handle], eax

    ; write the number of files in the archive to disk
    mov     eax, [archive_handle]
    mov     ebx, file_count
    mov     ecx, 4
    call    fio_write

    ; compress files
    mov     eax, [arg_input]
    mov     ebx, 1              ; compress mode
    call    process_dir

    ; close archive
    mov     eax, [archive_handle]
    call    fio_close

    pop     esi
    pop     ebx
    pop     eax
    ret

; EAX = path
; EBX = 0 count, 1 compress
; based on my small test program dirtest.asm
process_dir:
    push    ebp
    mov     ebp, esp
    sub     esp, 852

    ; Local variables:
    ; [ebp - 4]   = find_handle (4 byte)
    ; [ebp - 324] = find_data (320 byte)
    ; [ebp - 584] = search_path (260 byte)
    ; [ebp - 844] = full_path (260 byte)
    ; [ebp - 848] = input path pointer (4 byte)
    ; [ebp - 852] = 0 - count, 1 compress
    
    push    ebx
    push    ecx
    push    edx
    push    esi
    push    edi

    mov     [ebp-848], eax              ; save the input path received in EAX
    mov     [ebp-852], ebx              ; save process mode

    lea     edi, [ebp-584]              ; EDI = address pointing to the search path
    mov     byte [edi], 0               
    mov     esi, eax
    call    StrCat
    mov     esi, search_pattern
    call    StrCat                      ; [EDI] = test"\"*

    lea     eax, [ebp-324]              ; EAX = pointing to find_data struct
    push    eax                         ; push 2. param
    lea     eax, [ebp-584]              ; EAX = search path
    push    eax                         ; push 1. param
    call    FindFirstFileA      

    cmp     eax, -1                     ; no file was found
    je      .done

    mov     [ebp-4], eax                ; save the handle of the found file

    .next:
    lea     esi, [ebp-324+44]           ; ESI = find_data.cFileName
    cmp     byte [esi], '.'
    jne     .not_dot                    ; if name is not '.'
    cmp     byte [esi+1], 0             ; if name is ONLY a '.' 
    je      .skip                       ; skip it (doesn't skip files like .vscode)
    cmp     byte [esi+1], '.'           
    jne     .not_dot                    ; if name is not '..'
    cmp     byte [esi+2], 0             ; if name is ONLY '..'
    je      .skip                       ; skip it

    .not_dot:
    lea     edi, [ebp-844]              ; EDI = full_path ponter
    mov     byte [edi], 0
    mov     esi, [ebp-848]              ; ESI = input path pointer
    call    StrCat                      ; full_path = test
    mov     esi, backslash              ; ESI = '"\"'
    call    StrCat                      ; full_path = test"\"
    lea     esi, [ebp-324+44]           ; ESI = cFileName
    call    StrCat                      ; full_path = test"\"cFileName

    mov     eax, [ebp-324]              ; EAX = find_data
    and     eax, FILE_ATTRIBUTE_DIRECTORY   ; 16 bit mask
    cmp     eax, 0                      ; if 0 then it's a file
    je      .file
                                        ; else it's a directory
    lea     eax, [ebp-844]              ; EAX = address of the directory
    mov     ebx, [ebp-852]              ; EBX = process mode
    call    process_dir                 ; recursive call to explore this directory
    jmp     .skip

    .file:
    mov     eax, [ebp-852]              ; EAX = process mode
    cmp     eax, 0
    je      .count_only

    ; compress file
    lea     eax, [ebp-844]
    call    compress_file
    jmp     .skip

    .count_only:
    inc     dword [file_count]

    .skip:                              ; find next file
    lea     eax, [ebp-324]              ; 2. param EAX = find_data
    push    eax
    push    dword [ebp-4]               ; 1. param handle
    call    FindNextFileA

    cmp     eax, 0                      ; if not 0 there are still files to process
    jne     .next

    push    dword [ebp-4]               ; close finding
    call    FindClose

    .done:
    pop     edi
    pop     esi
    pop     edx
    pop     ecx
    pop     ebx
    mov     esp, ebp
    pop     ebp
    ret

; EAX = file path
compress_file:
    push    eax
    push    ebx
    push    ecx
    push    edx
    push    esi
    push    edi

    ; save full path for file operations
    mov     edi, full_input_path
    mov     byte [edi], 0
    mov     esi, eax
    call    StrCat

    ; save relative path for archive (skip arg_input prefix)
    mov     edi, current_file_path
    mov     byte [edi], 0
    mov     esi, eax                    ; ESI = full path
    mov     ebx, [arg_input]            ; EBX = arg_input prefix to skip

    .skip_prefix:
    cmp     byte [ebx], 0               ; end of arg_input?
    je      .prefix_done
    inc     esi
    inc     ebx
    jmp     .skip_prefix

    .prefix_done:
    cmp     byte [esi], '\'             ; skip leading backslash
    jne     .no_leading_slash
    inc     esi

    .no_leading_slash:
    ; if ESI is empty (single file case), extract just filename from full path
    cmp     byte [esi], 0
    jne     .has_path
    
    ; find last backslash in original path (EAX)
    mov     esi, eax
    mov     ebx, eax                ; EBX = will point to filename

    .find_last_slash:
    cmp     byte [esi], 0
    je      .use_filename
    cmp     byte [esi], '\'
    jne     .not_slash_here
    lea     ebx, [esi+1]            ; EBX = char after backslash

    .not_slash_here:
    inc     esi
    jmp     .find_last_slash

    .use_filename:
    mov     esi, ebx                ; ESI = filename only

    .has_path:
    call    StrCat

    ; Compressing xxx file
    mov     esi, msg_comp
    call    WriteStr
    mov     esi, current_file_path
    call    WriteLnStr

    mov     esi, current_file_path
    call    StrLen                  ; EAX = length of path
    mov     [path_length], ax       ; save it

    ; write the path length to disk
    mov     eax, [archive_handle]
    mov     ebx, path_length
    mov     ecx, 2
    call    fio_write

    ; write current path to disk
    movzx   ecx, word [path_length]
    mov     eax, [archive_handle]
    mov     ebx, current_file_path
    call    fio_write

    ; compress file
    mov     eax, full_input_path
    call    count_frequency_file
    
    %ifdef DEBUG
    mov     esi, dbg_freq
    call    WriteLnStr
    %endif

    call    build_tree
    
    %ifdef DEBUG
    mov     esi, dbg_tree
    call    WriteLnStr
    %endif

    call    generate_codes

    ; calc compressed size
    mov     dword [compressed_size], 0
    mov     edi, 0
    .calc_size:
    cmp     edi, 256
    jge     .calc_done
    
    mov     eax, [frequency + edi * 4]      ; EAX = frequency
    movzx   ecx, byte [code_lens + edi]     ; ECX = code len
    imul    eax, ecx                        ; EAX = all bits
    add     [compressed_size], eax
    
    inc     edi
    jmp     .calc_size

    .calc_done:
    ; bit -> byte roundin down
    mov     eax, [compressed_size]
    add     eax, 7
    shr     eax, 3
    mov     [compressed_size], eax
    
    %ifdef DEBUG
    mov     esi, dbg_codes
    call    WriteLnStr
    %endif

    ; write original size to disk
    mov     eax, [archive_handle]
    mov     ebx, file_size
    mov     ecx, 4
    call    fio_write
    
    %ifdef DEBUG
    mov     esi, dbg_size
    call    WriteLnStr
    %endif

    ; write compressed size to disk
    mov     eax, [archive_handle]
    mov     ebx, compressed_size
    mov     ecx, 4
    call    fio_write

    ; write code table to disk
    mov     eax, [archive_handle]
    mov     ebx, code_lens
    mov     ecx, 256
    call    fio_write

    mov     eax, [archive_handle]
    mov     ebx, code_bits
    mov     ecx, 1024
    call    fio_write
    
    %ifdef DEBUG
    mov     esi, dbg_table
    call    WriteLnStr
    %endif

    ; write compressed data
    mov     eax, full_input_path
    call    write_compressed_archive
    
    %ifdef DEBUG
    mov     esi, dbg_data
    call    WriteLnStr
    %endif

    pop     edi
    pop     esi
    pop     edx
    pop     ecx
    pop     ebx
    pop     eax
    ret