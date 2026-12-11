# Build, run, and test the perpetual calendar.
# Needs NASM and GNU ld. `make test` also needs bash, diff, Python 3, and util-linux cal.

NASM      ?= nasm
LD        ?= ld
NASMFLAGS ?= -f elf64 -g -F dwarf
LDFLAGS   ?= -nostdlib -no-pie

SHELL := /bin/bash

.PHONY: all run test clean help

all: calendar

calendar: calendar.o
	$(LD) $(LDFLAGS) -o calendar calendar.o

calendar.o: calendar.asm
	$(NASM) $(NASMFLAGS) -o calendar.o calendar.asm

run: calendar
	./calendar

clean:
	rm -f calendar calendar.o

help:
	@printf '%s\n' \
	  'make        assemble and link ./calendar' \
	  'make run    build, then open this month' \
	  'make test   self-test and compare grids with cal' \
	  'make clean  remove ./calendar and calendar.o'

# Months are year month. cal wants month year. Years are a single number.
TEST_MONTHS := 2026 12  2024 2  1900 2  2000 2  1 1  9999 12 \
               1752 9  1582 10  4 2  400 2  2023 9  10000 2  100000 9  2147483646 12
TEST_YEARS  := 2024 1900 2000 1 9999 2026 1582 10000 2147483646

test: calendar
	@set -euo pipefail; \
	command -v cal >/dev/null || { echo 'make test needs util-linux cal' >&2; exit 1; }; \
	echo '== self-test =='; \
	summary="$$(./calendar --test)"; \
	printf '%s\n' "$$summary"; \
	[[ "$$summary" =~ calendar:\ [0-9]+\ checks,\ 0\ failed ]] || { echo 'self-test failed' >&2; exit 1; }; \
	echo '== grids against cal --reform=gregorian =='; \
	set -- $(TEST_MONTHS); \
	while [[ $$# -ge 2 ]]; do \
	  year="$$1"; month="$$2"; shift 2; \
	  diff -q <(./calendar --print "$$year" "$$month") <(cal --reform=gregorian "$$month" "$$year") \
	    || { echo "month $$year-$$month differs from cal" >&2; exit 1; }; \
	done; \
	for year in $(TEST_YEARS); do \
	  diff -q <(./calendar --print "$$year") <(cal --reform=gregorian "$$year") \
	    || { echo "year $$year differs from cal" >&2; exit 1; }; \
	done; \
	echo '== --print is the grid only =='; \
	grid="$$(./calendar --print 2024 2)"; \
	printf '%s' "$$grid" | grep -q 'February 2024'; \
	printf '%s' "$$grid" | grep -q 'Today' && { echo '--print included a footer' >&2; exit 1; }; \
	printf '%s' "$$grid" | grep -q $$'\033' && { echo '--print included ANSI' >&2; exit 1; }; \
	echo '== arguments =='; \
	./calendar --help >/dev/null; \
	./calendar -h >/dev/null; \
	./calendar --print >/dev/null 2>&1 && { echo '--print with no year should fail' >&2; exit 1; }; \
	./calendar 0 >/dev/null 2>&1 && { echo 'year 0 should fail' >&2; exit 1; }; \
	./calendar 2024 13 >/dev/null 2>&1 && { echo 'month 13 should fail' >&2; exit 1; }; \
	echo '== --once displays and exits =='; \
	once="$$(./calendar --once 2024 2)"; \
	printf '%s' "$$once" | grep -q 'February 2024'; \
	printf '%s' "$$once" | grep -q 'Today'; \
	printf '%s' "$$once" | grep -q '29 days, leap year'; \
	printf '%s' "$$once" | grep -q 'n/p month' && { echo '--once printed the command hint' >&2; exit 1; }; \
	printf '%s' "$$once" | grep -q '> ' && { echo '--once printed a prompt' >&2; exit 1; }; \
	printf '%s' "$$once" | grep -q $$'\033' && { echo 'piped --once included ANSI' >&2; exit 1; }; \
	yearonce="$$(./calendar --once 2024)"; \
	printf '%s' "$$yearonce" | grep -q 'Year   2024, leap year, 366 days'; \
	printf '%s' "$$yearonce" | grep -q 'n/p month' && { echo '--once year printed the hint' >&2; exit 1; }; \
	TZ=UTC ./calendar --once | grep -q 'UTC (UTC+00:00)'; \
	./calendar --once 0 >/dev/null 2>&1 && { echo '--once year 0 should fail' >&2; exit 1; }; \
	./calendar --once 2024 13 >/dev/null 2>&1 && { echo '--once month 13 should fail' >&2; exit 1; }; \
	echo '== single-letter arguments =='; \
	diff -q <(./calendar -p 2024 2) <(./calendar --print 2024 2) \
	  || { echo '-p differs from --print' >&2; exit 1; }; \
	diff -q <(./calendar -p 2024) <(./calendar --print 2024) \
	  || { echo '-p year differs from --print' >&2; exit 1; }; \
	./calendar -p >/dev/null 2>&1 && { echo '-p with no year should fail' >&2; exit 1; }; \
	shortonce="$$(./calendar -o 2024 2)"; \
	printf '%s' "$$shortonce" | grep -q 'February 2024'; \
	printf '%s' "$$shortonce" | grep -q 'Today'; \
	printf '%s' "$$shortonce" | grep -q 'n/p month' && { echo '-o printed the command hint' >&2; exit 1; }; \
	shorttest="$$(./calendar -t)"; \
	[[ "$$shorttest" =~ calendar:\ [0-9]+\ checks,\ 0\ failed ]] || { echo '-t failed' >&2; exit 1; }; \
	./calendar -x >/dev/null 2>&1 && { echo 'unknown short flag should fail' >&2; exit 1; }; \
	./calendar -op >/dev/null 2>&1 && { echo 'combined short flags should fail' >&2; exit 1; }; \
	echo '== commands =='; \
	session="$$(printf 'g 2024 2\ng 12 1999\ng 2 2024\nt\ng\n+0\nq\n' | ./calendar)"; \
	printf '%s' "$$session" | grep -q 'February 2024'; \
	printf '%s' "$$session" | grep -q 'December 1999'; \
	printf '%s' "$$session" | grep -q ' (day '; \
	printf '%s' "$$session" | grep -q 'Use g 2024-02'; \
	printf '%s' "$$session" | grep -q 'Unknown command'; \
	printf '%s' "$$session" | grep -q $$'\033' && { echo 'piped session included ANSI' >&2; exit 1; }; \
	bounds="$$(printf 'p\nn\nq\n' | ./calendar -2147483646 1)"; \
	printf '%s' "$$bounds" | grep -q 'That step leaves the supported years +/-1..2147483646.'; \
	printf '%s' "$$bounds" | grep -q '2147483646'; \
	echo '== time zones =='; \
	utc="$$(printf 'q\n' | TZ=UTC ./calendar)"; \
	printf '%s' "$$utc" | grep -q 'UTC (UTC+00:00)'; \
	empty="$$(printf 'q\n' | TZ= ./calendar)"; \
	printf '%s' "$$empty" | grep -q 'UTC (UTC+00:00)'; \
	cst="$$(printf 'q\n' | TZ=CST-8 ./calendar)"; \
	printf '%s' "$$cst" | grep -q 'CST (UTC+08:00)'; \
	quoted="$$(printf 'q\n' | TZ='<+08>-8' ./calendar)"; \
	printf '%s' "$$quoted" | grep -q '+08 (UTC+08:00)'; \
	missing="$$(printf 'q\n' | TZ=/no/such/zoneinfo ./calendar)"; \
	printf '%s' "$$missing" | grep -q 'The timezone could not be read. Showing UTC.'; \
	printf '%s' "$$missing" | grep -q 'UTC (UTC+00:00)'; \
	echo 'all shell checks passed'
	python3 -m unittest -v test_extended_years.py
