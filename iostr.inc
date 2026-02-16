%ifndef __IOSTR_INC__
%define __IOSTR_INC__

; reads a C-style string into EDI, gets max length from ECX
extern ReadStr

; writes the C-style string in ESI to the console
extern WriteStr

; reads a C-style string into EDI, gets max length from ECX and goes to a new line
extern ReadLnStr

; writes the C-style string in ESI to the console and goes to a new line
extern WriteLnStr

; goes to a new line
extern NewLine
%endif