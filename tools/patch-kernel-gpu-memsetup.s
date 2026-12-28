// mem_setup experiment, placed at 0xfffffff007493480 (dead _fat_find tail)
.text
.globl _start
_start:
try:                                // entered from the mem_setup smc site; x0..x7 = the original call
	bl	smcr
	adrp	x15, fat_why
	add	x15, x15, :lo12:fat_why
	stp	x0, x1, [x15]
	orr	x9, x0, x1
	cbz	x9, done
	// attempt 2: size rounded up to 4 KiB
	mov	w0, #0x202
	movk	w0, #0x4200, lsl #16
	mov	w1, #3
	mov	w2, #13
	mov	x3, x20
	add	x4, x22, #0xfff
	and	x4, x4, #~0xfff
	mov	x5, xzr
	mov	x6, xzr
	mov	x7, xzr
	bl	smcr
	adrp	x15, fat_why
	add	x15, x15, :lo12:fat_why
	stp	x0, x1, [x15, #16]
	orr	x9, x0, x1
	cbz	x9, done
	// attempt 3: the whole reserved region (0x2000)
	mov	w0, #0x202
	movk	w0, #0x4200, lsl #16
	mov	w1, #3
	mov	w2, #13
	mov	x3, x20
	mov	x4, #0x2000
	mov	x5, xzr
	mov	x6, xzr
	mov	x7, xzr
	bl	smcr
	adrp	x15, fat_why
	add	x15, x15, :lo12:fat_why
	stp	x0, x1, [x15, #32]
done:
	b	back_site               // = smc site + 4

smcr:                               // SMC with QCOM_SCM_INTERRUPTED resume; args kept on the stack
	sub	sp, sp, #48
	stp	x1, x2, [sp]
	stp	x3, x4, [sp, #16]
	str	x5, [sp, #32]
1:	smc	#0
	cmp	x0, #1
	b.ne	2f
	ldp	x1, x2, [sp]
	ldp	x3, x4, [sp, #16]
	ldr	x5, [sp, #32]
	mov	x7, #0
	b	1b
2:	add	sp, sp, #48
	ret

fail:                               // replaces the "pas_mem_setup ret ... ans ..." snprintf (x0 = gg_sum, w1 = 160)
	adrp	x15, fat_why
	add	x15, x15, :lo12:fat_why
	sub	sp, sp, #96
	stp	x20, x22, [sp]          // zap pa, span
	stp	x21, x26, [sp, #16]     // min, max
	ldp	x9, x10, [x15]
	stp	x9, x10, [sp, #32]
	ldp	x9, x10, [x15, #16]
	stp	x9, x10, [sp, #48]
	ldp	x9, x10, [x15, #32]
	stp	x9, x10, [sp, #64]
	adr	x2, fmt
	bl	snprintf
	add	sp, sp, #96
	b	back_fail

fmt:	.asciz "mem_setup pa %llx span %llx seg %llx..%llx: as-is %llx/%llx, 4k %llx/%llx, 0x2000 %llx/%llx"
