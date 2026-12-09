// ARM64 Linux rescue helper: sync, request restart2("bootloader"), exit on error.
// Use only when no writable filesystems need a graceful shutdown.
.global _start
.section .text
_start:
    mov x8, #81                 // sync
    svc #0
    movz x0, #0xdead
    movk x0, #0xfee1, lsl #16  // LINUX_REBOOT_MAGIC1
    movz x1, #0x1969
    movk x1, #0x2812, lsl #16  // LINUX_REBOOT_MAGIC2
    movz x2, #0xc3d4
    movk x2, #0xa1b2, lsl #16  // LINUX_REBOOT_CMD_RESTART2
    adr x3, target
    mov x8, #142               // reboot
    svc #0
    mov x0, #1
    mov x8, #93                // exit
    svc #0
target:
    .asciz "bootloader"
