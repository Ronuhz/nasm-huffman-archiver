%ifndef __IONUM_INC__
%define __IONUM_INC__

; Reads a 32 bit, signed integer into EAX
extern ReadInt

; Writes a 32 bit, signed integer from EAX to the console
extern WriteInt

; Reads a 32 bit, unsigned binary number into EAX
extern ReadBin

; Writes a 32 bit, unsigned binary numbrer from to EAX to the console
extern WriteBin

; Reads a 32 bit, unsigned hex number into EAX
extern ReadHex

; Writes a 32 bit, unsigned hex numbrer from to EAX to the console
extern WriteHex

%endif