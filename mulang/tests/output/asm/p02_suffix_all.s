.section .text
.globl suffixes
.type suffixes, @function
suffixes:
	pushq %rbp
	movq %rsp, %rbp
	subq $16, %rsp
	leaq -16(%rbp), %rsi
	movb $0x000000000000002a, (%rsi)
	addq $16, %rsp
	leave
	ret
