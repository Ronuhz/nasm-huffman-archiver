; THIS CODE IS NOT PART OF THE COMPRESSION/DECOMPRESSION PROGRAM. 
; IT WAS ONLY USED TO UNTERSTAND THE USAGE OF THE WINDOWS APIS

%include "util.inc"
%include "iostr.inc"
%include "ionum.inc"
%include "strings.inc"

; Windows API direct import
extern __imp__FindFirstFileA@8
extern __imp__FindNextFileA@8
extern __imp__FindClose@4

%define FindFirstFileA [__imp__FindFirstFileA@8]
%define FindNextFileA [__imp__FindNextFileA@8]
%define FindClose [__imp__FindClose@4]

%define FILE_ATTRIBUTE_DIRECTORY 16
%define MAX_PATH 260

global main

section .bss
    start_path          resb MAX_PATH

section .data
    search_pattern  db "\*", 0
    backslash       db "\", 0
    msg_dir         db "[DIR]  ", 0
    msg_file        db "[FILE] ", 0
    msg_done        db "Done!", 0
    default_path    db "test", 0

section .text
main:
    ; start_path = default_path
    mov     edi, start_path
    mov     byte [edi], 0
    mov     esi, default_path
    call    StrCat

    ; push fn param to the stack
    mov     eax, start_path
    call    list_directory

    ; done listing file structure
    mov     esi, msg_done
    call    WriteLnStr
    ret

; in EAX gets the path 
list_directory:
    push    ebp
    mov     ebp, esp
    sub     esp, 848

    ; Local variables:
    ; [ebp - 4]   = find_handle (4 byte)
    ; [ebp - 324] = find_data (320 byte)
    ; [ebp - 584] = search_path (260 byte)
    ; [ebp - 844] = full_path (260 byte)
    ; [ebp - 848] = input path pointer (4 byte)
    
    push    ebx
    push    ecx
    push    edx
    push    esi
    push    edi

    mov     [ebp-848], eax              ; save the input path received in EAX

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
    ; write [DIR]   test"\"cFileName
    mov     esi, msg_dir
    call    WriteStr
    lea     esi, [ebp-844]
    call    WriteLnStr

    lea     eax, [ebp-844]              ; EAX = address of the directory
    call    list_directory              ; recursive call to explore this directory
    jmp     .skip

    .file:
    ; write [File]   test"\"cFileName
    mov     esi, msg_file
    call    WriteStr
    lea     esi, [ebp-844]
    call    WriteLnStr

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