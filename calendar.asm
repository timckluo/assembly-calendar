; perpetual calendar for Linux x86-64
; ===================================
;
; Text calendar for the proleptic Gregorian calendar.
; Historical years -2147483646..-1 (BCE) and 1..2147483646 (CE); no year zero.
; Written in NASM for the System V AMD64 ABI. It calls the kernel directly
; and does not link the C library. README.md is the full user guide; the
; notes below are enough to build and run the program from this file alone.
;
; What you need
; -------------
; Linux x86-64, NASM (nasm -f elf64), and GNU ld. The finished program is
; a static non-PIE executable. `make test` also needs util-linux `cal`
; and bash. This tree was built with NASM 2.16 on Fedora.
;
; Build (from this directory):
;
;     nasm -f elf64 -g -F dwarf -o calendar.o calendar.asm
;     ld -nostdlib -no-pie -o calendar calendar.o
;
;   Or:  make            build ./calendar
;        make run        build it and open this month
;        make test       self-test, then compare grids with cal
;        make clean      remove ./calendar and calendar.o
;
; The -g -F dwarf flags put DWARF in the object file so gdb can follow
; the source. Leave them off if you do not want debug info. The link
; line must keep -nostdlib (there is no libc) and -no-pie (the code uses
; absolute addresses). .note.GNU-stack marks the stack non-executable.
;
; Run
; ---
;     ./calendar                 this month, then wait for commands
;     ./calendar 2024            the whole year 2024, then wait for commands
;     ./calendar 2024 2          February 2024, then wait for commands
;     ./calendar -o              this month, then exit       (same as --once)
;     ./calendar -o 2024         the year 2024, then exit
;     ./calendar -o 2024 2       February 2024, then exit
;     ./calendar -p 2024 2       print February 2024 and exit (same as --print)
;     ./calendar -p 2024         print the year 2024 and exit
;     ./calendar -t              check the date math         (same as --test)
;     ./calendar -h              usage                       (same as --help)
;
; Arguments are a year, or a year and a month. The year comes first:
; `calendar 2024 2` is February 2024. Years are +/-1..2147483646; zero is invalid. A bad
; argument prints usage on stderr and exits 1. -h/--help and -t/--test
; ignore any further arguments. The short flags are separate arguments:
; -op is not -o plus -p. -o/--once draws the same page as the interactive
; screen (banner, grid, today, and the local clock) and exits. It reads
; no commands and prints no prompt. -p/--print needs a year and does not
; read the clock, so it draws no "today", no footer, and no ANSI colour.
;
; On a terminal the interactive screen, and --once, is cleared, the title
; is bold, and today's number is reverse video in month view. A pipe or
; --print is plain text. End of file on stdin exits 0. Each command is
; one line, then Enter.
; A line longer than 158 characters is cut at that point.
;
; Commands (single letters are case-sensitive; words are not):
;
;     n  j  >  next         next month
;     p  k  <  prev         previous month (also "previous")
;     +    -    +m  -m      one month forward or back
;     N  +y                 next year
;     P  -y                 previous year
;     +3  -12               move by that many months (zero is rejected)
;     g 2024-02             February 2024 (also g 2024/2 and g 2024 2)
;     g 2 2024              month then year, when one number is 1..12
;                           and the other is greater than 12
;     g 2-3                 March of year 2 (both numbers are 1..12,
;                           so the first is the year)
;     g 2024                show that year (also "g", "go", "goto")
;     y  year               year view of the year on screen
;     m  month              month view
;     t  .  today           back to today's month
;     h  ?  help            help text
;     q  quit  exit         leave
;
; A step that would leave years +/-1..2147483646 (no zero) stays put and prints
; "That step leaves the supported years +/-1..2147483646." A date the parser cannot
; read prints "Use g 2024-02, g 2024 2, or g 2 2024. Years are +/-1..2147483646; zero is invalid."
;
; Day rows have 20 columns; long BCE month headings retain all digits.
; The grid is Sunday first with six week rows, matching
; util-linux `cal --reform=gregorian`. A year is a 66-column page: a
; centered year banner, then four rows of three months. In the year view each
; month title is the month name only. In the month view the title is
; "Month YYYY", centered in those 20 columns. Compare with:
;
;     ./calendar --print 2024 2
;     cal --reform=gregorian 2 2024
;
; Leap years are divisible by 4, except centuries, which must be divisible
; by 400, using astronomical year = civil year + 1 for BCE. `cal`
; without `--reform=gregorian` still skips days in September 1752, so the
; two programs disagree on that month and on dates before the local reform.
;
; Below the grid the interactive screen prints three lines and a hint:
;
;     Today  Sunday, 6 December 2026 (day 340 of 365)
;     Local  20:00:00 CST (UTC+08:00)
;     Month  31 days, common year
;
; "Today" and "Local" are the civil date and clock in the selected zone.
; The day-of-year is always today's, including when another month is on
; screen. The third line is the month on screen, or, in year view:
;
;     Year   2024, leap year, 366 days
;
; The offset is always written UTC±HH:MM. A non-zero seconds field
; adds :SS, so eight hours east is UTC+08:00 and five hours, thirty
; minutes, and one second east is UTC+05:30:01.
;
; "Today" comes from clock_gettime (CLOCK_REALTIME) plus the local zone.
; Unset TZ reads /etc/localtime. An empty TZ is UTC. A leading colon on
; TZ is ignored. A value containing '/' is a zoneinfo path (absolute, or
; TZDIR/name, or /usr/share/zoneinfo/name). Any other value is tried as a
; POSIX TZ string first and, if that parse fails, as a zoneinfo name.
; An unreadable zone shows UTC and the status line
; "The timezone could not be read. Showing UTC."
;
; A POSIX string is std[offset][dst[offset][,start[/time],end[/time]]].
; The offset is hours west of UTC (a leading '-' is east), optionally
; :mm[:ss], hours 0..167. If dst is named and the rules are omitted, this
; program uses the common U.S. rule M3.2.0/2,M11.1.0/2 in that zone's own
; wall time. glibc instead loads posixrules and shifts the transitions, so
; EST5EDT agrees with glibc and CET-1CEST does not. Write the rules out
; when you need a particular zone, for example
; CET-1CEST,M3.5.0,M10.5.0/3. TZif files are read up to 8192 bytes,
; versions 1 through 3.
;
; Register convention: integer leaf routines may use rax, rcx, rdx, rsi,
; rdi, and r8-r11. rbx, rbp, and r12-r15 are saved by any routine that
; uses them. The kernel clobbers rcx and r11 across syscall. At _start
; the kernel aligns rsp to 16; the entry subtracts 8 before the first call.

default rel

SYS_read          equ 0
SYS_write         equ 1
SYS_open          equ 2
SYS_close         equ 3
SYS_ioctl         equ 16
SYS_exit          equ 60
SYS_clock_gettime equ 228

CLOCK_REALTIME    equ 0
TCGETS            equ 0x5401

STDOUT            equ 1
STDERR            equ 2

OUT_MAX           equ 16384
TZ_MAX            equ 8192
YEAR_MIN          equ -2147483646
YEAR_MAX          equ 2147483646

VIEW_MONTH        equ 0
VIEW_YEAR         equ 1
VIEW_HELP         equ 2

RULE_J            equ 1
RULE_D            equ 2
RULE_M            equ 3

struc CalRule
    .kind:   resb 1
    .month:  resb 1
    .week:   resb 1
    .wday:   resb 1
    .yday:   resd 1
    .time:   resd 1
endstruc

section .rodata

usage_text:
    db "Usage: calendar [-o|--once] [year [month]]", 10
    db "       calendar -p|--print year [month]", 10
    db "       calendar -t|--test", 10
    db "       calendar -h|--help", 10
    db 10
    db "  With no arguments, open this month and read commands.", 10
    db "  -o, --once draws that page, including today, and exits.", 10
    db "  One number opens that year. Two numbers are a year and a month,", 10
    db "  for example:  calendar 2024 2    or    calendar -o 2024 2", 10
    db "  -p, --print writes the grid only, with no clock, for comparison", 10
    db "  with cal. -t is the self-test. -h prints this text.", 10
    db "  Years: -2147483646..-1 (BCE), 1..2147483646 (CE). No year zero.", 10
    db "  Examples: calendar -p 10000 2   calendar -p -1 2", 10
    db 10
    db "Commands once the calendar is open:", 10
    db "  n p        next or previous month     N P      next or previous year", 10
    db "  +3 -12     move by that many months   +y -y    move by one year", 10
    db "  g 2024-02  go to a month              g 2024   show that whole year", 10
    db "  y m        year view or month view    t        back to today", 10
    db "  h          this kind of help          q        quit", 10
    db 10
    db "Build: nasm -f elf64 -o calendar.o calendar.asm && ld -nostdlib -no-pie -o calendar calendar.o", 10
    db 0

banner_title:
    db "Perpetual Calendar", 10, 0
banner_sub:
    db "Proleptic Gregorian calendar, years +/-1..2147483646; no year zero. Sunday first.", 10, 10, 0

hint_text:
    db 10
    db "n/p month   N/P year   g YYYY-MM   y year   m month   t today   h help   q quit", 10
    db 0

prompt_text:
    db "> ", 0

help_text:
    db "Commands", 10
    db "  n, next, j, +     next month", 10
    db "  p, prev, k, -     previous month", 10
    db "  N, +y             next year", 10
    db "  P, -y             previous year", 10
    db "  +12  -3           move forward or back by that many months", 10
    db "  g 2024-02         February 2024. Also g 2024/2 and g 2024 2.", 10
    db "  g 2 2026          month then year, when one number is 1..12 and the", 10
    db "                    other is larger than 12", 10
    db "  g 2024            show all of 2024", 10
    db "  y                 year view of the year on screen", 10
    db "  m                 month view", 10
    db "  t, today          back to today's month", 10
    db "  h, help, ?        show this text", 10
    db "  q, quit           leave", 10
    db 10
    db "The grid matches util-linux cal for a Gregorian month: 20 columns,", 10
    db "Sunday first, six week rows. A year is four rows of three months.", 10
    db "February 29 is shown in leap years. A year is a leap year when it is", 10
    db "divisible by 4, except century years, which must be divisible by 400.", 10
    db "For BCE, -1 is 1 BCE (astronomical year 0); there is no civil year 0.", 10
    db 10
    db "Today is the local civil date. The clock is CLOCK_REALTIME. The zone", 10
    db "is /etc/localtime, or the file or POSIX string named by TZ.", 10
    db "On a terminal, today's date is drawn in reverse video in month view.", 10
    db 0

dow_header:
    db "Su Mo Tu We Th Fr Sa"          ; exactly 20 bytes, no NUL

month_blob:
    db 7, "January"
    db 8, "February"
    db 5, "March"
    db 5, "April"
    db 3, "May"
    db 4, "June"
    db 4, "July"
    db 6, "August"
    db 9, "September"
    db 7, "October"
    db 8, "November"
    db 8, "December"

wday_blob:
    db 6, "Sunday"
    db 6, "Monday"
    db 7, "Tuesday"
    db 9, "Wednesday"
    db 8, "Thursday"
    db 6, "Friday"
    db 8, "Saturday"

sakamoto:
    db 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4

dim_table:
    db 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31

ansi_clear:   db 27, "[H", 27, "[2J", 0
ansi_bold:    db 27, "[1m", 0
ansi_reset:   db 27, "[0m", 0
ansi_reverse: db 27, "[7m", 0

path_local:   db "/etc/localtime", 0
default_tzdir: db "/usr/share/zoneinfo", 0
abbr_utc:     db "UTC", 0

word_next: db "next", 0
word_prev: db "prev", 0
word_previous: db "previous", 0
word_today: db "today", 0
word_quit: db "quit", 0
word_exit: db "exit", 0
word_help: db "help", 0
word_year: db "year", 0
word_month: db "month", 0
word_goto: db "goto", 0
word_go: db "go", 0

msg_oor: db "That step leaves the supported years +/-1..2147483646.", 0
msg_date: db "Use g 2024-02, g 2024 2, or g 2 2024. Years are +/-1..2147483646; zero is invalid.", 0
msg_unknown: db "Unknown command. Press h for help.", 0
msg_tz_utc: db "The timezone could not be read. Showing UTC.", 0
msg_clock: db "calendar: clock_gettime failed", 10, 0
msg_range: db "calendar: the system clock is outside years -2147483646..-1 and 1..2147483646", 10, 0

section .bss

cur_year:    resd 1
cur_month:   resd 1
view_mode:   resb 1
short_title: resb 1
print_only:  resb 1
once_only:   resb 1
use_ansi:    resb 1
has_opt_year: resb 1
has_opt_month: resb 1
opt_year:    resd 1
opt_month:   resd 1

today_year:  resd 1
today_month: resd 1
today_day:   resd 1
today_hour:  resd 1
today_min:   resd 1
today_sec:   resd 1
utc_now:     resq 1
timespec:    resq 2

tz_east:     resq 1
tz_name:     resb 16
tz_fixed:    resb 1          ; 1 = tz_east already resolved for "now"

std_abbr:    resb 16
dst_abbr:    resb 16
std_posix:   resd 1          ; seconds west of UTC
dst_posix:   resd 1
has_dst:     resb 1
rule_start:  resb CalRule_size
rule_end:    resb CalRule_size

out_len:     resq 1
outbuf:      resb OUT_MAX
inbuf:       resb 160
numtmp:      resb 32
yearbuf:     resb 24
yearlinebuf: resb 66
titlebuf:    resb 40
status_msg:  resb 200
status_on:   resb 1
pathbuf:     resb 512
tz_spec:     resb 256
tzbuf:       resb TZ_MAX
tz_len:      resq 1
termios_buf: resb 256
blocks:      resb 3 * 8 * 20

test_count:  resd 1
fail_count:  resd 1

section .text
global _start

; ----------------------------------------------------------------
; Process entry
; ----------------------------------------------------------------

_start:
    cld
    mov rax, [rsp]                  ; argc
    lea rdx, [rsp + 8]              ; argv
    lea rcx, [rdx + rax*8 + 8]      ; envp
    sub rsp, 8                      ; calls need rsp % 16 == 8 before call
    mov rdi, rax
    mov rsi, rdx
    mov rdx, rcx
    call main
    mov edi, eax
    mov eax, SYS_exit
    syscall

; main(argc, argv, envp) -> exit status in eax
main:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    call parse_args
    cmp eax, 1
    je .help
    cmp eax, 2
    je .bad_args
    cmp eax, 3
    je .run_tests
    cmp byte [print_only], 0
    jne .print_only

    call init_today
    call apply_requested_date
    call detect_ansi
    cmp byte [once_only], 0
    jne .show_once
.loop:
    call render
    call flush_out
    call read_line
    test eax, eax
    jz .bye
    call handle_command
    test eax, eax
    jnz .loop
.bye:
    xor eax, eax
    jmp .leave

.show_once:
    call render
    call flush_out
    xor eax, eax
    jmp .leave

.help:
    lea rsi, [usage_text]
    call write_cstr_out
    xor eax, eax
    jmp .leave

.bad_args:
    lea rsi, [usage_text]
    call write_cstr_err
    mov eax, 1
    jmp .leave

.run_tests:
    call run_tests
    jmp .leave

.print_only:
    call apply_requested_date
    mov byte [use_ansi], 0
    call render
    call flush_out
    xor eax, eax

.leave:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------
; Arguments
; eax = 0 ok, 1 help, 2 usage error, 3 self-test
; ----------------------------------------------------------------

parse_args:
    push rbx
    push r12
    mov dword [cur_year], 1970
    mov dword [cur_month], 1
    mov byte [view_mode], VIEW_MONTH
    cmp rbx, 1
    jle .ok
    mov rsi, [r12 + 8]              ; argv[1]
    lea rdi, [word_help_flag]
    call cstr_eq
    test eax, eax
    jnz .help
    mov rsi, [r12 + 8]
    lea rdi, [word_help_flag_s]
    call cstr_eq
    test eax, eax
    jnz .help
    mov rsi, [r12 + 8]
    lea rdi, [word_test_flag]
    call cstr_eq
    test eax, eax
    jnz .tests
    mov rsi, [r12 + 8]
    lea rdi, [word_test_flag_s]
    call cstr_eq
    test eax, eax
    jnz .tests
    mov rsi, [r12 + 8]
    lea rdi, [word_once_flag]
    call cstr_eq
    test eax, eax
    jnz .once
    mov rsi, [r12 + 8]
    lea rdi, [word_once_flag_s]
    call cstr_eq
    test eax, eax
    jnz .once
    mov rsi, [r12 + 8]
    lea rdi, [word_print_flag]
    call cstr_eq
    test eax, eax
    jnz .print
    mov rsi, [r12 + 8]
    lea rdi, [word_print_flag_s]
    call cstr_eq
    test eax, eax
    jz .positional
.print:
    mov byte [print_only], 1
    cmp rbx, 2
    jle .bad                        ; --print needs a year
    mov rsi, [r12 + 16]
    call parse_year
    jc .bad
    cmp byte [rsi], 0
    jne .bad
    mov [opt_year], eax
    mov byte [has_opt_year], 1
    cmp rbx, 3
    je .print_year_only
    cmp rbx, 4
    jne .bad
    mov rsi, [r12 + 24]
    call parse_u32
    jc .bad
    cmp byte [rsi], 0
    jne .bad
    cmp eax, 1
    jb .bad
    cmp eax, 12
    ja .bad
    mov [opt_month], eax
    mov byte [has_opt_month], 1
    jmp .ok
.print_year_only:
    mov byte [view_mode], VIEW_YEAR
    jmp .ok

.once:
    mov byte [once_only], 1
    cmp rbx, 2
    jle .ok                         ; --once with no date: this month
    mov rsi, [r12 + 16]
    call parse_year
    jc .bad
    cmp byte [rsi], 0
    jne .bad
    mov [opt_year], eax
    mov byte [has_opt_year], 1
    cmp rbx, 3
    je .print_year_only
    cmp rbx, 4
    jne .bad
    mov rsi, [r12 + 24]
    call parse_u32
    jc .bad
    cmp byte [rsi], 0
    jne .bad
    cmp eax, 1
    jb .bad
    cmp eax, 12
    ja .bad
    mov [opt_month], eax
    mov byte [has_opt_month], 1
    mov byte [view_mode], VIEW_MONTH
    jmp .ok

.positional:
    mov rsi, [r12 + 8]
    call parse_year
    jc .bad
    cmp byte [rsi], 0
    jne .bad
    mov [opt_year], eax
    mov byte [has_opt_year], 1
    cmp rbx, 2
    je .pos_year
    cmp rbx, 3
    jne .bad
    mov rsi, [r12 + 16]
    call parse_u32
    jc .bad
    cmp byte [rsi], 0
    jne .bad
    cmp eax, 1
    jb .bad
    cmp eax, 12
    ja .bad
    mov [opt_month], eax
    mov byte [has_opt_month], 1
    jmp .ok
.pos_year:
    mov byte [view_mode], VIEW_YEAR
    jmp .ok

.ok:
    xor eax, eax
    jmp .done
.help:
    mov eax, 1
    jmp .done
.tests:
    mov eax, 3
    jmp .done
.bad:
    mov eax, 2
.done:
    pop r12
    pop rbx
    ret

word_help_flag:    db "--help", 0
word_help_flag_s:  db "-h", 0
word_test_flag:    db "--test", 0
word_test_flag_s:  db "-t", 0
word_print_flag:   db "--print", 0
word_print_flag_s: db "-p", 0
word_once_flag:    db "--once", 0
word_once_flag_s:  db "-o", 0

apply_requested_date:
    cmp byte [has_opt_year], 0
    je .keep
    mov eax, [opt_year]
    mov [cur_year], eax
    cmp byte [has_opt_month], 0
    je .year_only
    mov eax, [opt_month]
    mov [cur_month], eax
    mov byte [view_mode], VIEW_MONTH
    ret
.year_only:
    mov byte [view_mode], VIEW_YEAR
.keep:
    ret

; ----------------------------------------------------------------
; Today, from the clock and the local zone
; ----------------------------------------------------------------

init_today:
    mov eax, SYS_clock_gettime
    mov edi, CLOCK_REALTIME
    lea rsi, [timespec]
    syscall
    test rax, rax
    jnz .clock_fail
    mov rax, [timespec]
    mov [utc_now], rax
    mov rdi, r13
    call tz_resolve
    mov rax, [utc_now]
    add rax, [tz_east]
    call split_local
    mov [today_year], eax
    mov [today_month], esi
    mov [today_day], edx
    mov [today_hour], ecx
    mov [today_min], r8d
    mov [today_sec], r9d
    cmp eax, YEAR_MIN
    jl .range_fail
    cmp eax, YEAR_MAX
    jg .range_fail
    mov [cur_year], eax
    mov [cur_month], esi
    mov byte [view_mode], VIEW_MONTH
    ret

.clock_fail:
    lea rsi, [msg_clock]
    call write_cstr_err
    mov edi, 1
    mov eax, SYS_exit
    syscall

.range_fail:
    lea rsi, [msg_range]
    call write_cstr_err
    mov edi, 1
    mov eax, SYS_exit
    syscall

detect_ansi:
    mov eax, SYS_ioctl
    mov edi, STDOUT
    mov esi, TCGETS
    lea rdx, [termios_buf]
    syscall
    test rax, rax
    setz al
    mov [use_ansi], al
    ret

; rax = local unix seconds -> eax year, esi month, edx day,
; ecx hour, r8d minute, r9d second
split_local:
    push rbx
    call floor_div_86400            ; rax days, rdx second-of-day
    mov rbx, rdx
    mov rdi, rax
    call civil_from_days            ; eax year, esi month, edx day
    push rax
    push rsi
    push rdx
    mov rax, rbx
    xor rdx, rdx
    mov rbx, 3600
    div rbx                         ; eax hour, edx rem
    mov ecx, eax
    mov rax, rdx
    xor rdx, rdx
    mov rbx, 60
    div rbx                         ; eax minute, edx second
    mov r8d, eax
    mov r9d, edx
    pop rdx
    pop rsi
    pop rax
    pop rbx
    ret

; ----------------------------------------------------------------
; Calendar math
; ----------------------------------------------------------------

; is_leap(edi = year) -> eax = 1 or 0
is_leap:
    mov eax, edi
    test eax, eax
    jns .astronomical
    inc eax                         ; 1 BCE is astronomical year 0
.astronomical:
    test eax, 3
    jnz .no
    mov r8d, eax
    cdq
    mov ecx, 100
    idiv ecx
    test edx, edx
    jnz .yes
    mov eax, r8d
    cdq
    mov ecx, 400
    idiv ecx
    test edx, edx
    jnz .no
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; days_in_month(edi = year, esi = month 1..12) -> eax
days_in_month:
    push rsi
    cmp esi, 2
    jne .tab
    call is_leap
    movzx ecx, byte [dim_table + 1]
    add eax, ecx                    ; 28 or 29
    pop rsi
    ret
.tab:
    movzx eax, byte [dim_table + rsi - 1]
    pop rsi
    ret

; weekday(edi = year, esi = month, edx = day) -> eax 0=Sunday .. 6=Saturday
; Derive weekdays from the signed Gregorian Unix-day count.
weekday:
    call days_from_civil
    add rax, 4                      ; 1970-01-01 was Thursday
    cqo
    mov ecx, 7
    idiv rcx
    test edx, edx
    jns .positive
    add edx, 7
.positive:
    mov eax, edx
    ret

; days_from_civil(edi = year, esi = month, edx = day) -> rax unix day
; Howard Hinnant era arithmetic with signed, floor-divided 64-bit days.
days_from_civil:
    push rbx
    push r12
    mov ebx, edx                    ; day
    movsxd rax, edi
    test rax, rax
    jns .astronomical
    inc rax
.astronomical:
    cmp esi, 2
    jg .no_dec
    dec rax
.no_dec:
    cqo
    mov ecx, 400
    idiv rcx
    test rdx, rdx
    jns .era_ready
    dec rax
    add rdx, 400
.era_ready:
    mov r12, rax                    ; signed era
    mov r11d, edx                   ; year of era, 0..399
    mov eax, esi
    cmp eax, 2
    jg .mhi
    add eax, 9
    jmp .mdone
.mhi:
    sub eax, 3
.mdone:
    imul eax, 153
    add eax, 2
    xor edx, edx
    mov ecx, 5
    div ecx                         ; (153*m + 2) / 5
    add eax, ebx
    dec eax
    mov r10d, eax                   ; doy
    mov eax, r11d
    imul eax, 365
    mov ecx, r11d
    shr ecx, 2
    add eax, ecx
    mov r8d, eax
    mov eax, r11d
    xor edx, edx
    mov ecx, 100
    div ecx                         ; yoe/100
    sub r8d, eax
    add r8d, r10d                   ; doe
    mov rax, r12
    imul rax, 146097
    mov edx, r8d
    add rax, rdx
    sub rax, 719468
    pop r12
    pop rbx
    ret

; civil_from_days(rdi = unix day) -> eax year, esi month, edx day
civil_from_days:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rax, rdi
    add rax, 719468                 ; signed Gregorian day offset
    cqo
    mov rbx, 146097
    idiv rbx
    test rdx, rdx
    jns .era_ready
    dec rax
    add rdx, 146097
.era_ready:
    mov r12, rax                    ; era
    mov r13, rdx                    ; doe
    mov rax, r13
    xor rdx, rdx
    mov rbx, 1460
    div rbx
    mov r14, rax                    ; doe/1460
    mov rax, r13
    xor rdx, rdx
    mov rbx, 36524
    div rbx
    mov r15, rax                    ; doe/36524
    mov rax, r13
    xor rdx, rdx
    mov rbx, 146096
    div rbx
    mov r8, rax                     ; doe/146096
    mov rax, r13
    sub rax, r14
    add rax, r15
    sub rax, r8
    xor rdx, rdx
    mov rbx, 365
    div rbx
    mov r14, rax                    ; yoe
    imul r12, 400
    add r12, r14                    ; tentative year
    mov rax, r14
    imul rax, 365
    mov rbx, r14
    shr rbx, 2
    add rax, rbx
    mov r8, rax
    mov rax, r14
    xor rdx, rdx
    mov rbx, 100
    div rbx                         ; yoe/100
    sub r8, rax
    mov rax, r13
    sub rax, r8                     ; doy
    mov r13, rax
    imul rax, 5
    add rax, 2
    xor rdx, rdx
    mov rbx, 153
    div rbx
    mov r15, rax                    ; mp
    imul rax, 153
    add rax, 2
    xor rdx, rdx
    mov rbx, 5
    div rbx                         ; (153*mp+2)/5
    mov rcx, r13
    sub rcx, rax
    inc rcx                         ; day
    cmp r15, 10
    jl .low
    mov rdx, r15
    sub rdx, 9
    jmp .gotm
.low:
    mov rdx, r15
    add rdx, 3
.gotm:
    cmp rdx, 2
    jg .noy
    inc r12
.noy:
    mov eax, r12d
    test eax, eax
    jg .civil_year
    dec eax                         ; skip historical year zero
.civil_year:
    mov esi, edx
    mov edx, ecx
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; floor_div_86400: rax = seconds -> rax = days, rdx = second of day (0..86399)
floor_div_86400:
    mov rcx, rax
    cqo
    mov rbx, 86400
    idiv rbx
    test rcx, rcx
    jns .ok
    test rdx, rdx
    jz .ok
    dec rax
    add rdx, 86400
.ok:
    ret

; add_months(edi = year, esi = month, edx = delta months)
; success: eax = year, ecx = month, carry clear
; failure: carry set, the date would leave years +/-1..2147483646 (no zero)
add_months:
    push rbx
    movsxd rax, edi
    test rax, rax
    jns .astronomical
    inc rax
.astronomical:
    imul rax, 12
    mov ecx, esi
    dec ecx
    add rax, rcx
    movsxd rcx, edx
    add rax, rcx
    cqo
    mov ebx, 12
    idiv rbx
    test rdx, rdx
    jns .normed
    dec rax
    add rdx, 12
.normed:
    test rax, rax
    jg .civil_year
    dec rax
.civil_year:
    cmp rax, YEAR_MIN
    jl .bad
    cmp rax, YEAR_MAX
    jg .bad
    lea ecx, [rdx + 1]
    pop rbx
    clc
    ret
.bad:
    pop rbx
    stc
    ret

; ----------------------------------------------------------------
; Timezone
; ----------------------------------------------------------------

; tz_resolve(rdi = envp). Sets tz_east and tz_name for utc_now.
tz_resolve:
    push rbx
    push r12
    mov rbx, rdi
    call find_env_tz
    test rax, rax
    jz .from_local
    cmp byte [rax], 0
    je .use_utc                     ; an empty TZ means UTC
    mov rsi, rax
    cmp byte [rsi], ':'
    jne .copied
    inc rsi
.copied:
    lea rdi, [tz_spec]
    mov ecx, 255
    call copy_cap
    mov rsi, rax
    lea rbx, [tz_spec]
    call spec_has_slash
    test eax, eax
    jnz .as_file
    call parse_posix_spec
    test eax, eax
    jnz .posix_ok
.as_file:
    lea rsi, [tz_spec]
    call load_zone_named
    test eax, eax
    jnz .done
    jmp .use_utc_msg

.posix_ok:
    mov rdi, [utc_now]
    call posix_offset_at
    mov [tz_east], rax
    jmp .done

.from_local:
    lea rsi, [path_local]
    call tz_load_path
    test eax, eax
    jnz .done
.use_utc_msg:
    lea rsi, [msg_tz_utc]
    call set_status
.use_utc:
    mov qword [tz_east], 0
    lea rsi, [abbr_utc]
    lea rdi, [tz_name]
    call copy_abbr
.done:
    pop r12
    pop rbx
    ret

; find TZ= in envp (rbx). rax = pointer after "TZ=", or 0.
find_env_tz:
    push rbx
.scan:
    mov rsi, [rbx]
    test rsi, rsi
    jz .none
    cmp word [rsi], "TZ"
    jne .next
    cmp byte [rsi + 2], '='
    jne .next
    lea rax, [rsi + 3]
    pop rbx
    ret
.next:
    add rbx, 8
    jmp .scan
.none:
    xor eax, eax
    pop rbx
    ret

; find an env var named by rsi ("TZDIR" without equals) -> rax value or 0
; rbx is not used; walks the saved envp in r13, which main keeps.
find_env_name:
    push rbx
    push r12
    mov r12, rsi
    mov rbx, r13
.scan:
    mov rsi, [rbx]
    test rsi, rsi
    jz .none
    mov rdi, r12
.cmp:
    mov al, [rdi]
    test al, al
    jz .checkeq
    cmp al, [rsi]
    jne .next
    inc rdi
    inc rsi
    jmp .cmp
.checkeq:
    cmp byte [rsi], '='
    jne .next
    lea rax, [rsi + 1]
    jmp .out
.next:
    add rbx, 8
    jmp .scan
.none:
    xor eax, eax
.out:
    pop r12
    pop rbx
    ret

spec_has_slash:
    push rbx
    mov rbx, rbx
    ; rbx already points at tz_spec when called from tz_resolve. Use rax?
    ; Caller left the string in tz_spec. Scan tz_spec.
    lea rbx, [tz_spec]
.l:
    mov al, [rbx]
    test al, al
    jz .no
    cmp al, '/'
    je .yes
    inc rbx
    jmp .l
.yes:
    mov eax, 1
    pop rbx
    ret
.no:
    xor eax, eax
    pop rbx
    ret

; load_zone_named(rsi = name). Absolute names are opened as given.
; Other names are TZDIR/name, or /usr/share/zoneinfo/name.
load_zone_named:
    push rbx
    mov rbx, rsi
    cmp byte [rbx], '/'
    je .abs
    lea rsi, [env_tzdir]
    call find_env_name
    test rax, rax
    jz .default_dir
    cmp byte [rax], 0
    jne .have_dir
.default_dir:
    lea rax, [default_tzdir]
.have_dir:
    lea rdi, [pathbuf]
    mov rsi, rax
    call copy_cstr_to
    ; rdi is at the NUL. add a slash if needed.
    cmp rdi, pathbuf
    je .add_slash
    cmp byte [rdi - 1], '/'
    je .name
.add_slash:
    mov byte [rdi], '/'
    inc rdi
.name:
    mov rsi, rbx
    call copy_cstr_to
    lea rsi, [pathbuf]
    call tz_load_path
    pop rbx
    ret
.abs:
    mov rsi, rbx
    call tz_load_path
    pop rbx
    ret

env_tzdir: db "TZDIR", 0

; tz_load_path(rsi = path) -> eax 1 and tz_east/tz_name set, or eax 0
tz_load_path:
    push rbx
    mov rdi, rsi
    mov eax, SYS_open
    xor esi, esi
    xor edx, edx
    syscall
    cmp rax, 0
    jl .fail
    mov rbx, rax
    xor r8, r8                      ; total
.read:
    mov eax, SYS_read
    mov rdi, rbx
    lea rsi, [tzbuf]
    add rsi, r8
    mov rdx, TZ_MAX
    sub rdx, r8
    test rdx, rdx
    jz .full
    syscall
    cmp rax, 0
    jl .read_fail
    jz .eof
    add r8, rax
    jmp .read
.full:
.eof:
    mov [tz_len], r8
    mov eax, SYS_close
    mov rdi, rbx
    syscall
    cmp r8, 44
    jb .fail
    mov rdi, [utc_now]
    call tzif_offset_at
    test eax, eax
    jz .fail
    mov eax, 1
    pop rbx
    ret
.read_fail:
    mov eax, SYS_close
    mov rdi, rbx
    syscall
.fail:
    xor eax, eax
    pop rbx
    ret

; tzif_offset_at(rdi = utc seconds). On success sets tz_east and tz_name
; and returns eax = 1. The file bytes are in tzbuf, length tz_len.
tzif_offset_at:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi                    ; utc
    lea rbx, [tzbuf]
    cmp dword [rbx], "TZif"
    jne .fail
    mov r13, rbx
    call tzif_read_counts           ; fills count slots, rbx still at header
    lea r14, [rbx + 44]             ; v1 data
    mov al, [rbx + 4]
    cmp al, '2'
    jb .use_this
    call tzif_skip_v1
    jc .fail
    mov rbx, rax                    ; v2 header
    mov r15, [tz_len]
    lea rcx, [tzbuf]
    add rcx, r15
    lea rdx, [rbx + 44]
    cmp rdx, rcx
    ja .fail
    cmp dword [rbx], "TZif"
    jne .fail
    mov r13, rbx
    call tzif_read_counts
    lea r14, [rbx + 44]
    mov byte [tz_wide], 1
    jmp .lookup
.use_this:
    mov byte [tz_wide], 0
.lookup:
    mov rdi, r12
    mov rsi, r14
    call tzif_lookup
    jmp .out
.fail:
    xor eax, eax
.out:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

section .bss
tz_timecnt:  resd 1
tz_typecnt:  resd 1
tz_charcnt:  resd 1
tz_leapcnt:  resd 1
tz_stdcnt:   resd 1
tz_gmtcnt:   resd 1
tz_wide:     resb 1
section .text

; rbx = header. Stores the six counts.
tzif_read_counts:
    push rsi
    lea rsi, [rbx + 20]
    call read_be32
    mov [tz_gmtcnt], eax
    add rsi, 4
    call read_be32
    mov [tz_stdcnt], eax
    add rsi, 4
    call read_be32
    mov [tz_leapcnt], eax
    add rsi, 4
    call read_be32
    mov [tz_timecnt], eax
    add rsi, 4
    call read_be32
    mov [tz_typecnt], eax
    add rsi, 4
    call read_be32
    mov [tz_charcnt], eax
    pop rsi
    ret

; r14 = v1 data, counts are the v1 counts. rax = pointer to the next header.
; v1 layout: timecnt*4 times, timecnt indices, typecnt*6 info, chars,
; leapcnt*8, ttisstdcnt flags, ttisutcnt flags.
tzif_skip_v1:
    mov eax, [tz_timecnt]
    imul eax, 5
    mov ecx, [tz_typecnt]
    imul ecx, 6
    add eax, ecx
    add eax, [tz_charcnt]
    mov ecx, [tz_leapcnt]
    imul ecx, 8
    add eax, ecx
    add eax, [tz_stdcnt]
    add eax, [tz_gmtcnt]
    lea rax, [r14 + rax]
    lea rcx, [tzbuf]
    add rcx, [tz_len]
    cmp rax, rcx
    ja .bad
    clc
    ret
.bad:
    stc
    ret

; read_be32(rsi) -> eax, does not advance rsi
read_be32:
    mov eax, [rsi]
    bswap eax
    ret

; Lookup the type in effect at rdi (utc). rsi = start of transition data.
; Time width is tz_wide (0 = 4 bytes, 1 = 8 bytes).
tzif_lookup:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi                    ; utc
    mov r13, rsi                    ; times
    mov ecx, [tz_timecnt]
    mov r15d, -1                    ; best index
    xor r14d, r14d                  ; i
    test ecx, ecx
    jz .no_trans
.scan:
    cmp r14d, ecx
    jge .picked
    mov rsi, r13
    cmp byte [tz_wide], 0
    jne .wide
    mov eax, [rsi + r14*4]
    bswap eax
    movsxd rax, eax
    jmp .cmp
.wide:
    mov rax, [rsi + r14*8]
    bswap rax
.cmp:
    cmp rax, r12
    jg .picked                      ; later transitions are too new
    mov r15d, r14d
    inc r14d
    jmp .scan
.picked:
    mov eax, [tz_timecnt]
    cmp byte [tz_wide], 0
    jne .idx_wide
    lea rbx, [r13 + rax*4]          ; indices
    jmp .have_idx
.idx_wide:
    lea rbx, [r13 + rax*8]
.have_idx:
    cmp r15d, 0
    jl .before
    movzx eax, byte [rbx + r15]
    jmp .got_type
.before:
    ; No transition has been reached. Use the first standard-time type.
    mov ecx, [tz_timecnt]
    lea rsi, [rbx + rcx]            ; ttinfo array
    xor ecx, ecx
    mov edx, [tz_typecnt]
.fs:
    cmp ecx, edx
    jge .type0
    imul r8d, ecx, 6
    cmp byte [rsi + r8 + 4], 0      ; isdst == 0
    je .use_std
    inc ecx
    jmp .fs
.use_std:
    mov eax, ecx
    jmp .got_type
.type0:
    xor eax, eax
.got_type:
    cmp eax, [tz_typecnt]
    jae .bad_type
    mov ecx, [tz_timecnt]
    lea rsi, [rbx + rcx]            ; ttinfo
    imul edx, eax, 6
    add rsi, rdx
    mov eax, [rsi]
    bswap eax
    movsxd rax, eax
    mov [tz_east], rax
    movzx eax, byte [rsi + 5]       ; desigidx
    mov ecx, [tz_typecnt]
    imul ecx, 6
    lea rdi, [rbx]
    mov r8d, [tz_timecnt]
    add rdi, r8
    add rdi, rcx                    ; char array
    add rdi, rax
    lea rsi, [tz_name]
    ; rdi is the abbreviation. copy_abbr wants rsi=src, rdi=dest.
    mov rsi, rdi
    lea rdi, [tz_name]
    call copy_abbr
    mov eax, 1
    jmp .leave
.bad_type:
    xor eax, eax
.leave:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.no_trans:
    mov r15d, -1
    mov ecx, [tz_timecnt]
    cmp byte [tz_wide], 0
    jne .nt_wide
    lea rbx, [r13 + rcx*4]
    jmp .before
.nt_wide:
    lea rbx, [r13 + rcx*8]
    jmp .before

; copy_abbr(rsi = src, rdi = dest 16 bytes). Stops at NUL or 15 chars.
copy_abbr:
    push rcx
    xor ecx, ecx
.l:
    cmp ecx, 15
    jge .z
    mov al, [rsi + rcx]
    test al, al
    jz .z
    mov [rdi + rcx], al
    inc ecx
    jmp .l
.z:
    mov byte [rdi + rcx], 0
    pop rcx
    ret

; copy_cstr_to: rsi = src, rdi = dest. Advances rdi to the NUL it writes.
; Stops early if dest would pass pathbuf+511.
copy_cstr_to:
.l:
    mov al, [rsi]
    lea rcx, [pathbuf + 511]
    cmp rdi, rcx
    jae .stop
    mov [rdi], al
    inc rdi
    test al, al
    jz .done
    inc rsi
    jmp .l
.stop:
    mov byte [rdi], 0
.done:
    dec rdi                         ; point at the NUL when we stored one
    cmp byte [rdi], 0
    je .ret
    mov byte [rdi], 0
.ret:
    ret

; copy_cap(rsi = src, rdi = dest, ecx = max). Always NUL-terminates.
; rax = dest.
copy_cap:
    mov rax, rdi
    push rcx
.l:
    test ecx, ecx
    jz .z
    mov dl, [rsi]
    mov [rdi], dl
    test dl, dl
    jz .out
    inc rsi
    inc rdi
    dec ecx
    jmp .l
.z:
    mov byte [rdi], 0
.out:
    pop rcx
    ret

; ----------------------------------------------------------------
; POSIX TZ strings
; ----------------------------------------------------------------

; parse_posix_spec: string is tz_spec. eax = 1 if the whole string is a
; POSIX zone. Fills std_abbr, dst_abbr, std_posix, dst_posix, rules.
parse_posix_spec:
    push rbx
    push r12
    lea rbx, [tz_spec]
    mov byte [has_dst], 0
    mov dword [std_posix], 0
    mov dword [dst_posix], 0
    lea rdi, [std_abbr]
    call clear16
    lea rdi, [dst_abbr]
    call clear16
    lea rdi, [std_abbr]
    call parse_tzname
    jc .no
    call parse_offset_field
    jc .no
    mov [std_posix], eax
    mov al, [rbx]
    test al, al
    jz .yes                         ; fixed offset, no DST
    cmp al, '<'
    je .dstname
    cmp al, 'A'
    jb .maybe_comma
    cmp al, 'Z'
    jbe .dstname
    cmp al, 'a'
    jb .maybe_comma
    cmp al, 'z'
    jbe .dstname
.maybe_comma:
    cmp al, ','
    je .no                          ; rules require a DST name
    jmp .no
.dstname:
    mov byte [has_dst], 1
    lea rdi, [dst_abbr]
    call parse_tzname
    jc .no
    mov al, [rbx]
    cmp al, '+'
    je .dstoff
    cmp al, '-'
    je .dstoff
    cmp al, '0'
    jb .default_dst
    cmp al, '9'
    ja .default_dst
.dstoff:
    call parse_offset_field
    jc .no
    mov [dst_posix], eax
    jmp .rules
.default_dst:
    mov eax, [std_posix]
    sub eax, 3600                   ; one hour east of standard time
    mov [dst_posix], eax
.rules:
    mov al, [rbx]
    test al, al
    jz .default_rules
    cmp al, ','
    jne .no
    inc rbx
    lea rdi, [rule_start]
    call parse_rule
    jc .no
    cmp byte [rbx], ','
    jne .no
    inc rbx
    lea rdi, [rule_end]
    call parse_rule
    jc .no
    cmp byte [rbx], 0
    jne .no
    jmp .yes
.default_rules:
    ; POSIX leaves this case up to the implementation. Use the common
    ; U.S. default, evaluated in local time: second Sunday in March at
    ; 02:00, through first Sunday in November at 02:00.
    lea rdi, [rule_start]
    mov byte [rdi + CalRule.kind], RULE_M
    mov byte [rdi + CalRule.month], 3
    mov byte [rdi + CalRule.week], 2
    mov byte [rdi + CalRule.wday], 0
    mov dword [rdi + CalRule.time], 7200
    lea rdi, [rule_end]
    mov byte [rdi + CalRule.kind], RULE_M
    mov byte [rdi + CalRule.month], 11
    mov byte [rdi + CalRule.week], 1
    mov byte [rdi + CalRule.wday], 0
    mov dword [rdi + CalRule.time], 7200
.yes:
    mov eax, 1
    pop r12
    pop rbx
    ret
.no:
    xor eax, eax
    pop r12
    pop rbx
    ret

clear16:
    push rcx
    xor ecx, ecx
.l:
    mov byte [rdi + rcx], 0
    inc ecx
    cmp ecx, 16
    jb .l
    pop rcx
    ret

; parse_tzname: rbx = input, rdi = 16-byte dest. Advances rbx.
parse_tzname:
    push r12
    mov r12, rdi
    call clear16
    cmp byte [rbx], '<'
    jne .alpha
    inc rbx
    xor ecx, ecx
.q:
    mov al, [rbx]
    test al, al
    jz .bad
    cmp al, '>'
    je .qend
    cmp ecx, 15
    jge .skipq
    mov [r12 + rcx], al
.skipq:
    inc ecx
    inc rbx
    jmp .q
.qend:
    inc rbx
    cmp ecx, 3
    jb .bad
    jmp .ok
.alpha:
    xor ecx, ecx
.a:
    mov al, [rbx]
    cmp al, 'A'
    jb .aend
    cmp al, 'Z'
    jbe .take
    cmp al, 'a'
    jb .aend
    cmp al, 'z'
    ja .aend
.take:
    cmp ecx, 15
    jge .skipa
    mov [r12 + rcx], al
.skipa:
    inc ecx
    inc rbx
    jmp .a
.aend:
    cmp ecx, 3
    jb .bad
.ok:
    clc
    pop r12
    ret
.bad:
    stc
    pop r12
    ret

; parse_offset_field: rbx at [+|-]hh[:mm[:ss]]. eax = signed seconds,
; positive meaning west. Advances rbx.
parse_offset_field:
    push r12
    mov r12d, 1
    cmp byte [rbx], '+'
    je .sign
    cmp byte [rbx], '-'
    jne .num
    mov r12d, -1
.sign:
    inc rbx
.num:
    call parse_uint_rbx
    jc .bad
    cmp eax, 167
    ja .bad
    imul eax, 3600
    mov r8d, eax
    cmp byte [rbx], ':'
    jne .signed
    inc rbx
    call parse_uint_rbx
    jc .bad
    cmp eax, 59
    ja .bad
    imul eax, 60
    add r8d, eax
    cmp byte [rbx], ':'
    jne .signed
    inc rbx
    call parse_uint_rbx
    jc .bad
    cmp eax, 59
    ja .bad
    add r8d, eax
.signed:
    mov eax, r8d
    imul eax, r12d
    clc
    pop r12
    ret
.bad:
    stc
    pop r12
    ret

; parse_uint_rbx: decimal at rbx. eax = value, carry if none or too large.
parse_uint_rbx:
    xor eax, eax
    xor ecx, ecx
.l:
    mov dl, [rbx]
    cmp dl, '0'
    jb .end
    cmp dl, '9'
    ja .end
    imul eax, 10
    sub dl, '0'
    movzx edx, dl
    add eax, edx
    inc rbx
    inc ecx
    cmp eax, 10000000
    ja .bad
    jmp .l
.end:
    test ecx, ecx
    jz .bad
    clc
    ret
.bad:
    stc
    ret

; parse_rule: rbx at a rule, rdi = CalRule. Advances rbx past an optional /time.
parse_rule:
    push r12
    mov r12, rdi
    mov byte [r12 + CalRule.kind], 0
    mov dword [r12 + CalRule.time], 7200
    mov al, [rbx]
    cmp al, 'M'
    je .m
    cmp al, 'J'
    je .j
    cmp al, '0'
    jb .bad
    cmp al, '9'
    ja .bad
    call parse_uint_rbx
    jc .bad
    cmp eax, 365
    ja .bad
    mov byte [r12 + CalRule.kind], RULE_D
    mov [r12 + CalRule.yday], eax
    jmp .time
.j:
    inc rbx
    call parse_uint_rbx
    jc .bad
    cmp eax, 1
    jb .bad
    cmp eax, 365
    ja .bad
    mov byte [r12 + CalRule.kind], RULE_J
    mov [r12 + CalRule.yday], eax
    jmp .time
.m:
    inc rbx
    call parse_uint_rbx
    jc .bad
    cmp eax, 1
    jb .bad
    cmp eax, 12
    ja .bad
    mov byte [r12 + CalRule.month], al
    cmp byte [rbx], '.'
    jne .bad
    inc rbx
    call parse_uint_rbx
    jc .bad
    cmp eax, 1
    jb .bad
    cmp eax, 5
    ja .bad
    mov byte [r12 + CalRule.week], al
    cmp byte [rbx], '.'
    jne .bad
    inc rbx
    call parse_uint_rbx
    jc .bad
    cmp eax, 6
    ja .bad
    mov byte [r12 + CalRule.wday], al
    mov byte [r12 + CalRule.kind], RULE_M
.time:
    cmp byte [rbx], '/'
    jne .ok
    inc rbx
    call parse_offset_field
    jc .bad
    mov [r12 + CalRule.time], eax
.ok:
    clc
    pop r12
    ret
.bad:
    stc
    pop r12
    ret

; posix_offset_at(rdi = utc) -> rax seconds east, and tz_name filled.
posix_offset_at:
    push rbx
    push r12
    push r13
    push r14
    cmp byte [has_dst], 0
    jne .dst
    mov eax, [std_posix]
    neg eax
    movsxd rax, eax
    lea rsi, [std_abbr]
    jmp .store
.dst:
    mov r12, rdi
    mov rax, r12
    call civil_year_of
    mov r13d, eax                   ; year of the UTC instant
    mov edi, r13d
    mov rsi, r12
    call dst_active
    mov r14d, eax
    call offset_from_flag
    mov rbx, rax
    add rax, r12                    ; local seconds
    call civil_year_of
    cmp eax, r13d
    je .use
    mov edi, eax
    mov rsi, r12
    call dst_active
    mov r14d, eax
    call offset_from_flag
    mov rbx, rax
.use:
    mov rax, rbx
    lea rsi, [std_abbr]
    test r14d, r14d
    jz .store
    lea rsi, [dst_abbr]
.store:
    push rax
    lea rdi, [tz_name]
    call copy_abbr
    pop rax
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

offset_from_flag:
    test r14d, r14d
    jnz .d
    mov eax, [std_posix]
    neg eax
    movsxd rax, eax
    ret
.d:
    mov eax, [dst_posix]
    neg eax
    movsxd rax, eax
    ret

; civil_year_of(rax = unix seconds) -> eax year
civil_year_of:
    push rsi
    push rdx
    push rcx
    push r8
    push r9
    call split_local
    pop r9
    pop r8
    pop rcx
    pop rdx
    pop rsi
    ret

; dst_active(edi = year, rsi = utc) -> eax 1 or 0
dst_active:
    push rbx
    push r12
    push r13
    push r14
    mov r14d, edi                   ; the year has to be reloaded; calls clobber edi
    mov r12, rsi
    mov edi, r14d
    mov esi, [std_posix]
    lea rdx, [rule_start]
    call rule_to_utc
    mov rbx, rax                    ; start
    mov edi, r14d
    mov esi, [dst_posix]
    lea rdx, [rule_end]
    call rule_to_utc
    mov r13, rax                    ; end
    cmp rbx, r13
    jge .south
    cmp r12, rbx
    jl .off
    cmp r12, r13
    jge .off
    jmp .on
.south:
    cmp r12, rbx
    jge .on
    cmp r12, r13
    jl .on
.off:
    xor eax, eax
    jmp .out
.on:
    mov eax, 1
.out:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; rule_to_utc(edi = year, esi = posix seconds west, rdx = rule) -> rax utc
rule_to_utc:
    push rbx
    push r12
    push r13
    push r14
    mov r12d, edi
    mov r13d, esi
    mov r14, rdx
    mov edi, r12d
    mov rsi, r14
    call rule_to_md                 ; eax month, edx day
    mov edi, r12d
    mov esi, eax
    call days_from_civil
    imul rax, 86400
    movsxd rcx, dword [r14 + CalRule.time]
    add rax, rcx
    movsxd rcx, r13d
    add rax, rcx
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; rule_to_md(edi = year, rsi = rule) -> eax month, edx day
rule_to_md:
    push rbx
    push r12
    push r13
    mov r12d, edi
    mov rbx, rsi
    mov al, [rbx + CalRule.kind]
    cmp al, RULE_M
    je .month_rule
    cmp al, RULE_J
    je .julian
    ; day-of-year counted from 0, February 29 included
    mov esi, [rbx + CalRule.yday]
    inc esi
    mov edi, r12d
    call doy_to_md
    jmp .out
.julian:
    mov esi, [rbx + CalRule.yday]   ; 1..365, February 29 does not count
    mov edi, r12d
    call is_leap
    test eax, eax
    jz .jconv
    cmp esi, 59
    jbe .jconv
    inc esi                         ; past February 29, so the calendar day shifts
.jconv:
    mov edi, r12d
    call doy_to_md
    jmp .out
.month_rule:
    movzx esi, byte [rbx + CalRule.month]
    mov edi, r12d
    mov edx, 1
    call weekday                    ; eax = weekday of the 1st
    movzx ecx, byte [rbx + CalRule.wday]
    sub ecx, eax
    add ecx, 7
    xor edx, edx
    mov eax, ecx
    mov ecx, 7
    div ecx                         ; edx = (wday - first + 7) mod 7
    movzx eax, byte [rbx + CalRule.week]
    dec eax
    imul eax, 7
    add eax, edx
    inc eax                         ; day of month
    movzx esi, byte [rbx + CalRule.month]
    mov edi, r12d
    mov r13d, eax
    call days_in_month
    cmp byte [rbx + CalRule.week], 5
    jne .keep
    cmp r13d, eax
    jbe .keep
    sub r13d, 7
.keep:
    movzx eax, byte [rbx + CalRule.month]
    mov edx, r13d
.out:
    pop r13
    pop r12
    pop rbx
    ret

; doy_to_md(edi = year, esi = day of year, 1-based, leap day counts)
; -> eax month, edx day
doy_to_md:
    push rbx
    push r12
    push r13
    mov r12d, edi
    mov r13d, esi
    mov ebx, 1
.loop:
    mov edi, r12d
    mov esi, ebx
    call days_in_month
    cmp r13d, eax
    jbe .here
    sub r13d, eax
    inc ebx
    cmp ebx, 12
    jbe .loop
.here:
    mov eax, ebx
    mov edx, r13d
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------
; Drawing
; ----------------------------------------------------------------

render:
    mov qword [out_len], 0
    cmp byte [print_only], 0
    jne .grid
    cmp byte [use_ansi], 0
    je .banner
    lea rsi, [ansi_clear]
    call append_cstr
.banner:
    cmp byte [use_ansi], 0
    je .plain_title
    lea rsi, [ansi_bold]
    call append_cstr
.plain_title:
    lea rsi, [banner_title]
    call append_cstr
    cmp byte [use_ansi], 0
    je .sub
    lea rsi, [ansi_reset]
    call append_cstr
.sub:
    lea rsi, [banner_sub]
    call append_cstr
    cmp byte [view_mode], VIEW_HELP
    je .help
.grid:
    cmp byte [view_mode], VIEW_YEAR
    je .year
    mov edi, [cur_year]
    mov esi, [cur_month]
    lea rdx, [blocks]
    call render_month_block
    mov edi, [cur_year]
    mov esi, [cur_month]
    lea rsi, [blocks]
    ; edi/esi still hold year/month; append_month_lines wants them
    mov edi, [cur_year]
    mov esi, [cur_month]
    lea rdx, [blocks]
    call append_month_lines
    jmp .after_grid
.year:
    call render_year_view
.after_grid:
    cmp byte [print_only], 0
    jne .done
    call append_footer
    cmp byte [once_only], 0
    jne .status
    lea rsi, [hint_text]
    call append_cstr
.status:
    cmp byte [status_on], 0
    je .prompt
    lea rsi, [status_msg]
    call append_cstr
    mov al, 10
    call append_char
    mov byte [status_on], 0
.prompt:
    cmp byte [once_only], 0
    jne .done
    lea rsi, [prompt_text]
    call append_cstr
.done:
    ret
.help:
    lea rsi, [help_text]
    call append_cstr
    jmp .after_grid

; render_month_block(edi=year, esi=month, rdx=160 byte dest)
render_month_block:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    mov r12, rdx
    mov r13d, edi
    mov r14d, esi
    mov rdi, r12
    mov al, ' '
    mov ecx, 160
    rep stosb
    cmp byte [short_title], 0
    jne .name_only
    mov edi, r13d
    mov esi, r14d
    call format_month_title         ; "Month YYYY" in titlebuf
    jmp .center_title
.name_only:
    mov edi, r14d
    call lookup_month               ; rsi = name, eax = length
    lea rdi, [titlebuf]
    mov ecx, eax
    rep movsb
    mov byte [rdi], 0
.center_title:
    mov rdi, r12
    mov ecx, 20
    lea rsi, [titlebuf]
    call center_into
    lea rdi, [r12 + 20]
    lea rsi, [dow_header]
    mov ecx, 20
    rep movsb
    mov edi, r13d
    mov esi, r14d
    mov edx, 1
    call weekday
    mov r15d, eax                   ; weekday of the 1st
    mov edi, r13d
    mov esi, r14d
    call days_in_month
    mov ebx, eax                    ; dim
    xor r8d, r8d                    ; week
.weeks:
    cmp r8d, 6
    jge .built
    xor r9d, r9d                    ; column
.cols:
    cmp r9d, 7
    jge .next_week
    mov eax, r8d
    imul eax, 7
    add eax, r9d
    sub eax, r15d
    inc eax                         ; day, or < 1, or > dim
    cmp eax, 1
    jl .skip
    cmp eax, ebx
    jg .skip
    mov ecx, r8d
    add ecx, 2
    imul ecx, 20
    mov edx, r9d
    imul edx, 3
    add ecx, edx
    lea rdi, [r12 + rcx]
    call store_2digit
.skip:
    inc r9d
    jmp .cols
.next_week:
    inc r8d
    jmp .weeks
.built:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; store_2digit(eax = day 1..99, rdi = dest of 2 bytes)
store_2digit:
    cmp eax, 10
    jae .two
    mov byte [rdi], ' '
    add al, '0'
    mov [rdi + 1], al
    ret
.two:
    mov ecx, 10
    xor edx, edx
    div ecx
    add al, '0'
    add dl, '0'
    mov [rdi], al
    mov [rdi + 1], dl
    ret

; append the 8 lines of a month block. edi=year, esi=month, rdx=block.
; Highlights today when month view is on a terminal.
append_month_lines:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdx
    mov r13d, edi
    mov r14d, esi
    mov r15d, -1
    cmp byte [print_only], 0
    jne .lines
    cmp byte [use_ansi], 0
    je .lines
    cmp r13d, [today_year]
    jne .lines
    cmp r14d, [today_month]
    jne .lines
    mov edi, r13d
    mov esi, r14d
    mov edx, 1
    call weekday
    mov ecx, [today_day]
    dec ecx
    add ecx, eax                    ; slot
    mov r15d, ecx
.lines:
    xor ebx, ebx
    mov edi, r13d
    mov esi, r14d
    call format_month_title
    cmp eax, 20
    jbe .one
    lea rsi, [titlebuf]
    call append_cstr
    mov al, 10
    call append_char
    inc ebx
.one:
    cmp ebx, 8
    jge .out
    mov eax, ebx
    imul eax, 20
    lea rsi, [r12 + rax]
    mov edi, -1
    cmp ebx, 2
    jb .emit
    cmp r15d, 0
    jl .emit
    mov eax, r15d
    xor edx, edx
    mov ecx, 7
    div ecx                         ; eax week, edx col
    add eax, 2
    cmp eax, ebx
    jne .emit
    mov edi, edx                    ; highlight this column
.emit:
    mov ecx, 20
    call append_fixed_highlight
    mov al, 10
    call append_char
    inc ebx
    jmp .one
.out:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; append ecx bytes at rsi. edi = column to reverse, or -1.
; A highlighted column occupies bytes col*3 and col*3+1.
append_fixed_highlight:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13d, ecx
    mov ebx, edi
    xor r8d, r8d
.l:
    cmp r8d, r13d
    jge .out
    cmp ebx, 0
    jl .plain
    mov eax, ebx
    imul eax, 3
    cmp r8d, eax
    jne .plain
    lea rsi, [ansi_reverse]
    call append_cstr
    mov al, [r12 + r8]
    call append_char
    mov al, [r12 + r8 + 1]
    call append_char
    lea rsi, [ansi_reset]
    call append_cstr
    add r8d, 2
    jmp .l
.plain:
    mov al, [r12 + r8]
    call append_char
    inc r8d
    jmp .l
.out:
    pop r13
    pop r12
    pop rbx
    ret

render_year_view:
    push rbx
    push r12
    mov byte [short_title], 1
    mov eax, [cur_year]
    call append_year_banner
    mov al, 10
    call append_char
    xor ebx, ebx                    ; quarter 0..3
.q:
    cmp ebx, 4
    jge .out
    mov eax, ebx
    imul eax, 3
    inc eax                         ; first month of the row
    xor r12d, r12d
.m:
    cmp r12d, 3
    jge .rows
    mov edi, [cur_year]
    mov esi, eax
    add esi, r12d
    imul edx, r12d, 160
    lea rdx, [blocks + rdx]
    push rax
    call render_month_block
    pop rax
    inc r12d
    jmp .m
.rows:
    xor r12d, r12d                  ; line
.line:
    cmp r12d, 8
    jge .nextq
    xor ecx, ecx
.piece:
    cmp ecx, 3
    jge .nl
    test ecx, ecx
    jz .nospc
    push rcx
    mov al, ' '
    call append_char
    mov al, ' '
    call append_char
    mov al, ' '
    call append_char
    pop rcx
.nospc:
    push rcx
    imul eax, ecx, 160
    mov edx, r12d
    imul edx, 20
    add eax, edx
    lea rsi, [blocks + rax]
    mov ecx, 20
    mov edi, -1
    call append_fixed_highlight
    pop rcx
    inc ecx
    jmp .piece
.nl:
    mov al, 10
    call append_char
    inc r12d
    jmp .line
.nextq:
    inc ebx
    jmp .q
.out:
    mov byte [short_title], 0
    pop r12
    pop rbx
    ret

; Center the signed year label in 66 columns.
append_year_banner:
    mov edi, eax
    call format_year
    lea rdi, [yearlinebuf]
    mov ecx, 66
    call center_into
    lea rsi, [yearlinebuf]
    mov ecx, 66
    call append_n
    mov al, 10
    call append_char
    ret

append_footer:
    mov al, 10
    call append_char
    lea rsi, [label_today]
    call append_cstr
    mov edi, [today_year]
    mov esi, [today_month]
    mov edx, [today_day]
    call weekday
    mov edi, eax
    call append_wday_name
    lea rsi, [comma_space]
    call append_cstr
    mov edi, [today_day]
    call append_u32
    mov al, ' '
    call append_char
    mov esi, [today_month]
    call append_month_name
    mov al, ' '
    call append_char
    mov edi, [today_year]
    call append_u32
    lea rsi, [day_open]
    call append_cstr
    mov edi, [today_year]
    mov esi, [today_month]
    mov edx, [today_day]
    call day_of_year
    mov edi, eax
    call append_u32
    lea rsi, [of_word]
    call append_cstr
    mov edi, [today_year]
    call is_leap
    add eax, 365
    mov edi, eax
    call append_u32
    lea rsi, [day_close]
    call append_cstr

    lea rsi, [label_local]
    call append_cstr
    mov edi, [today_hour]
    mov esi, 2
    mov dl, '0'
    call append_u32_pad
    mov al, ':'
    call append_char
    mov edi, [today_min]
    mov esi, 2
    mov dl, '0'
    call append_u32_pad
    mov al, ':'
    call append_char
    mov edi, [today_sec]
    mov esi, 2
    mov dl, '0'
    call append_u32_pad
    mov al, ' '
    call append_char
    lea rsi, [tz_name]
    call append_cstr
    lea rsi, [paren_utc]
    call append_cstr
    mov rdi, [tz_east]
    call append_zone_offset
    lea rsi, [close_paren]
    call append_cstr

    cmp byte [view_mode], VIEW_YEAR
    je .year_line
    lea rsi, [label_month]
    call append_cstr
    mov edi, [cur_year]
    mov esi, [cur_month]
    call days_in_month
    mov edi, eax
    call append_u32
    lea rsi, [days_comma]
    call append_cstr
    mov edi, [cur_year]
    call append_leap_word
    mov al, 10
    call append_char
    ret
.year_line:
    lea rsi, [label_year]
    call append_cstr
    mov edi, [cur_year]
    call append_i32
    lea rsi, [comma_space]
    call append_cstr
    mov edi, [cur_year]
    call append_leap_word
    lea rsi, [year_days_prefix]
    call append_cstr
    mov edi, [cur_year]
    call is_leap
    add eax, 365
    mov edi, eax
    call append_u32
    lea rsi, [days_word]
    call append_cstr
    ret

label_today: db "Today  ", 0
label_local: db "Local  ", 0
label_month: db "Month  ", 0
label_year:  db "Year   ", 0
comma_space: db ", ", 0
paren_utc:   db " (", 0
close_paren: db ")", 10, 0
days_comma:  db " days, ", 0
day_open:    db " (day ", 0
day_close:   db ")", 10, 0
of_word:     db " of ", 0
year_days_prefix: db ", ", 0
days_word:   db " days", 10, 0
word_leap:   db "leap year", 0
word_common: db "common year", 0

append_leap_word:
    call is_leap
    test eax, eax
    jz .common
    lea rsi, [word_leap]
    jmp append_cstr
.common:
    lea rsi, [word_common]
    jmp append_cstr

; day_of_year(edi=year, esi=month, edx=day) -> eax
day_of_year:
    push rbx
    push r12
    push r13
    mov r12d, edi
    mov r13d, edx
    xor ebx, ebx
    mov ecx, 1
.sum:
    cmp ecx, esi
    jge .add
    push rcx
    push rsi
    mov edi, r12d
    mov esi, ecx
    call days_in_month
    add ebx, eax
    pop rsi
    pop rcx
    inc ecx
    jmp .sum
.add:
    add ebx, r13d
    mov eax, ebx
    pop r13
    pop r12
    pop rbx
    ret

; append_zone_offset(rdi = seconds east)
append_zone_offset:
    push rbx
    mov rbx, rdi
    lea rsi, [utc_tag]
    call append_cstr
    test rbx, rbx
    js .neg
    mov al, '+'
    call append_char
    mov rax, rbx
    jmp .abs
.neg:
    mov al, '-'
    call append_char
    mov rax, rbx
    neg rax
.abs:
    xor rdx, rdx
    mov rcx, 3600
    div rcx                         ; eax hours, edx rem
    push rdx
    mov edi, eax
    mov esi, 2
    mov dl, '0'
    call append_u32_pad
    mov al, ':'
    call append_char
    pop rax
    xor rdx, rdx
    mov rcx, 60
    div rcx                         ; eax minutes, edx seconds
    push rdx
    mov edi, eax
    mov esi, 2
    mov dl, '0'
    call append_u32_pad
    pop rax
    test eax, eax
    jz .out
    push rax
    mov al, ':'
    call append_char
    pop rax
    mov edi, eax
    mov esi, 2
    mov dl, '0'
    call append_u32_pad
.out:
    pop rbx
    ret

utc_tag: db "UTC", 0

; format_year(edi=year) -> rsi = signed, minimum-four-digit label; eax = length
format_year:
    push rbx
    mov eax, edi
    xor r8d, r8d
    test eax, eax
    jns .magnitude
    mov r8d, 1
    neg eax
.magnitude:
    lea rbx, [yearbuf + 20]
    mov byte [rbx], 0
    xor r9d, r9d
.digits:
    xor edx, edx
    mov ecx, 10
    div ecx
    add dl, '0'
    dec rbx
    mov [rbx], dl
    inc r9d
    test eax, eax
    jnz .digits
.pad:
    cmp r9d, 4
    jae .sign
    dec rbx
    mov byte [rbx], '0'
    inc r9d
    jmp .pad
.sign:
    test r8d, r8d
    jz .done
    dec rbx
    mov byte [rbx], '-'
.done:
    mov rsi, rbx
    lea rax, [yearbuf + 20]
    sub rax, rbx
    pop rbx
    ret

; format_month_title(edi=year, esi=month) -> titlebuf, eax = length
format_month_title:
    push rbx
    push r12
    mov r12d, edi
    mov edi, esi
    call lookup_month
    lea rdi, [titlebuf]
    mov ecx, eax
    rep movsb
    mov al, ' '
    stosb
    mov rbx, rdi
    mov edi, r12d
    call format_year
    mov rdi, rbx
    mov ecx, eax
    rep movsb
    mov byte [rdi], 0
    lea rsi, [titlebuf]
    call cstr_len
    pop r12
    pop rbx
    ret

; center_into(rdi=dest, ecx=width, rsi=string). Overwrites width bytes.
center_into:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13d, ecx
    mov r14, rsi
    mov rsi, r14
    call cstr_len
    cmp eax, r13d
    jbe .oklen
    mov eax, r13d
.oklen:
    mov ecx, r13d
    sub ecx, eax                    ; pad
    mov edx, ecx
    shr edx, 1                      ; right
    sub ecx, edx                    ; left
    mov rdi, r12
    mov ebx, ecx
.left:
    test ebx, ebx
    jz .copy
    mov byte [rdi], ' '
    inc rdi
    dec ebx
    jmp .left
.copy:
    mov ecx, eax
    mov rsi, r14
    rep movsb
.right:
    test edx, edx
    jz .done
    mov byte [rdi], ' '
    inc rdi
    dec edx
    jmp .right
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------
; Names
; ----------------------------------------------------------------

append_month_name:
    ; esi = month
    mov edi, esi
    call lookup_month
    call append_n
    ret

append_wday_name:
    ; edi = weekday 0..6
    call lookup_wday
    call append_n
    ret

; lookup_month(edi = month 1..12) -> rsi pointer, ecx length (also eax)
lookup_month:
    lea rsi, [month_blob]
    mov ecx, edi
    dec ecx
    jmp walk_blob

; lookup_wday(edi = 0..6) -> rsi, ecx
lookup_wday:
    lea rsi, [wday_blob]
    mov ecx, edi
    jmp walk_blob

walk_blob:
    test ecx, ecx
    jz .here
    movzx eax, byte [rsi]
    lea rsi, [rsi + rax + 1]
    dec ecx
    jmp walk_blob
.here:
    movzx ecx, byte [rsi]
    inc rsi
    mov eax, ecx
    ret

; ----------------------------------------------------------------
; Commands
; ----------------------------------------------------------------

; read_line -> inbuf, eax = 1, or eax = 0 on EOF before any byte
read_line:
    push rbx
    xor ebx, ebx
.byte:
    mov eax, SYS_read
    xor edi, edi
    lea rsi, [inbuf + rbx]
    mov edx, 1
    syscall
    cmp rax, 0
    jle .eof
    mov al, [inbuf + rbx]
    cmp al, 10
    je .got
    cmp al, 13
    je .byte
    inc ebx
    cmp ebx, 158
    jb .byte
.discard:
    mov eax, SYS_read
    xor edi, edi
    lea rsi, [numtmp]
    mov edx, 1
    syscall
    cmp rax, 0
    jle .got
    mov al, [numtmp]
    cmp al, 10
    jne .discard
.got:
    mov byte [inbuf + rbx], 0
    mov eax, 1
    pop rbx
    ret
.eof:
    test ebx, ebx
    jz .none
    mov byte [inbuf + rbx], 0
    mov eax, 1
    pop rbx
    ret
.none:
    xor eax, eax
    pop rbx
    ret

; handle_command -> eax 1 to keep going, 0 to quit
handle_command:
    push rbx
    push r12
    lea rbx, [inbuf]
    call skip_ws_reg
    cmp byte [rbx], 0
    je .stay
    mov al, [rbx]
    cmp al, '+'
    je .shift
    cmp al, '-'
    je .shift
    cmp al, 'g'
    je .maybe_go
    cmp al, 'G'
    je .maybe_go
    ; single character, or a word
    mov rsi, rbx
    call token_end
    mov r12, rax                    ; first byte after the token
    sub rax, rbx
    cmp rax, 1
    jne .word
    mov al, [rbx]
    call dispatch_char
    jmp .after
.word:
    call dispatch_word
.after:
    jmp .stay_or_quit
.shift:
    call parse_shift
    jc .unknown
    call shift_current
    jc .oor
    cmp byte [view_mode], VIEW_HELP
    jne .stay
    mov byte [view_mode], VIEW_MONTH
    jmp .stay
.maybe_go:
    call command_is_goto
    test eax, eax
    jz .not_goto
    call goto_date
    jmp .stay_or_quit
.not_goto:
    mov rsi, rbx
    call token_end
    mov r12, rax
    call dispatch_word
    jmp .stay_or_quit
.bad_date:
    lea rsi, [msg_date]
    call set_status
    jmp .stay
.unknown:
    lea rsi, [msg_unknown]
    call set_status
    jmp .stay
.oor:
    lea rsi, [msg_oor]
    call set_status
.stay:
    mov eax, 1
    pop r12
    pop rbx
    ret
.stay_or_quit:
    ; dispatch returns eax 0 to quit
    pop r12
    pop rbx
    ret

; dispatch_char(al). Uses r12 as the remainder of the line.
dispatch_char:
    cmp al, 'n'
    je .next_m
    cmp al, 'j'
    je .next_m
    cmp al, '>'
    je .next_m
    cmp al, 'p'
    je .prev_m
    cmp al, 'k'
    je .prev_m
    cmp al, '<'
    je .prev_m
    cmp al, 'N'
    je .next_y
    cmp al, 'P'
    je .prev_y
    cmp al, 't'
    je .today
    cmp al, '.'
    je .today
    cmp al, 'y'
    je .year
    cmp al, 'm'
    je .month
    cmp al, 'q'
    je .quit
    cmp al, 'h'
    je .help
    cmp al, '?'
    je .help
    lea rsi, [msg_unknown]
    call set_status
    mov eax, 1
    ret
.next_m:
    mov edx, 1
    jmp .dom
.prev_m:
    mov edx, -1
    jmp .dom
.next_y:
    mov edx, 12
    jmp .dom
.prev_y:
    mov edx, -12
.dom:
    call shift_current
    jc .oor
    cmp byte [view_mode], VIEW_HELP
    jne .ok
    mov byte [view_mode], VIEW_MONTH
.ok:
    mov eax, 1
    ret
.oor:
    lea rsi, [msg_oor]
    call set_status
    mov eax, 1
    ret
.today:
    mov eax, [today_year]
    mov [cur_year], eax
    mov eax, [today_month]
    mov [cur_month], eax
    mov byte [view_mode], VIEW_MONTH
    mov eax, 1
    ret
.year:
    mov byte [view_mode], VIEW_YEAR
    mov eax, 1
    ret
.month:
    mov byte [view_mode], VIEW_MONTH
    mov eax, 1
    ret
.help:
    mov byte [view_mode], VIEW_HELP
    mov eax, 1
    ret
.quit:
    xor eax, eax
    ret

dispatch_word:
    mov rsi, rbx
    lea rdi, [word_next]
    call match_word
    test eax, eax
    jnz dispatch_char.next_m
    mov rsi, rbx
    lea rdi, [word_prev]
    call match_word
    test eax, eax
    jnz dispatch_char.prev_m
    mov rsi, rbx
    lea rdi, [word_previous]
    call match_word
    test eax, eax
    jnz dispatch_char.prev_m
    mov rsi, rbx
    lea rdi, [word_today]
    call match_word
    test eax, eax
    jnz dispatch_char.today
    mov rsi, rbx
    lea rdi, [word_quit]
    call match_word
    test eax, eax
    jnz dispatch_char.quit
    mov rsi, rbx
    lea rdi, [word_exit]
    call match_word
    test eax, eax
    jnz dispatch_char.quit
    mov rsi, rbx
    lea rdi, [word_help]
    call match_word
    test eax, eax
    jnz dispatch_char.help
    mov rsi, rbx
    lea rdi, [word_year]
    call match_word
    test eax, eax
    jnz dispatch_char.year
    mov rsi, rbx
    lea rdi, [word_month]
    call match_word
    test eax, eax
    jnz dispatch_char.month
    mov rsi, rbx
    lea rdi, [word_goto]
    call match_word
    test eax, eax
    jnz .goto
    mov rsi, rbx
    lea rdi, [word_go]
    call match_word
    test eax, eax
    jnz .goto
    lea rsi, [msg_unknown]
    call set_status
    mov eax, 1
    ret
.goto:
    mov rbx, r12
    call goto_date
    ret

; command_is_goto: rbx at a token that started with g/G.
; eax = 1 and rbx moved to the argument, or eax = 0.
command_is_goto:
    mov al, [rbx]
    cmp al, 'g'
    je .g
    cmp al, 'G'
    jne .no
.g:
    mov al, [rbx + 1]
    cmp al, '-'
    je .compact
    cmp al, '+'
    je .compact
    cmp al, '0'
    jb .word
    cmp al, '9'
    ja .word
.compact:
    inc rbx                         ; g2024-02 or g-1-02
    mov eax, 1
    ret
.word:
    mov rsi, rbx
    lea rdi, [word_goto]
    call match_word
    test eax, eax
    jnz .arg
    mov rsi, rbx
    lea rdi, [word_go]
    call match_word
    test eax, eax
    jnz .arg
    mov rsi, rbx
    lea rdi, [word_g]
    call match_word
    test eax, eax
    jz .no
.arg:
    call token_end
    mov rbx, rax
    call skip_ws_reg
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

word_g: db "g", 0

; parse_shift: rbx at '+' or '-'. edx = delta months. carry on junk.
parse_shift:
    mov al, [rbx]
    mov r8d, 1
    cmp al, '+'
    je .sign
    mov r8d, -1
.sign:
    inc rbx
    mov al, [rbx]
    cmp al, 'y'
    je .year
    cmp al, 'Y'
    je .year
    cmp al, 'm'
    je .one
    cmp al, 'M'
    je .one
    cmp al, 0
    je .one
    cmp al, ' '
    je .one
    cmp al, '0'
    jb .bad
    cmp al, '9'
    ja .bad
    call parse_unsigned_rbx
    jc .bad
    cmp byte [rbx], 0
    jne .maybe_sp
    jmp .num
.maybe_sp:
    cmp byte [rbx], ' '
    jne .bad
    call skip_ws_reg
    cmp byte [rbx], 0
    jne .bad
.num:
    test eax, eax
    jz .bad
    imul eax, r8d
    mov edx, eax
    clc
    ret
.year:
    inc rbx
    cmp byte [rbx], 0
    jne .bad
    mov eax, 12
    imul eax, r8d
    mov edx, eax
    clc
    ret
.one:
    call skip_ws_reg
    cmp byte [rbx], 0
    jne .bad
    mov edx, r8d
    clc
    ret
.bad:
    stc
    ret

shift_current:
    mov edi, [cur_year]
    mov esi, [cur_month]
    call add_months
    jc .no
    mov [cur_year], eax
    mov [cur_month], ecx
    clc
    ret
.no:
    stc
    ret

; Parse a signed year and optional month.
goto_date:
    call skip_ws_reg
    call parse_year_rbx
    jc .bad
    mov r8d, eax
    mov al, [rbx]
    test al, al
    jz .year_only
    cmp al, '-'
    je .sep
    cmp al, '/'
    je .sep
    cmp al, ' '
    je .sep
    cmp al, 9
    jne .bad
.sep:
    inc rbx
    call skip_ws_reg
    call parse_year_rbx
    jc .bad
    mov r9d, eax
    call skip_ws_reg
    cmp byte [rbx], 0
    jne .bad
    cmp r8d, 1
    jl .year_first
    cmp r8d, 12
    jg .year_first
    cmp r9d, 1
    jl .month_first
    cmp r9d, 12
    jg .month_first
.year_first:
    cmp r9d, 1
    jl .bad
    cmp r9d, 12
    jg .bad
    mov [cur_year], r8d
    mov [cur_month], r9d
    jmp .month_view
.month_first:
    mov [cur_month], r8d
    mov [cur_year], r9d
.month_view:
    mov byte [view_mode], VIEW_MONTH
    mov eax, 1
    ret
.year_only:
    mov [cur_year], r8d
    mov byte [view_mode], VIEW_YEAR
    mov eax, 1
    ret
.bad:
    lea rsi, [msg_date]
    call set_status
    mov eax, 1
    ret

; skip_ws_reg: advance rbx over spaces and tabs
skip_ws_reg:
.l:
    mov al, [rbx]
    cmp al, ' '
    je .s
    cmp al, 9
    jne .d
.s:
    inc rbx
    jmp .l
.d:
    ret

; token_end(rsi) -> rax first char after the token
token_end:
.l:
    mov al, [rsi]
    test al, al
    jz .d
    cmp al, ' '
    je .d
    cmp al, 9
    je .d
    inc rsi
    jmp .l
.d:
    mov rax, rsi
    ret

; match_word(rsi = token, rdi = lowercase literal) -> eax 1/0
match_word:
    push rsi
    push rdi
.l:
    mov al, [rsi]
    mov dl, [rdi]
    test dl, dl
    jz .endlit
    cmp al, 'A'
    jb .same
    cmp al, 'Z'
    ja .same
    add al, 32
.same:
    cmp al, dl
    jne .no
    inc rsi
    inc rdi
    jmp .l
.endlit:
    mov al, [rsi]
    test al, al
    jz .yes
    cmp al, ' '
    je .yes
    cmp al, 9
    je .yes
.no:
    xor eax, eax
    jmp .out
.yes:
    mov eax, 1
.out:
    pop rdi
    pop rsi
    ret

; ----------------------------------------------------------------
; Small string and output helpers
; ----------------------------------------------------------------

set_status:
    push rsi
    lea rdi, [status_msg]
    mov ecx, 198
.copy:
    mov al, [rsi]
    mov [rdi], al
    test al, al
    jz .on
    inc rsi
    inc rdi
    dec ecx
    jnz .copy
    mov byte [rdi], 0
.on:
    mov byte [status_on], 1
    pop rsi
    ret

append_char:
    push rax
    push rdx
    push r11
    mov r11, [out_len]
    cmp r11, OUT_MAX - 1
    jae .full
    lea rdx, [outbuf]
    mov [rdx + r11], al
    inc qword [out_len]
.full:
    pop r11
    pop rdx
    pop rax
    ret

append_cstr:
    push rax
    push rsi
.l:
    mov al, [rsi]
    test al, al
    jz .d
    call append_char
    inc rsi
    jmp .l
.d:
    pop rsi
    pop rax
    ret

; append_n(rsi = bytes, ecx = count)
append_n:
    push rax
    push rsi
    push rcx
    push rdx
.l:
    test ecx, ecx
    jz .d
    mov al, [rsi]
    call append_char
    inc rsi
    dec ecx
    jmp .l
.d:
    pop rdx
    pop rcx
    pop rsi
    pop rax
    ret

append_spaces:
    push rax
    push rcx
.l:
    test ecx, ecx
    jz .d
    mov al, ' '
    call append_char
    dec ecx
    jmp .l
.d:
    pop rcx
    pop rax
    ret

append_i32:
    test edi, edi
    jns append_u32
    mov al, '-'
    call append_char
    neg edi
    jmp append_u32

append_u32:
    push rbx
    push rsi
    mov eax, edi
    lea rbx, [numtmp + 16]
    mov byte [rbx], 0
    test eax, eax
    jnz .loop
    dec rbx
    mov byte [rbx], '0'
    jmp .out
.loop:
    xor edx, edx
    mov ecx, 10
    div ecx
    add dl, '0'
    dec rbx
    mov [rbx], dl
    test eax, eax
    jnz .loop
.out:
    mov rsi, rbx
    call append_cstr
    pop rsi
    pop rbx
    ret

; append_u32_pad(edi=value, esi=width, dl=pad). Width is at most 8.
append_u32_pad:
    push rbx
    push r12
    push r13
    mov r12d, esi
    mov r13b, dl
    mov eax, edi
    lea rbx, [numtmp + 16]
    mov byte [rbx], 0
    test eax, eax
    jnz .loop
    dec rbx
    mov byte [rbx], '0'
    jmp .pad
.loop:
    xor edx, edx
    mov ecx, 10
    div ecx
    add dl, '0'
    dec rbx
    mov [rbx], dl
    test eax, eax
    jnz .loop
.pad:
    lea rax, [numtmp + 16]
    sub rax, rbx                    ; length without the NUL
    mov ecx, r12d
    sub ecx, eax
    cmp ecx, 0
    jle .emit
    mov al, r13b
.ps:
    test ecx, ecx
    jz .emit
    call append_char
    dec ecx
    jmp .ps
.emit:
    mov rsi, rbx
    call append_cstr
    pop r13
    pop r12
    pop rbx
    ret

cstr_len:
    xor eax, eax
.l:
    cmp byte [rsi + rax], 0
    je .d
    inc eax
    jmp .l
.d:
    ret

; cstr_eq(rsi, rdi) -> eax 1 if equal
cstr_eq:
.l:
    mov al, [rsi]
    mov dl, [rdi]
    cmp al, dl
    jne .no
    test al, al
    jz .yes
    inc rsi
    inc rdi
    jmp .l
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; parse_u32(rsi) -> eax, rsi advanced. carry if no digits.
parse_u32:
    xor eax, eax
    xor ecx, ecx
.l:
    mov dl, [rsi]
    cmp dl, '0'
    jb .end
    cmp dl, '9'
    ja .end
    cmp eax, 214748364
    ja .bad
    jne .digit
    cmp dl, '6'
    ja .bad
.digit:
    imul eax, 10
    sub dl, '0'
    movzx edx, dl
    add eax, edx
    inc rsi
    inc ecx
    jmp .l
.end:
    test ecx, ecx
    jz .bad
    clc
    ret
.bad:
    stc
    ret

; Historical signed years: -1 = 1 BCE, +1 = 1 CE; zero is invalid.
parse_year:
    xor r10d, r10d
    cmp byte [rsi], '-'
    jne .plus
    mov r10d, 1
    inc rsi
    jmp .number
.plus:
    cmp byte [rsi], '+'
    jne .number
    inc rsi
.number:
    call parse_u32
    jc .bad
    test eax, eax
    jz .bad
    test r10d, r10d
    jz .done
    neg eax
.done:
    clc
    ret
.bad:
    stc
    ret

parse_year_rbx:
    mov rsi, rbx
    call parse_year
    mov rbx, rsi
    ret

parse_unsigned_rbx:
    mov rsi, rbx
    call parse_u32
    mov rbx, rsi
    ret

flush_out:
    mov eax, SYS_write
    mov edi, STDOUT
    lea rsi, [outbuf]
    mov rdx, [out_len]
    syscall
    ret

write_cstr_out:
    mov rdi, STDOUT
    jmp write_cstr_fd

write_cstr_err:
    mov rdi, STDERR
    jmp write_cstr_fd

write_cstr_fd:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    call cstr_len
    mov rdx, rax
    mov rsi, r12
    mov rdi, rbx
    mov eax, SYS_write
    syscall
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------
; Self-test
; ----------------------------------------------------------------

run_tests:
    mov dword [test_count], 0
    mov dword [fail_count], 0
    call test_anchors
    call test_walk
    call test_add_months
    call test_extended_years
    call test_grid
    call test_posix
    call test_tzif
    call test_clock
    lea rsi, [test_summary_a]
    call write_cstr_out
    mov edi, [test_count]
    call write_u32_out
    lea rsi, [test_summary_b]
    call write_cstr_out
    mov edi, [fail_count]
    call write_u32_out
    lea rsi, [test_summary_c]
    call write_cstr_out
    mov al, 10
    call write_char_out
    cmp dword [fail_count], 0
    je .ok
    mov eax, 1
    ret
.ok:
    xor eax, eax
    ret

test_summary_a: db "calendar: ", 0
test_summary_b: db " checks, ", 0
test_summary_c: db " failed", 0
fail_tag:      db "FAIL ", 0
fail_exp:      db 10, "  expected ", 0
fail_act:      db 10, "  actual   ", 0
fail_nl:       db 10, 0

; expect_eq(rax = actual, rdi = expected, rsi = name)
expect_eq:
    push rbx
    push r12
    push r13
    mov rbx, rax
    mov r12, rdi
    mov r13, rsi
    inc dword [test_count]
    cmp rbx, r12
    je .ok
    inc dword [fail_count]
    lea rsi, [fail_tag]
    call write_cstr_out
    mov rsi, r13
    call write_cstr_out
    lea rsi, [fail_exp]
    call write_cstr_out
    mov rdi, r12
    call write_i64_out
    lea rsi, [fail_act]
    call write_cstr_out
    mov rdi, rbx
    call write_i64_out
    lea rsi, [fail_nl]
    call write_cstr_out
.ok:
    pop r13
    pop r12
    pop rbx
    ret

; mem_eq(rsi = actual, rdi = expected, ecx = length, rdx = name) -> via expect
; Compares two byte strings. One check.
mem_eq:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rsi
    mov r13, rdi
    mov r14, rdx
    mov ebx, ecx
    inc dword [test_count]
.cmp:
    test ebx, ebx
    jz .ok
    mov al, [r12]
    cmp al, [r13]
    jne .bad
    inc r12
    inc r13
    dec ebx
    jmp .cmp
.bad:
    inc dword [fail_count]
    lea rsi, [fail_tag]
    call write_cstr_out
    mov rsi, r14
    call write_cstr_out
    lea rsi, [fail_nl]
    call write_cstr_out
.ok:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

write_char_out:
    mov [numtmp], al
    lea rsi, [numtmp]
    mov edx, 1
    mov edi, STDOUT
    mov eax, SYS_write
    syscall
    ret

write_u32_out:
    movsxd rdi, edi
    jmp write_i64_out

; write_i64_out(rdi = signed value)
write_i64_out:
    push rbx
    push r12
    mov rax, rdi
    lea rbx, [numtmp + 24]
    mov byte [rbx], 0
    xor r12b, r12b
    test rax, rax
    jns .abs
    neg rax
    mov r12b, 1
.abs:
    test rax, rax
    jnz .digits
    dec rbx
    mov byte [rbx], '0'
    jmp .sign
.digits:
    xor rdx, rdx
    mov rcx, 10
    div rcx
    add dl, '0'
    dec rbx
    mov [rbx], dl
    test rax, rax
    jnz .digits
.sign:
    test r12b, r12b
    jz .emit
    dec rbx
    mov byte [rbx], '-'
.emit:
    mov rsi, rbx
    call write_cstr_out
    pop r12
    pop rbx
    ret

; load_spec(rsi = cstr) into tz_spec
load_spec:
    lea rdi, [tz_spec]
    mov ecx, 255
    jmp copy_cap

test_anchors:
    push rbx
    ; Known weekdays, Sunday = 0.
    mov edi, 1970
    mov esi, 1
    mov edx, 1
    call weekday
    mov rdi, 4
    lea rsi, [t_dow_epoch]
    call expect_eq
    mov edi, 2026
    mov esi, 12
    mov edx, 6
    call weekday
    mov rdi, 0
    lea rsi, [t_dow_today]
    call expect_eq
    mov edi, 2026
    mov esi, 12
    mov edx, 1
    call weekday
    mov rdi, 2
    lea rsi, [t_dow_dec1]
    call expect_eq
    mov edi, 2024
    mov esi, 2
    mov edx, 29
    call weekday
    mov rdi, 4
    lea rsi, [t_dow_leap]
    call expect_eq
    mov edi, 1900
    mov esi, 2
    mov edx, 28
    call weekday
    mov rdi, 3
    lea rsi, [t_dow_1900]
    call expect_eq
    mov edi, 2000
    mov esi, 2
    mov edx, 29
    call weekday
    mov rdi, 2
    lea rsi, [t_dow_2000]
    call expect_eq
    mov edi, 1
    mov esi, 1
    mov edx, 1
    call weekday
    mov rdi, 1
    lea rsi, [t_dow_year1]
    call expect_eq
    mov edi, 9999
    mov esi, 12
    mov edx, 31
    call weekday
    mov rdi, 5
    lea rsi, [t_dow_9999]
    call expect_eq

    mov edi, 1900
    mov esi, 2
    call days_in_month
    mov rdi, 28
    lea rsi, [t_dim_1900]
    call expect_eq
    mov edi, 2000
    mov esi, 2
    call days_in_month
    mov rdi, 29
    lea rsi, [t_dim_2000]
    call expect_eq
    mov edi, 2024
    mov esi, 2
    call days_in_month
    mov rdi, 29
    lea rsi, [t_dim_2024]
    call expect_eq
    mov edi, 2026
    mov esi, 2
    call days_in_month
    mov rdi, 28
    lea rsi, [t_dim_2026]
    call expect_eq
    mov edi, 4
    mov esi, 2
    call days_in_month
    mov rdi, 29
    lea rsi, [t_dim_4]
    call expect_eq
    mov edi, 100
    mov esi, 2
    call days_in_month
    mov rdi, 28
    lea rsi, [t_dim_100]
    call expect_eq
    mov edi, 400
    mov esi, 2
    call days_in_month
    mov rdi, 29
    lea rsi, [t_dim_400]
    call expect_eq

    mov edi, 1970
    mov esi, 1
    mov edx, 1
    call days_from_civil
    mov rdi, 0
    lea rsi, [t_day_epoch]
    call expect_eq
    mov edi, 1
    mov esi, 1
    mov edx, 1
    call days_from_civil
    mov rdi, -719162
    lea rsi, [t_day_year1]
    call expect_eq
    mov edi, 2026
    mov esi, 12
    mov edx, 6
    call days_from_civil
    mov rdi, 20793
    lea rsi, [t_day_2026]
    call expect_eq

    mov rdi, 0
    call civil_from_days
    push rsi
    mov rdi, 1970
    lea rsi, [t_civil_y]
    call expect_eq
    pop rax
    mov rdi, 1
    lea rsi, [t_civil_m]
    call expect_eq
    ; month and day were returned together; recompute for the day.
    mov rdi, 0
    call civil_from_days
    mov rax, rdx
    mov rdi, 1
    lea rsi, [t_civil_d]
    call expect_eq
    mov rdi, -719162
    call civil_from_days
    mov rdi, 1
    lea rsi, [t_civil1_y]
    call expect_eq
    mov rdi, 20793
    call civil_from_days
    push rsi
    mov rdi, 2026
    lea rsi, [t_civil2026_y]
    call expect_eq
    pop rax
    mov rdi, 12
    lea rsi, [t_civil2026_m]
    call expect_eq
    mov rdi, 20793
    call civil_from_days
    mov rax, rdx
    mov rdi, 6
    lea rsi, [t_civil2026_d]
    call expect_eq
    pop rbx
    ret

; Walk forward a run of days. Weekday advances by one each day, and the
; unix day number stays in step with the civil date.
; edi/esi/edx = start, ecx = count, r8d = starting weekday
walk_days:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12d, edi
    mov r13d, esi
    mov r14d, edx
    mov r15d, r8d
    mov ebx, ecx
.loop:
    test ebx, ebx
    jz .done
    mov edi, r12d
    mov esi, r13d
    mov edx, r14d
    call weekday
    cmp eax, r15d
    je .dow_ok
    inc dword [test_count]
    inc dword [fail_count]
    lea rsi, [t_walk]
    mov rdi, r15
    call expect_eq_raw
    jmp .done
.dow_ok:
    inc dword [test_count]
    mov edi, r12d
    mov esi, r13d
    mov edx, r14d
    call days_from_civil
    mov rdi, rax
    call civil_from_days
    cmp eax, r12d
    jne .bad_civil
    cmp esi, r13d
    jne .bad_civil
    cmp edx, r14d
    jne .bad_civil
    inc dword [test_count]
    mov edi, r12d
    mov esi, r13d
    mov edx, r14d
    call days_from_civil
    inc rax
    mov rdi, rax
    call civil_from_days
    mov r12d, eax
    mov r13d, esi
    mov r14d, edx
    inc r15d
    cmp r15d, 7
    jb .next
    xor r15d, r15d
.next:
    dec ebx
    jmp .loop
.bad_civil:
    inc dword [test_count]
    inc dword [fail_count]
    lea rsi, [t_walk_civil]
    call write_fail_name
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; expect_eq_raw is used after the count was already bumped by the caller
; of the failure path above. Keep a plain printer instead.
expect_eq_raw:
    ; count already incremented by caller on this path; do not add another
    dec dword [test_count]
    call expect_eq
    ret

write_fail_name:
    push rsi
    lea rsi, [fail_tag]
    call write_cstr_out
    pop rsi
    call write_cstr_out
    lea rsi, [fail_nl]
    call write_cstr_out
    ret

test_walk:
    mov edi, 1970
    mov esi, 1
    mov edx, 1
    mov ecx, 800
    mov r8d, 4
    call walk_days
    mov edi, 1
    mov esi, 1
    mov edx, 1
    mov ecx, 400
    mov r8d, 1
    call walk_days
    mov edi, 2024
    mov esi, 2
    mov edx, 27
    mov ecx, 5
    mov r8d, 2                      ; 2024-02-27 is a Tuesday
    call walk_days
    mov edi, 1900
    mov esi, 2
    mov edx, 27
    mov ecx, 5
    mov r8d, 2                      ; 1900-02-27 is a Tuesday
    call walk_days
    ret

test_add_months:
    mov edi, 2026
    mov esi, 12
    mov edx, 1
    call add_months
    mov rdi, 2027
    lea rsi, [t_add_y]
    call expect_eq
    mov rax, rcx
    mov rdi, 1
    lea rsi, [t_add_m]
    call expect_eq
    mov edi, 2026
    mov esi, 1
    mov edx, -1
    call add_months
    mov rdi, 2025
    lea rsi, [t_sub_y]
    call expect_eq
    mov rax, rcx
    mov rdi, 12
    lea rsi, [t_sub_m]
    call expect_eq
    mov edi, 2024
    mov esi, 1
    mov edx, 25
    call add_months
    mov rdi, 2026
    lea rsi, [t_add25_y]
    call expect_eq
    mov rax, rcx
    mov rdi, 2
    lea rsi, [t_add25_m]
    call expect_eq
    mov edi, YEAR_MIN
    mov esi, 1
    mov edx, -1
    call add_months
    setc al
    movzx rax, al
    mov rdi, 1
    lea rsi, [t_add_low]
    call expect_eq
    mov edi, YEAR_MAX
    mov esi, 12
    mov edx, 1
    call add_months
    setc al
    movzx rax, al
    mov rdi, 1
    lea rsi, [t_add_high]
    call expect_eq
    ret

test_extended_years:
    mov edi, -1
    mov esi, 12
    mov edx, 29
    mov ecx, 6
    mov r8d, 5
    call walk_days
    mov edi, -101
    mov esi, 2
    mov edx, 27
    mov ecx, 5
    mov r8d, 2
    call walk_days
    mov edi, -2147483646
    mov esi, 1
    mov edx, 1
    mov ecx, 12
    mov r8d, 6
    call walk_days
    mov edi, 2147483646
    mov esi, 1
    mov edx, 1
    mov ecx, 12
    mov r8d, 1
    call walk_days
    mov edi, -1
    call is_leap
    mov rdi, 1
    lea rsi, [t_extended_leap]
    call expect_eq
    mov edi, -2
    call is_leap
    mov rdi, 0
    lea rsi, [t_extended_leap]
    call expect_eq
    mov edi, -101
    call is_leap
    mov rdi, 0
    lea rsi, [t_extended_leap]
    call expect_eq
    mov edi, -401
    call is_leap
    mov rdi, 1
    lea rsi, [t_extended_leap]
    call expect_eq
    mov edi, -1
    mov esi, 1
    mov edx, 1
    call weekday
    mov rdi, 6
    lea rsi, [t_extended_dow]
    call expect_eq
    mov edi, -1
    mov esi, 2
    mov edx, 29
    call weekday
    mov rdi, 2
    lea rsi, [t_extended_dow]
    call expect_eq
    mov edi, -2
    mov esi, 1
    mov edx, 1
    call weekday
    mov rdi, 5
    lea rsi, [t_extended_dow]
    call expect_eq
    mov edi, 10000
    mov esi, 1
    mov edx, 1
    call weekday
    mov rdi, 6
    lea rsi, [t_extended_dow]
    call expect_eq
    mov edi, -1
    mov esi, 1
    mov edx, 1
    call days_from_civil
    mov rdi, -719528
    lea rsi, [t_extended_days]
    call expect_eq
    mov edi, 1
    mov esi, 1
    mov edx, -1
    call add_months
    movsxd rax, eax
    mov rdi, -1
    lea rsi, [t_extended_step]
    call expect_eq
    mov edi, -1
    mov esi, 12
    mov edx, 1
    call add_months
    movsxd rax, eax
    mov rdi, 1
    lea rsi, [t_extended_step]
    call expect_eq
    ret

t_extended_leap: db "BCE leap year", 0
t_extended_dow: db "extended year weekday", 0
t_extended_days: db "BCE Unix day", 0
t_extended_step: db "navigation skips year zero", 0

test_grid:
    mov edi, 2024
    mov esi, 2
    lea rdx, [blocks]
    call render_month_block
    lea rsi, [blocks]
    lea rdi, [grid_feb2024]
    mov ecx, 160
    lea rdx, [t_grid_feb]
    call mem_eq
    mov edi, 2026
    mov esi, 12
    lea rdx, [blocks]
    call render_month_block
    lea rsi, [blocks]
    lea rdi, [grid_dec2026]
    mov ecx, 160
    lea rdx, [t_grid_dec]
    call mem_eq
    mov edi, 1
    mov esi, 1
    lea rdx, [blocks]
    call render_month_block
    lea rsi, [blocks]
    lea rdi, [grid_jan0001]
    mov ecx, 160
    lea rdx, [t_grid_jan]
    call mem_eq
    ret

; check_posix_at(rsi = tz text, rdi = utc, rdx = expected east offset)
check_posix_at:
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rdx
    call load_spec
    call parse_posix_spec
    mov rdi, 1
    lea rsi, [t_posix_parse]
    call expect_eq
    mov rdi, r12
    call posix_offset_at
    mov rdi, r13
    lea rsi, [t_posix_off]
    call expect_eq
    pop r13
    pop r12
    pop rbx
    ret

test_posix:
    lea rsi, [tz_est_rules]
    mov rdi, 1784116800             ; 2026-07-15 12:00 UTC, EDT
    mov rdx, -14400
    call check_posix_at
    lea rsi, [tz_est_rules]
    mov rdi, 1796558400             ; 2026-12-06 12:00 UTC, EST
    mov rdx, -18000
    call check_posix_at
    lea rsi, [tz_est_rules]
    mov rdi, 1772953200             ; 2026-03-08 07:00 UTC, DST starts
    mov rdx, -14400
    call check_posix_at
    lea rsi, [tz_est_rules]
    mov rdi, 1772953140             ; one minute earlier, still EST
    mov rdx, -18000
    call check_posix_at
    lea rsi, [tz_est_rules]
    mov rdi, 1793512800             ; 2026-11-01 06:00 UTC, EST again
    mov rdx, -18000
    call check_posix_at
    lea rsi, [tz_est_rules]
    mov rdi, 1793512740
    mov rdx, -14400
    call check_posix_at
    lea rsi, [tz_est_plain]         ; omitted rules use the U.S. default
    mov rdi, 1784116800
    mov rdx, -14400
    call check_posix_at
    lea rsi, [tz_aest]
    mov rdi, 1796558400             ; December, AEDT
    mov rdx, 39600
    call check_posix_at
    lea rsi, [tz_aest]
    mov rdi, 1784116800             ; July, AEST
    mov rdx, 36000
    call check_posix_at
    lea rsi, [tz_nz]
    mov rdi, 1768478400             ; 2026-01-15, NZDT
    mov rdx, 46800
    call check_posix_at
    lea rsi, [tz_nz]
    mov rdi, 1784116800             ; 2026-07-15, NZST
    mov rdx, 43200
    call check_posix_at
    lea rsi, [tz_cst]
    mov rdi, 1796558400
    mov rdx, 28800
    call check_posix_at
    lea rsi, [tz_quoted]
    mov rdi, 1796558400
    mov rdx, 28800
    call check_posix_at
    ret

test_tzif:
    mov qword [utc_now], 1796558400
    lea rsi, [path_taipei]
    call tz_load_path
    mov rdi, 1
    lea rsi, [t_tzif_open]
    call expect_eq
    mov rax, [tz_east]
    mov rdi, 28800
    lea rsi, [t_tzif_taipei]
    call expect_eq
    mov qword [utc_now], 1784116800
    lea rsi, [path_newyork]
    call tz_load_path
    mov rax, [tz_east]
    mov rdi, -14400
    lea rsi, [t_tzif_ny_edt]
    call expect_eq
    mov qword [utc_now], 1796558400
    lea rsi, [path_newyork]
    call tz_load_path
    mov rax, [tz_east]
    mov rdi, -18000
    lea rsi, [t_tzif_ny_est]
    call expect_eq
    mov qword [utc_now], 1796558400
    lea rsi, [path_utc]
    call tz_load_path
    mov rax, [tz_east]
    mov rdi, 0
    lea rsi, [t_tzif_utc]
    call expect_eq
    ret

test_clock:
    mov eax, SYS_clock_gettime
    mov edi, CLOCK_REALTIME
    lea rsi, [timespec]
    syscall
    mov rdi, 0
    lea rsi, [t_clock]
    call expect_eq
    mov rax, [timespec]
    mov rdi, 1500000000
    lea rsi, [t_clock_low]
    ; actual >= low is the interesting check; record it as 1 or 0
    cmp rax, rdi
    setge al
    movzx rax, al
    mov rdi, 1
    lea rsi, [t_clock_low]
    call expect_eq
    mov rax, [timespec]
    mov rdi, 4102444800
    cmp rax, rdi
    setb al
    movzx rax, al
    mov rdi, 1
    lea rsi, [t_clock_high]
    call expect_eq
    ret

t_dow_epoch:    db "weekday 1970-01-01", 0
t_dow_today:    db "weekday 2026-12-06", 0
t_dow_dec1:     db "weekday 2026-12-01", 0
t_dow_leap:     db "weekday 2024-02-29", 0
t_dow_1900:     db "weekday 1900-02-28", 0
t_dow_2000:     db "weekday 2000-02-29", 0
t_dow_year1:    db "weekday 0001-01-01", 0
t_dow_9999:     db "weekday 9999-12-31", 0
t_dim_1900:     db "days in 1900-02", 0
t_dim_2000:     db "days in 2000-02", 0
t_dim_2024:     db "days in 2024-02", 0
t_dim_2026:     db "days in 2026-02", 0
t_dim_4:        db "days in 0004-02", 0
t_dim_100:      db "days in 0100-02", 0
t_dim_400:      db "days in 0400-02", 0
t_day_epoch:    db "unix day 1970-01-01", 0
t_day_year1:    db "unix day 0001-01-01", 0
t_day_2026:     db "unix day 2026-12-06", 0
t_civil_y:      db "civil year of day 0", 0
t_civil_m:      db "civil month of day 0", 0
t_civil_d:      db "civil day of day 0", 0
t_civil1_y:     db "civil year of 0001-01-01", 0
t_civil2026_y:  db "civil year of 2026-12-06", 0
t_civil2026_m:  db "civil month of 2026-12-06", 0
t_civil2026_d:  db "civil day of 2026-12-06", 0
t_walk:         db "weekday walk", 0
t_walk_civil:   db "civil walk", 0
t_add_y:        db "2026-12 plus one month, year", 0
t_add_m:        db "2026-12 plus one month, month", 0
t_sub_y:        db "2026-01 minus one month, year", 0
t_sub_m:        db "2026-01 minus one month, month", 0
t_add25_y:      db "2024-01 plus 25 months, year", 0
t_add25_m:      db "2024-01 plus 25 months, month", 0
t_add_low:      db "minimum year cannot step backward", 0
t_add_high:     db "maximum year cannot step forward", 0
t_grid_feb:     db "February 2024 grid", 0
t_grid_dec:     db "December 2026 grid", 0
t_grid_jan:     db "January 0001 grid", 0
t_posix_parse:  db "POSIX TZ parse", 0
t_posix_off:    db "POSIX TZ offset", 0
t_tzif_open:    db "open Asia/Taipei", 0
t_tzif_taipei:  db "Asia/Taipei offset", 0
t_tzif_ny_edt:  db "America/New_York July offset", 0
t_tzif_ny_est:  db "America/New_York December offset", 0
t_tzif_utc:     db "UTC offset", 0
t_clock:        db "clock_gettime", 0
t_clock_low:    db "clock is after 2017", 0
t_clock_high:   db "clock is before 2100", 0

tz_est_rules: db "EST5EDT,M3.2.0,M11.1.0", 0
tz_est_plain: db "EST5EDT", 0
tz_aest:      db "AEST-10AEDT,M10.1.0,M4.1.0/3", 0
tz_nz:        db "NZST-12NZDT-13,M9.5.0,M4.1.0/3", 0
tz_cst:       db "CST-8", 0
tz_quoted:    db "<+08>-8", 0
path_taipei:  db "/usr/share/zoneinfo/Asia/Taipei", 0
path_newyork: db "/usr/share/zoneinfo/America/New_York", 0
path_utc:     db "/usr/share/zoneinfo/UTC", 0

grid_feb2024:
    db "    February 2024   "
    db "Su Mo Tu We Th Fr Sa"
    db "             1  2  3"
    db " 4  5  6  7  8  9 10"
    db "11 12 13 14 15 16 17"
    db "18 19 20 21 22 23 24"
    db "25 26 27 28 29      "
    db "                    "
grid_dec2026:
    db "    December 2026   "
    db "Su Mo Tu We Th Fr Sa"
    db "       1  2  3  4  5"
    db " 6  7  8  9 10 11 12"
    db "13 14 15 16 17 18 19"
    db "20 21 22 23 24 25 26"
    db "27 28 29 30 31      "
    db "                    "
grid_jan0001:
    db "    January 0001    "
    db "Su Mo Tu We Th Fr Sa"
    db "    1  2  3  4  5  6"
    db " 7  8  9 10 11 12 13"
    db "14 15 16 17 18 19 20"
    db "21 22 23 24 25 26 27"
    db "28 29 30 31         "
    db "                    "

section .note.GNU-stack noalloc noexec nowrite progbits
