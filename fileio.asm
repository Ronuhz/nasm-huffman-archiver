%include "util.inc"
%include "ionum.inc"
%include "iostr.inc"

; comes from huffman.asm
extern code_bits
extern code_lens

; comes from archive.asm
extern archive_handle

global print_frequency
global frequency
global file_size
global count_frequency_file
global write_compressed_archive
global decompress_file_data
global build_decode_tree
global compressed_size

; decoded tree offsets
%define DNODE_LEFT  0
%define DNODE_RIGHT 4
%define DNODE_VALUE 8
%define DNODE_SIZE  12

section .bss
    file_handle     resd    1       ; for readin
    buffer          resb    1024    ; for readin
    frequency       resd    256
    file_size       resd    1       
    output_handle   resd    1
    bit_buffer      resb    1
    bit_count       resb    1       ; bit count in bit_buffer
    original_size   resd    1
    ; 4 bytes left child node
    ; 4 bytes right child node
    ; 4 bytes value
    decode_tree     resb    512*12  
    decode_next     resd    1       ; next free node index
    bytes_written   resd    1
    temp_char       resb    1
    compressed_size resd    1
    bytes_read      resd    1

section .data
    colon_space                 db  ": ", 0
    msg_write_compressed        db  "Writing compressed data to disk", 0

section .text
; decompresses a files data
; EAX = dest path
; EBX = original size
; ECX = comrpessed soze
decompress_file_data:
    push    eax
    push    ebx
    push    ecx
    push    edx
    push    esi
    push    edi

    mov     [original_size], ebx
    mov     [compressed_size], ecx

    ; open dest file
    mov     ebx, 1
    call    fio_open
    mov     [output_handle], eax

    ; set start values
    mov     dword [bytes_written], 0
    mov     dword [bytes_read], 0
    mov     esi, 0                          ; ESI = huff tree index root

    .read_loop:
    ; if all compressed bytes read in = finishes
    mov     eax, [bytes_read]
    cmp     eax, [compressed_size]
    jge     .close_file

    ; calc if we can read 1024 bytes or less remained
    ; if so like 100 bytes remained then we will only read 100
    mov     eax, [compressed_size]
    sub     eax, [bytes_read]
    cmp     eax, 1024
    jbe     .read_remaining
    mov     eax, 1024

    .read_remaining:
    mov     ecx, eax

    mov     eax, [archive_handle]
    mov     ebx, buffer
    call    fio_read

    add     [bytes_read], edx               ; counts the bytes read

    cmp     edx, 0                          ; no bytes read = finished
    je      .close_file

    mov     ecx, edx                        ; ECX = number of bytes in the buffer
    mov     edi, buffer

    .next_byte:
    cmp     ecx, 0                          ; buffer has 0 bytes read again
    je      .read_loop

    mov     bl, [edi]                       ; get first byte
    inc     edi                             ; go to next byte in buffer
    dec     ecx                             ; bytes remained--

    push    ecx                             ; save ecx
    mov     ecx, 8                          ; 8 bits in the byte

    .next_bit:
    mov     eax, [bytes_written]            ; original size achieved = finished
    cmp     eax, [original_size]
    jge     .finish

    shl     bl, 1                           ; left most bit goes to CF
    jc      .bit_one

    .bit_zero:                              ; if zero got to left child in huffman tree
    mov     eax, esi
    imul    eax, DNODE_SIZE
    add     eax, decode_tree
    mov     esi, [eax + DNODE_LEFT]
    jmp     .check_leaf

    .bit_one:                               ; if 1 go to right child in huffman tree
    mov     eax, esi
    imul    eax, DNODE_SIZE
    add     eax, decode_tree
    mov     esi, [eax + DNODE_RIGHT]

    .check_leaf:
    mov     eax, esi
    imul    eax, DNODE_SIZE
    add     eax, decode_tree

    cmp     dword [eax + DNODE_VALUE], -1   ; if value is -1 then it's not a leaf
    je      .not_leaf

    ; leaf found, write out char
    push    ecx
    push    ebx

    ; get the decoded char from the tree and save it to temp_char
    mov     ebx, [eax + DNODE_VALUE]
    mov     byte [temp_char], bl

    ; write it out
    mov     eax, [output_handle]
    mov     ebx, temp_char
    mov     ecx, 1
    call    fio_write

    ; bytes_written++
    inc     dword [bytes_written]
    mov     esi, 0                          ; go back to root

    pop     ebx
    pop     ecx

    ; bits remained--
    .not_leaf:
    dec     ecx
    cmp     ecx, 0
    jne     .next_bit                       ; process next bit from byte

    ; not bits remained in byte
    pop     ecx                             ; restore byte count to ECX
    jmp     .next_byte                      ; process next byte

    .finish:
    pop     ecx                             ; restore byte count to ECX in case of early ending         

    .close_file:
    mov     eax, [output_handle]
    call    fio_close

    pop     edi
    pop     esi
    pop     edx
    pop     ecx
    pop     ebx
    pop     eax
    ret

; writes a character's (EAX) huffman code into the archivew
write_bits_archive:
    push    eax
    push    ebx
    push    ecx
    push    edx

    movzx   eax, al                     ; EAX = character
    movzx   ecx, byte [code_lens+eax]   ; ECX = character's huffman code length
    mov     ebx, [code_bits+eax*4]      ; EBX = character's huffman code

    .next:
    cmp     ecx, 0                      ; all bits from the code processed
    je      .end

    dec     ecx                         ; current bit pos = len - 1

    ; get the ECXnd bit from EBX 
    mov     edx, ebx
    shr     edx, cl
    and     edx, 1

    ; add the extracted bit to right side of the buffer
    shl     byte [bit_buffer], 1
    or      [bit_buffer], dl
    inc     byte [bit_count]            ; count it

    cmp     byte [bit_count], 8         ; if buffer filled up, write it out
    jb      .next

    ; write buffer to archive
    push    ecx
    push    ebx
    mov     eax, [archive_handle]
    mov     ebx, bit_buffer
    mov     ecx, 1
    call    fio_write
    mov     byte [bit_buffer], 0        ; reset bit_buffer
    mov     byte [bit_count], 0         ; reset bit_count
    pop     ebx
    pop     ecx

    jmp     .next

    .end:
    pop     edx
    pop     ecx
    pop     ebx
    pop     eax
    ret

; same as write_compressed but gets a param
; EAX = file path
write_compressed_archive:
    push    eax
    push    ebx
    push    ecx
    push    esi

    mov     esi, msg_write_compressed
    call    WriteLnStr

    ; write out the compressed data
    ; init the bit buffer
    mov     byte [bit_buffer], 0
    mov     byte [bit_count], 0

    ; open input file again
    mov     ebx, 0
    call    fio_open
    mov     [file_handle], eax

    .next:
    mov     eax, [file_handle]
    mov     ebx, buffer
    mov     ecx, 1024
    call    fio_read

    cmp     edx, 0                  ; no bytes read = done
    je      .done

    mov     ecx, edx                ; EXC = number of bytes read
    mov     esi, buffer

    .next_byte:
    mov     al, [esi]               ; get current byte
    call    write_bits_archive
    inc     esi                     ; next byte
    dec     ecx                     ; -1 byte left
    jnz     .next_byte              ; ECX != 0 there are stil bytes left in the buffer
                                    ; else get next chunk of input data
    jmp     .next

    .done:
    cmp     byte [bit_count], 0     
    je      .no_remaning_bit

    ; handle case where buffer is not full but still has <8 bits in it
    mov     cl, 8
    sub     cl, [bit_count]         ; CL = how much wee need to shift the left
    shl     byte [bit_buffer], cl

    mov     eax, [archive_handle]
    mov     ebx, bit_buffer
    mov     ecx, 1
    call    fio_write

    .no_remaning_bit:
    ; close the input file
    mov     eax, [file_handle]
    call    fio_close

    pop     esi
    pop     ecx
    pop     ebx
    pop     eax
    ret
    
; same as count_frequency down below, except it has a param
; EAX = file path
count_frequency_file:
    push    eax
    push    ebx
    push    ecx
    push    edx
    push    esi

    mov     edx, eax                            ; EDX = file handle

    mov     ecx, 256                            ; 256 possible characters
    mov     esi, frequency

    ; inits frequency with zeros
    .zero:
    mov     dword [esi], 0
    add     esi, 4
    loop    .zero

    mov     eax, edx                            ; EAX = file to open
    mov     ebx, 0                              ; 0 = read mode
    call    fio_open
    mov     [file_handle], eax                  ; save the file handle

    mov     dword [file_size], 0                ; init file_size = 0

    .next:
    mov     eax, [file_handle]                  ; EAX file handle
    mov     ebx, buffer                         ; EBX read buffer
    mov     ecx, 1024                           ; ECX data size
    call    fio_read

    cmp     edx, 0                              ; no byte was read = end of file
    je      .end

    add     [file_size], edx                    ; accumulate bytes read (aka file size)

    mov     ecx, edx
    mov     esi, buffer
    
    .count_next:                                ; loop through each characer in the buffer
    movzx   eax, byte [esi]                     ; copy current character from buffer to EAX
    add     dword [frequency + eax * 4], 1      ; count it towards frequency
    inc     esi                                 ; go to next character in the buffer
    loop    .count_next

    jmp     .next

    .end:
    mov     eax, [file_handle]                  ; close the file
    call    fio_close
    pop     esi
    pop     edx
    pop     ecx
    pop     ebx
    pop     eax
    ret


build_decode_tree:
    push    eax
    push    ebx
    push    ecx
    push    edx
    push    edi
    push    esi

    ; init root
    mov     dword [decode_tree+DNODE_LEFT], -1
    mov     dword [decode_tree+DNODE_RIGHT], -1
    mov     dword [decode_tree+DNODE_VALUE], -1
    mov     dword [decode_next], 1              ; next index

    mov     edi, 0                              ; EDI = current character

    .next_char:
    cmp     edi, 256                            ; all characters processed
    je      .done

    movzx   ecx, byte [code_lens+edi]           ; ECX = huffman code length to EDI character
    cmp     ecx, 0                              ; if len = 0 then
    je      .skip_char                          ; no code so skip that character

    mov     ebx, [code_bits+edi*4]              ; EBX = huffman code bits

    mov     esi, 0                              ; ESI = node index in tree

    .next_bit:
    cmp     ecx, 0                              ; no more bits left in the code
    je      .set_value                          ; set the nodes value

    dec     ecx                                 ; we need to shift to right by len-1 to get the first bit

    ; get ECXnd bit
    mov     eax, ebx
    shr     eax, cl
    and     eax, 1                              ; EAX = current bit from code either 0 or 1

    cmp     eax, 0                              ; if current bit is 0 go left
    je      .left                               ; else
    jmp     .right                              ; go right in the tree

    .left:
    ; EAX = get current node address
    mov     eax, esi
    imul    eax, DNODE_SIZE
    add     eax, decode_tree

    cmp     dword [eax+DNODE_LEFT], -1          ; if current node already has a left child
    jne     .has_left
                                                ; else we create the left child
    push    eax                                 ; save the current node address
    mov     edx, [decode_next]                  ; EDX = next node's index
    mov     [eax+DNODE_LEFT], edx               ; set current node's left node's index 

    mov     eax, edx                            ; EAX = left child node's address
    imul    eax, DNODE_SIZE
    add     eax, decode_tree
    mov     dword [eax+DNODE_LEFT], -1          ; init the left child node
    mov     dword [eax+DNODE_RIGHT], -1
    mov     dword [eax+DNODE_VALUE], -1

    inc     dword [decode_next]                 ; go to he next index
    pop     eax                                 ; restore the current node address

    .has_left:
    mov     esi, [eax+DNODE_LEFT]               ; we go onto the left child node
    jmp     .next_bit

    .right:
    ; EAX = get current node address
    mov     eax, esi
    imul    eax, DNODE_SIZE
    add     eax, decode_tree

    cmp     dword [eax+DNODE_RIGHT], -1         ; if current node already has a right child
    jne     .has_right
                                                ; else we create the right child
    push    eax                                 ; save the current node address
    mov     edx, [decode_next]                  ; EDX = next node's index
    mov     [eax+DNODE_RIGHT], edx              ; set current node's right node's index 

    mov     eax, edx                            ; EAX = right child node's address
    imul    eax, DNODE_SIZE
    add     eax, decode_tree
    mov     dword [eax+DNODE_LEFT], -1          ; init the right child node
    mov     dword [eax+DNODE_RIGHT], -1
    mov     dword [eax+DNODE_VALUE], -1

    inc     dword [decode_next]                 ; go to he next index
    pop     eax                                 ; restore the current node address

    .has_right:
    mov     esi, [eax+DNODE_RIGHT]              ; we go onto the right child node
    jmp     .next_bit

    ; leaf reached
    .set_value:                     
    mov     eax, esi                            ; EAX = address of current node
    imul    eax, DNODE_SIZE
    add     eax, decode_tree
    mov     [eax+DNODE_VALUE], edi              ; set value to character's ascii code

    .skip_char:
    inc     edi                                 ; go to the next character                
    jmp     .next_char

    .done:
    pop     esi
    pop     edi
    pop     edx
    pop     ecx
    pop     ebx
    pop     eax
    ret

print_frequency:
    push    eax
    push    ecx
    push    esi
    push    edi
    
    mov     ecx, 256
    mov     edi, 0              ; EDI = index (0-255)
    
    .print_loop:
    mov     eax, [frequency + edi * 4]
    cmp     eax, 0              ; freq was 0 so skip it
    je      .skip
    
    push    eax                 ; save frequency
    mov     eax, edi            ; EAX = ascii code
    call    WriteInt
    
    mov     esi, colon_space    ; write ": "
    call    WriteStr
    
    pop     eax                 ; restore freq
    call    WriteInt
    call    NewLine
    
    .skip:                      
    inc     edi                 ; next index
    dec     ecx                 ; -1 character left
    jnz     .print_loop         ; there are still characters left
    
    pop     edi
    pop     esi
    pop     ecx
    pop     eax
    ret

