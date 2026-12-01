.text
.global _start
.type _start, %function
_start:
    bl test_main
    mov x8,#93
    .long 0xd4000001
    .long 0xd4200000
