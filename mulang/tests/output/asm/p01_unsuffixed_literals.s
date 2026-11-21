.section .text
.globl wide
.type wide, @function
wide:
	pushq %rbp
	movq %rsp, %rbp
	subq $160, %rsp
	leaq -16(%rbp), %rsi
	movl $0x000000000000007f, (%rsi)
	leaq -32(%rbp), %rsi
	movl $0x00000000000000ff, (%rsi)
	leaq -48(%rbp), %rsi
	movl $0x00000000000000ff, (%rsi)
	leaq -64(%rbp), %rsi
	movl $0x00000000000000ff, (%rsi)
	leaq -80(%rbp), %rsi
	movl $0x00000000000000ff, (%rsi)
	leaq -96(%rbp), %rsi
	movl $0x000000000000ffff, (%rsi)
	leaq -112(%rbp), %rsi
	movl $0x00000000000000ff, (%rsi)
	leaq -128(%rbp), %rsi
	movl $0x00000000000000ff, (%rsi)
	leaq -144(%rbp), %rsi
	movl $0x00000000ffffffff, (%rsi)
	leaq -160(%rbp), %rsi
	movl $0x00000000ffffffff, (%rsi)
	addq $160, %rsp
	leave
	ret
