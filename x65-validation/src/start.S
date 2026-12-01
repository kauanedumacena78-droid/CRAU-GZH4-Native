/* Linux AArch64, ELF process entry and syscall ABI. No C runtime. */
.text
.global _start
.type _start, %function
_start:
    ldr x0, [sp]
    add x1, sp, #8
    bl node_main
    mov x8, #93
    .long 0xd4000001 /* svc #0 */
    .long 0xd4200000 /* brk #0 */
.global linux_call
.type linux_call, %function
linux_call:
    mov x8, x0
    mov x0, x1
    mov x1, x2
    mov x2, x3
    mov x3, x4
    mov x4, x5
    mov x5, x6
    .long 0xd4000001 /* svc #0 */
    ret
