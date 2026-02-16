# Huffman Archiver (NASM, Win32)

## What is this?
A small x86 assembly project that compresses and decompresses files/folders using Huffman coding.

## How to compile
Run in Windows from this folder:

```bat
del huffman.obj main.obj fileio.obj archive.obj main.exe && nasm -f win32 huffman.asm && nasm -f win32 main.asm && nasm -f win32 fileio.asm && nasm -f win32 archive.asm && nlink main.obj iostr.obj ionum.obj fileio.obj huffman.obj archive.obj strings.obj util.lib -lmio -o main.exe
```

## How to use
```bat
main.exe -c input output.ac
main.exe -d input.ac output_folder
```

`input` can be a single file or a directory.
