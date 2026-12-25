format ELF64 executable 3

segment readable executable
entry start

LOW_THRESHOLD equ 20
POLL_SECONDS equ 60
	
macro exit code {
	mov rax, 60
	mov rdi, code
	syscall
}

macro open path {
	mov rax, 2
	mov rdi, path
	mov rsi, 0
	mov rdx, 0
	syscall
}

macro read fd, buffer, count {
	mov rax, 0
	mov rdi, fd
	mov rsi, buffer
	mov rdx, count
	syscall
}

macro write fd, buffer, count {
	mov rax, 1
	mov rdi, fd
	mov rsi, buffer
	mov rdx, count
	syscall
}

macro close fd {
	mov rax, 3
	mov rdi, fd
	syscall
}

macro execve path, argv, envp {
	mov rax, 59
	mov rdi, path
	mov rsi, argv
	mov rdx, envp
	syscall
}
start:
	mov r15, rsp

.loop:
	open sys_battery_path
	test rax, rax
	js .sleep
	
	mov r12, rax
	read r12, capacity_buf, 16
	mov r13, rax
	close r12
	test r13, r13
	jle .sleep
	;; write 1, capacity_buf, r13
	mov rsi, capacity_buf
	mov rcx, r13
	xor r14, r14
.parse_loop:
	test rcx, rcx
	jz .parse_done
	movzx eax, byte[rsi]
	cmp al, '0'
	jb .parse_done
	cmp al, '9'
	ja .parse_done
	sub al, '0'
	imul r14, r14, 10
	add r14, rax
	inc rsi
	dec rcx
	jmp .parse_loop

.parse_done:
	lea rax, [capacity_buf]
	cmp rsi, rax
	je .sleep
	
	mov byte[rsi], 0
	open ac_path
	test rax, rax
	js .sleep
	
	mov r12, rax
	read r12, ac_buf, 16
	mov r13, rax
	close r12
	test r13, r13
	jle .sleep
	
	cmp r14, LOW_THRESHOLD
	jae .not_low

	cmp byte[ac_buf], '0'
	jne .not_low

	cmp byte[notified],0
	jne .sleep
	
	mov rax, 57
	syscall
	test rax, rax
	jz .exec_child

	mov byte[notified], 1
	mov rax, 61
	mov rdi, -1
	xor esi, esi
	xor edx, edx
	xor r10d, r10d
	syscall
	jmp .sleep

.exec_child:
	mov rcx, [r15]
	lea rdx, [r15 + rcx*8 + 16]
	execve notify_path, notify_argv, rdx
	exit 2
	
.not_low:
	mov byte[notified], 0
	jmp .sleep

.sleep:
	mov rax, 35
	lea rdi, [timespec]
	xor esi, esi
	syscall
	jmp .loop
	
segment readable writeable
sys_battery_path db "/sys/class/power_supply/BAT0/capacity", 0
capacity_buf rb 16
ac_path db "/sys/class/power_supply/AC0/online", 0
ac_buf rb 16
notify_path db "/home/daniel/Programming/system/battery_low/notify-battery", 0
notify_argv dq notify_path, capacity_buf, 0	
timespec dq POLL_SECONDS, 0
notified db 0
