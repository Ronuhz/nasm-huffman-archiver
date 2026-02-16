%include "util.inc"
%include "iostr.inc"
%include "ionum.inc"

; comes from fileio.asm
extern frequency

global build_tree
global generate_codes

global code_lens
global code_bits

; debug fns
global print_tree
global print_generated_codes

; offsets for node properties
%define NODE_FREQ   0
%define NODE_LEFT   4
%define NODE_RIGHT  8
%define NODE_ACTIVE 12
%define NODE_SIZE   16

section .bss
    ; 256 nodes, 255 "merged" nodes
    ; 4 bytes frequncy
    ; 4 bytes left child
    ; 4 bytes right child
    ; 4 bytes is active?
    tree                resb    511*16
    small_id            resd    1
    prev_small_id       resd    1
    small_freq          resd    1
    prev_small_freq     resd    1
    next_node           resd    1
    code_bits           resd    256
    code_lens           resb    256
    root_id             resd    1

section .data
    tree_header         db "HUFFMAN TREE", 0
    node_msg            db "Node ", 0
    freq_msg            db " freq=", 0
    left_msg            db " L=", 0
    right_msg           db " R=", 0
    active_msg          db " active=", 0
    codes_header        db "HUFFMAN CODES", 0
    len_msg             db " len=", 0
    bits_msg            db " bits=", 0

section .text
; builds the huffman tree based on the frequency
build_tree:
    push    eax
    push    ebx
    push    ecx
    push    edi

    mov     ecx, 511
    mov     edi, 0
    
    .clear_tree:
    mov     eax, edi
    shl     eax, 4
    add     eax, tree
    mov     dword [eax+NODE_FREQ], 0
    mov     dword [eax+NODE_LEFT], -1
    mov     dword [eax+NODE_RIGHT], -1
    mov     dword [eax+NODE_ACTIVE], 0
    inc     edi
    loop    .clear_tree

    ; INIT the first 256 nodes in the tree
    mov     ecx, 256
    mov     edi, 0                          ; EDI = index

    .init_next:
    cmp     ecx, 0                          ; all 256 characters added to the tree
    je      .init_done

    mov     eax, edi                        ; calculate current node address
    shl     eax, 4
    add     eax, tree
    mov     ebx, [frequency+edi*4]          ; get freq of character at current index

    mov     [eax+NODE_FREQ], ebx            ; node[0] = freq
    mov     dword [eax+NODE_LEFT], -1       ; node[1] = -1 no left child
    mov     dword [eax+NODE_RIGHT], -1      ; node[2] = -1 no rigt child

    cmp     ebx, 0                          ; if freq was 0
    jne     .active
    mov     dword [eax+NODE_ACTIVE], 0      ; node[3] = 0 not active
    jmp     .skip_active

    .active:                                ; else
    mov     dword [eax+NODE_ACTIVE], 1      ; node[3] = 1 active

    .skip_active:
    inc     edi                             ; next index in both arrays
    dec     ecx                             ; remaining character -= 1
    jmp     .init_next

    ; MERGE
    .init_done:
    mov     dword [next_node], 256

    .merge_next:
    call    find_two_smallest

    cmp     dword [prev_small_id], -1       ; only one node left
    je      .end

    mov     eax, [next_node]                ; get next node address
    shl     eax, 4
    add     eax, tree

    mov     ebx, [small_freq]               ; EBX = small_freq + prev_small_freq
    add     ebx, [prev_small_freq]
    mov     [eax+NODE_FREQ], ebx            ; set new node freq to EBX

    mov     ebx, [small_id]
    mov     [eax+NODE_LEFT], ebx            ; new node left child small

    mov     ebx, [prev_small_id]
    mov     [eax+NODE_RIGHT], ebx           ; new node right child prev small

    mov     dword [eax+NODE_ACTIVE], 1      ; new node active

    ; deactivate small id node
    mov     eax, [small_id]
    shl     eax, 4
    add     eax, tree
    mov     dword [eax+NODE_ACTIVE], 0

    ; deactive prev small id node
    mov     eax, [prev_small_id]
    shl     eax, 4
    add     eax, tree
    mov     dword [eax+NODE_ACTIVE], 0

    inc     dword [next_node]
    jmp     .merge_next

    .end:
    mov     eax, [next_node]
    dec     eax
    mov     [root_id], eax                  ; save the root id of the tree

    pop     edi
    pop     ecx
    pop     ebx
    pop     eax
    ret

; find the two smallest active nodes
; uses small_id, prev_small_id, small_freq, prev_small_freq
find_two_smallest:
    push    eax
    push    ebx
    push    ecx
    push    edi
    push    esi

    ; init bss variables
    mov     dword [small_id], -1
    mov     dword [prev_small_id], -1
    mov     dword [small_freq], 0xFFFFFFFF  ; top guard values
    mov     dword [prev_small_freq], 0xFFFFFFFF

    mov     ecx, 511                        ; amount of nodes in the tree
    mov     edi, 0                          ; EDI = index

    .next:
    mov     eax, edi                        ; calculate current node address
    shl     eax, 4
    add     eax, tree

    cmp     dword [eax+NODE_ACTIVE], 0      ; if 0, node is inactive = skip
    je      .skip
                                            ; else
    mov     ebx, [eax+NODE_FREQ]            ; get current node freq

    cmp     ebx, [small_freq]
    jb      .new_small_freq

    cmp     ebx, [prev_small_freq]
    jb      .new_prev_small_freq

    jmp     .skip

    .new_small_freq:
    mov     esi, [small_freq]
    mov     [prev_small_freq], esi
    mov     esi, [small_id]
    mov     [prev_small_id], esi
    mov     [small_freq], ebx
    mov     [small_id], edi
    jmp     .skip

    .new_prev_small_freq:
    mov     [prev_small_freq], ebx
    mov     [prev_small_id], edi
    jmp     .skip

    .skip:
    inc     edi                             ; next index
    dec     ecx
    jnz     .next

    pop     esi
    pop     edi
    pop     ecx
    pop     ebx
    pop     eax
    ret

; generates the huffman codes from the tree
; into code_bits and code_lens
generate_codes:
    push    eax
    push    ecx
    push    edi
    
    ; code_lens,  code_bits init with 0
    mov     ecx, 256
    mov     edi, 0

    .zero_lens:
    mov     byte [code_lens + edi], 0
    mov     dword [code_bits + edi * 4], 0
    inc     edi
    loop    .zero_lens
    
    pop     edi
    pop     ecx
    pop     eax
    
    push    0                           ; current_len = 0
    push    0                           ; current_code = 0
    push    dword [root_id]             ; root
    call    internal_generate_codes
    ret

; recursive fn to actually generate the codes
; only used through generate_codes
; params (stack): node_id, current_code, current_len
internal_generate_codes:
    push    ebp
    mov     ebp, esp
    push    eax
    push    ebx
    push    ecx
    push    edx
    push    esi

    ; get parameters from the stack
    mov     eax, [ebp+8]        ; node_id
    mov     ebx, [ebp+12]       ; current_code
    mov     ecx, [ebp+16]       ; current_len

    ; get current node address (EDX)
    mov     edx, eax
    shl     edx, 4
    add     edx, tree

    cmp     dword [edx+NODE_LEFT], -1
    jne     .not_leaf

    mov     [code_bits+eax*4], ebx
    mov     [code_lens+eax], cl
    jmp     .end

    .not_leaf:
    ; left child node
    ; new lenght = current_len++
    mov     esi, ecx
    inc     esi
    push    esi

    ; make space for new 0 on the right
    mov     esi, ebx
    shl     esi, 1
    push    esi

    ; left child index
    mov     esi, [edx+NODE_LEFT]
    push    esi

    call    internal_generate_codes

    ; right child node
    ; new lenght = current_len++
    mov     esi, ecx
    inc     esi
    push    esi

    ; make space for new 1 on the right
    mov     esi, ebx
    shl     esi, 1
    or      esi, 1          ; when we go right we add 1 to the huffman code
    push    esi

    ; right child index
    mov     esi, [edx+NODE_RIGHT]
    push    esi

    call    internal_generate_codes

    .end:
    pop     esi
    pop     edx
    pop     ecx
    pop     ebx
    pop     eax
    pop     ebp
    ret     12      ; clean up the 3*4 byte parameters from the stack

; debug
print_generated_codes:
    push    eax
    push    ebx
    push    ecx
    push    edi
    
    mov     esi, codes_header
    call    WriteLnStr
    
    mov     edi, 0
    
    .next:
    movzx   eax, byte [code_lens + edi]
    cmp     eax, 0
    je      .skip
    
    ; index
    push    eax
    mov     eax, edi
    call    WriteInt
    
    ; " len="
    mov     esi, len_msg
    call    WriteStr
    pop     eax
    push    eax
    call    WriteInt
    
    ; " bits="
    mov     esi, bits_msg
    call    WriteStr
    pop     eax
    mov     eax, [code_bits + edi * 4]
    call    WriteInt
    
    call    NewLine
    
    .skip:
    inc     edi
    cmp     edi, 256
    jb      .next
    
    pop     edi
    pop     ecx
    pop     ebx
    pop     eax
    ret

print_tree:
    push    eax
    push    ebx
    push    ecx
    push    edi
    
    mov     esi, tree_header
    call    WriteLnStr
    
    mov     ecx, 511
    mov     edi, 0
    
    .next:
    mov     eax, edi                        ; EAX = get address of current node
    shl     eax, 4
    add     eax, tree
    
    cmp     dword [eax+NODE_FREQ], 0
    je      .skip
    
    ; "Node X"
    push    eax
    mov     esi, node_msg
    call    WriteStr
    mov     eax, edi
    call    WriteInt
    
    ; " freq=Y"
    mov     esi, freq_msg
    call    WriteStr
    pop     eax
    push    eax
    mov     eax, [eax+NODE_FREQ]
    call    WriteInt
    
    ; " L=Y"
    mov     esi, left_msg
    call    WriteStr
    pop     eax
    push    eax
    mov     eax, [eax+NODE_LEFT]
    call    WriteInt
    
    ; " R=Y"
    mov     esi, right_msg
    call    WriteStr
    pop     eax
    mov     eax, [eax+NODE_RIGHT]
    call    WriteInt
    
    call    NewLine
    
    .skip:
    inc     edi
    dec     ecx
    jnz     .next
    
    pop     edi
    pop     ecx
    pop     ebx
    pop     eax
    ret