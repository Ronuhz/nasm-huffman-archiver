%ifndef __STRINGS_INC__
%define __STRINGS_INC__

; returns the length of the string (ESI) in EAX
extern StrLen

; appends the string in ESI to the end of the string in EDI
extern StrCat

; converts a string (ESI) to uppercase characters
extern StrUpper

; converts a string (ESI) to lowercase characters
extern StrLower

; copies the string from ESI into EDI except for space, tab (9), carriage return (13) and line feed (10) characters
extern StrCompact

%endif