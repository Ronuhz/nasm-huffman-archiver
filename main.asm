%include "util.inc"
%include "iostr.inc"
%include "ionum.inc"
%include "debug.inc"

; comes from archive.asm
extern compress_auto
extern decompress_archive

global main
global arg_input
global arg_output

section .bss
    arg_mode            resd    1
    arg_input           resd    1
    arg_output          resd    1

section .data
    usage_1             db  "HOW TO USE THIS THING:", 0
    usage_2             db  "   Compress:", 0
    usage_3             db  "       main.exe -c input output.ac", 0
    usage_4             db  "   Decompress:", 0
    usage_5             db  "       main.exe -d input.ac output_folder", 0
    usage_6             db  "   input can be a file or directory!", 0
    msg_done            db  "Done!", 0

section .text
main:
    call    parse_args
    jc      .error          ; error while parsing

    mov     eax, [arg_mode]
    mov     al, [eax + 1]

    cmp     al, 'c'         ; -c flag was used
    je      .compress

    cmp     al, 'd'         ; -d flag was used
    je      .decompress

    jmp     .error          ; missing flag, error

    .compress:
    call    compress_auto

    mov     esi, msg_done
    call    WriteLnStr
    jmp     .exit

    .decompress:
    call    decompress_archive

    mov     esi, msg_done
    call    WriteLnStr
    jmp     .exit

    .error:
    mov     esi, usage_1
    call    WriteLnStr
    mov     esi, usage_2
    call    WriteLnStr
    mov     esi, usage_3
    call    WriteLnStr
    mov     esi, usage_4
    call    WriteLnStr
    mov     esi, usage_5
    call    WriteLnStr
    mov     esi, usage_6
    call    WriteLnStr

    .exit:
    ret

; Gets the input args and separates them into 3 strings: arg_mode, arg_input and arg_output
parse_args:
    call    getargs             ; ex. EAX = "main.exe  -c input.txt output.ac"

    call    find_space          ; goes to the first space after main.exe
    cmp     byte [eax], 0
    je      .error
    mov     byte [eax], 0       ; termniates main.exe string with 0
    inc     eax                 ; skip the two spaces after main.exe
    inc     eax
    mov     [arg_mode], eax     ; makes arg_mode point to the -c

    call    find_space
    cmp     byte [eax], 0
    je      .error
    mov     byte [eax], 0       ; termniates input.txt string with 0
    inc     eax
    mov     [arg_input], eax    ; makes arg_input point to the input.txt

    call    find_space
    cmp     byte [eax], 0
    je      .error
    mov     byte [eax], 0       ; termniates output.ac string with 0
    inc     eax
    mov     [arg_output], eax   ; makes arg_output point to the output.ac

    clc
    ret

    .error:
    stc
    ret

; Goes through EAX until it either finds a space or reaches the end
find_space:
    .next:
    cmp     byte [eax], ' '
    je      .end
    cmp     byte [eax], 0
    je      .end
    inc     eax
    jmp     .next

    .end:
    ret
