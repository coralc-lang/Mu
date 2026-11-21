.section .text
.globl same_family
.type same_family, @function
same_family:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $152, %rsp
	subq $16, %rsp
	movq %rdi, 0(%rsp)
	movq %rsi, 8(%rsp)
	movq 0(%rsp), %rsi
	movq 8(%rsp), %rdi
	addq $16, %rsp
	leaq -64(%rbp), %rbx
	movw %si, (%rbx)
	leaq -80(%rbp), %r12
	movw %di, (%r12)
	leaq -96(%rbp), %r13
	movzwl (%rbx), %esi
	movzwl (%r12), %edi
	movl %esi, %r14d
	addl %edi, %r14d
	movzwl %r14w, %r14d
	cmpw %si, %r14w
	setb %r11b
	movzbq %r11b, %rdi
	testq %rdi, %rdi
	movl $0x0000000000000001, %r11d
	cmovne %r11, %r15
	movl $0x0000000000000000, %r11d
	cmovz %r11, %r15
	movq $0x0000000000000003, %rdi
	movq %r15, %rsi
	movq $0x0000000000000000, %rdx
	leaq .Lcs48(%rip), %rcx
	movq $0x0000000000000000, %r8
	leaq .Lcs47(%rip), %r9
	call _CNl4core5error5_trapEFmmmKPNl4core5cchar5ccharEmKPNl4core5cchar5ccharE_v@PLT
	movq %rax, %rsi
	movw %r14w, (%r13)
	leaq -112(%rbp), %r13
	movzwl (%rbx), %esi
	movzwl (%r12), %edi
	movl %esi, %r14d
	subl %edi, %r14d
	movzwl %r14w, %r14d
	cmpw %di, %si
	setb %r11b
	movzbq %r11b, %r8
	testq %r8, %r8
	movl $0x0000000000000001, %r11d
	cmovne %r11, %r15
	movl $0x0000000000000000, %r11d
	cmovz %r11, %r15
	movq $0x0000000000000003, %rdi
	movq %r15, %rsi
	movq $0x0000000000000000, %rdx
	leaq .Lcs55(%rip), %rcx
	movq $0x0000000000000000, %r8
	leaq .Lcs47(%rip), %r9
	call _CNl4core5error5_trapEFmmmKPNl4core5cchar5ccharEmKPNl4core5cchar5ccharE_v@PLT
	movq %rax, %rsi
	movw %r14w, (%r13)
	leaq -128(%rbp), %rsi
	movzwl (%rbx), %edi
	movzwl (%r12), %r8d
	imull %r8d, %edi
	movzwl %di, %edi
	movw %di, (%rsi)
	leaq -144(%rbp), %r13
	movzwl (%rbx), %r14d
	movzwl (%r12), %r15d
	movq $0x0000000000000002, %rdi
	movq %r15, %rsi
	movq $0x0000000000000000, %rdx
	leaq .Lcs59(%rip), %rcx
	movq $0x0000000000000000, %r8
	leaq .Lcs47(%rip), %r9
	call _CNl4core5error5_trapEFmmmKPNl4core5cchar5ccharEmKPNl4core5cchar5ccharE_v@PLT
	movq %rax, %rsi
	movzwl %r14w, %eax
	movzwl %r15w, %ecx
	xorl %edx, %edx
	divl %ecx
	movzwl %dx, %esi
	movw %si, (%r13)
	leaq -160(%rbp), %rsi
	movzwl (%rbx), %edi
	movzwl (%r12), %r8d
	andl %r8d, %edi
	movzwl %di, %edi
	movw %di, (%rsi)
	leaq -176(%rbp), %rsi
	movzwl (%rbx), %edi
	movzwl (%r12), %r8d
	orl %r8d, %edi
	movzwl %di, %edi
	movw %di, (%rsi)
	leaq -192(%rbp), %rsi
	movzwl (%rbx), %edi
	movzwl (%r12), %r8d
	xorl %r8d, %edi
	movzwl %di, %edi
	movw %di, (%rsi)
	addq $152, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret
.section .rodata,"a",@progbits
.Lcs47:
	.asciz "same_family"
.Lcs48:
	.asciz "?"
.Lcs55:
	.asciz "?"
.Lcs59:
	.asciz "?"
