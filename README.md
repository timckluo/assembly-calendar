# Perpetual calendar

A text calendar for Linux x86-64. It covers the proleptic Gregorian calendar for years -2147483646 through -1 (BCE) and 1 through 2147483646 (CE), matches util-linux `cal` grids for CE dates, and reads commands from the keyboard.

The whole program is `calendar.asm`. It is NASM for the System V AMD64 ABI. It calls the kernel directly and does not link the C library. The same build and run notes are in the comment block at the top of that file, so the source stands on its own if this README is not beside it.

## Get the source

```sh
git clone https://github.com/timckluo/assembly-calendar.git
cd assembly-calendar
make
make test
```

The initial assembly implementation was created with Grok. Subsequent work,
including extended-year and BCE support, was developed with Codex assistance.

## What you need

- Linux on x86-64
- NASM, new enough for `-f elf64` (this tree was built with NASM 2.16.03)
- GNU `ld` from binutils
- For `make test` only: bash, `diff`, Python 3 (standard library), and util-linux `cal`

Check the tools:

```sh
nasm -v
ld --version
cal --version
```

No C compiler and no libc are required to build or run the program.

## Compile

From this directory:

```sh
nasm -f elf64 -g -F dwarf -o calendar.o calendar.asm
ld -nostdlib -no-pie -o calendar calendar.o
```

Or, with the Makefile:

```sh
make
```

`make` builds `./calendar`. The other targets are:

| Command     | What it does                                      |
| ----------- | ------------------------------------------------- |
| `make`      | Assemble and link `./calendar`                    |
| `make run`  | Build, then open this month and wait for commands |
| `make test` | Build, run the self-test, and compare grids      |
| `make clean`| Delete `./calendar` and `calendar.o`              |
| `make help` | Print those four targets                          |

`-g -F dwarf` stores debug line numbers in the object file. Drop both flags if you do not want them. Keep the rest of the link line:

- `-nostdlib` because the program has no C library calls. The entry point is `_start`.
- `-no-pie` because the code uses absolute addresses.
- The source ends with `.note.GNU-stack`, so the stack is non-executable.

The result is one static binary named `calendar`. Copy that file anywhere you can execute it. It still needs `/etc/localtime` or a `TZ` value if you want a local clock, and it reads zoneinfo files only when `TZ` names one.

To follow the source under the debugger after a debug build:

```sh
gdb ./calendar
```

## Run

```sh
./calendar                  # this month, then wait for commands
./calendar 2024             # all of 2024, then wait for commands
./calendar 2024 2           # February 2024, then wait for commands
./calendar -o               # this month, then exit
./calendar -o 2024          # all of 2024, then exit
./calendar -o 2024 2        # February 2024, then exit
./calendar -p 2024 2        # print February 2024 and exit
./calendar -p 2024          # print the year 2024 and exit
./calendar -t               # check the date math and the zone reader
./calendar -h               # usage
```

Each long option has a single-letter form. They mean the same thing:

| Short | Long | Effect |
| --- | --- | --- |
| `-o` | `--once` | Draw one page and exit |
| `-p` | `--print` | Write the grid only and exit |
| `-t` | `--test` | Run the self-test |
| `-h` | `--help` | Print usage |

Each letter is its own argument. A combined flag such as `-op` is rejected.

The year is the first number and the month is the second. `./calendar 2024 2` is February 2024. Month numbers are 1 through 12. Years are -2147483646..-1 and 1..2147483646; zero is rejected. `./calendar 0001 1` is January of year 1.

`-o` (`--once`) draws one page and exits. With no date it draws this month. With a year, or a year and a month, it draws that page. The page has the banner, the grid, today's date, and the local clock. It does not read commands, and it does not print the hint or the `>` prompt. On a terminal it still clears the screen, draws the title in bold, and marks today in reverse video.

`-p` (`--print`) writes only the grid and exits. It does not read the clock, so there is no "today", no footer, and no colour. That is the form to save or to compare with `cal`. It needs a year.

`-h` and `--help` print usage on standard output and exit 0. `-t` and `--test` print one summary line and exit 0 when every check passed, or 1 when any check failed. A bad argument (a year of 0, a month of 13, `-p` with no year, an unknown flag) prints usage on standard error and exits 1.

### Large years and BCE dates

```sh
./calendar --print 10000 2       # February 10000 CE
./calendar --print 2147483646    # largest supported year, matching this cal build
./calendar --print -1 2          # February of 1 BCE (includes day 29)
./calendar --once -44 3          # March of 44 BCE
printf 'g -1-12\nn\nq\n' | ./calendar   # December 1 BCE -> January 1 CE
```

Negative inputs use historical numbering: **-1 is 1 BCE, -2 is 2 BCE**.
There is **no year zero**. Both month and year navigation skip directly between
-1 and 1. Signed years work in CLI options and interactive `g` commands, including
`g-1-02`, `g -44/3`, and month-first `g 3 -44`.

Year labels retain all digits, with at least four magnitude digits: `10000`,
`-0001`, or `-2147483646`. A month heading longer than 20 characters is printed
in full above the unchanged day grid. Year banners remain centered in 66 columns.
The date arithmetic uses 64-bit day/month intermediates across the whole range.
`cal` does not accept BCE inputs; BCE grids are checked against Python's proleptic
Gregorian calendar after converting to astronomical numbering (`-1` becomes `0`).
This is a mathematical Gregorian projection, not a reconstruction of ancient
local calendars or Julian calendar dates.

### What the interactive screen looks like

Started on a terminal with no arguments, the program clears the screen and draws this month. A typical month view:

```text
Perpetual Calendar
Proleptic Gregorian calendar, years +/-1..2147483646; no year zero. Sunday first.

    December 2026
Su Mo Tu We Th Fr Sa
       1  2  3  4  5
 6  7  8  9 10 11 12
13 14 15 16 17 18 19
20 21 22 23 24 25 26
27 28 29 30 31
```

Under the grid:

```text
Today  Sunday, 6 December 2026 (day 340 of 365)
Local  20:15:03 CST (UTC+08:00)
Month  31 days, common year

n/p month   N/P year   g YYYY-MM   y year   m month   t today   h help   q quit
>
```

The times above are an example for 6 December 2026 in Asia/Taipei (UTC+8, abbreviation CST). Your clock and zone replace them.

- **Today** is the local civil date, plus that date's day of the year. The day number stays on today even when another month is on screen.
- **Local** is the local time, the zone abbreviation, and the offset from UTC. The offset is always `UTC±HH:MM`. A non-zero seconds field adds `:SS`, so eight hours east is `UTC+08:00` and five hours, thirty minutes, and one second east is `UTC+05:30:01`.
- **Month** is the length of the month on screen, and whether that year is a leap year or a common year.
- In year view the third line is `Year   2024, leap year, 366 days` (or `common year, 365 days`).

The hint and the `>` prompt sit under those lines. Type a command and press Enter.

On a terminal the title is bold and, in month view, today's number is drawn in reverse video. `--once` does this too. Output that is piped, redirected, or produced by `--print` is plain text with no clear-screen and no highlight. The year view is about 40 lines, so a 24-line terminal scrolls it. The month view fits.

End of file on standard input (Ctrl-D at the prompt, or the end of a pipe) exits 0. Each command is one line. A line longer than 158 characters is kept up to that length and the rest of the line is discarded.

A status line appears once, just above the prompt, when a command cannot be applied. The next successful redraw drops it.

### Commands

Single letters are case-sensitive. `n` is next month and `N` is next year. Whole words are not case-sensitive: `Next`, `TODAY`, and `Quit` all work.

| You type | Effect |
| --- | --- |
| `n`, `j`, `>`, `next` | Next month |
| `p`, `k`, `<`, `prev`, `previous` | Previous month |
| `+`, `-`, `+m`, `-m` | One month forward or back |
| `N`, `+y` | Next year |
| `P`, `-y` | Previous year |
| `+3`, `-12` | Move forward or back by that many months |
| `g 2024-02`, `g2024-02` | Go to February 2024. Digits may follow `g` directly |
| `g 2024/2`, `g 2024 2` | The same month, other separators |
| `g 2 2024`, `g 2-2024` | Month first, when the other number is greater than 12 |
| `g 2-3` | March of year 2. If both numbers are 1..12, the first is the year |
| `g 2024`, `go 2024`, `goto 2024` | Show the whole year |
| `y`, `year` | Year view of the year currently on screen |
| `m`, `month` | Month view |
| `t`, `.`, `today` | Back to today's month |
| `h`, `?`, `help` | Show the longer help text |
| `q`, `quit`, `exit` | Leave |

`+0` and any text that is not a command print `Unknown command. Press h for help.` `g` with no date prints the same message as a date the program cannot read:

```text
Use g 2024-02, g 2024 2, or g 2 2024. Years are +/-1..2147483646; zero is invalid.
```

Moving below -2147483646 or above 2147483646 leaves the calendar where it is and prints:

```text
That step leaves the supported years +/-1..2147483646.
```

### Examples

Open February 2024, look at the whole year, come back to today, and quit. This is a pipe, so the screens are printed one after another with no colour:

```sh
printf 'g 2024 2\ny\nt\nq\n' | ./calendar
```

Show this month and return to the shell:

```sh
./calendar -o
```

Show February 2024 the same way, with today's date under the grid, and return:

```sh
./calendar -o 2024 2
```

Print a month into a file:

```sh
./calendar --print 2024 2 > february-2024.txt
```

Show the same month another way and stop at the first difference. There should be none:

```sh
diff -u <(./calendar --print 2024 2) <(cal --reform=gregorian 2 2024)
```

`cal` takes the month and then the year. This program takes the year and then the month.

Force a zone for one run:

```sh
TZ=UTC ./calendar
TZ=America/New_York ./calendar
TZ='EST5EDT,M3.2.0,M11.1.0' ./calendar
```

## The calendar

The week starts on Sunday. A month is eight lines with 20-column day rows: a centered title, `Su Mo Tu We Th Fr Sa`, and six week rows. A year is 66 columns: the signed year centered with at least four magnitude digits, a blank line, then four rows of three months with three spaces between months. In that year page each month title is the name only (`January`, not `January 2024`).

A year is a leap year when it is divisible by 4, except a century year, which is a leap year only when it is divisible by 400. So 2000 and 2024 are leap years, and 1900 is not. February has 29 days in a leap year. For BCE dates, apply the rule to astronomical year `civil year + 1`; for example, -1 (1 BCE) is a leap year, while -101 (101 BCE) is not. That is the proleptic Gregorian calendar.

Historical calendars skipped days when a country adopted the Gregorian reform (4 October 1582 was followed by 15 October in Rome; Britain skipped 3–13 September 1752). This program does not skip those days. util-linux `cal` without a reform flag still shows the British skip, so September 1752 will not match. Compare with the Gregorian reform flag:

```sh
diff -u <(./calendar --print 1752 9) <(cal --reform=gregorian 9 1752)
diff -u <(./calendar --print 2024) <(cal --reform=gregorian 2024)
```

Weekdays come from signed 64-bit Gregorian day counts, with Sunday as 0. 1 January of year 1 is a Monday. 1 January 1970 is a Thursday.

## Time zone

The date and clock come from `clock_gettime(CLOCK_REALTIME)` plus a zone offset. `--print` and `--test` do not need the live clock for the grid. The interactive footer does.

How `TZ` is chosen:

1. If `TZ` is unset, the program reads `/etc/localtime`.
2. If `TZ` is empty, the zone is UTC.
3. A leading `:` on `TZ` is ignored (`:America/New_York` is `America/New_York`).
4. If the value contains `/`, it is a zoneinfo file. An absolute path is opened as given. Any other path is `TZDIR/name` when `TZDIR` is set and non-empty, and `/usr/share/zoneinfo/name` otherwise.
5. If the value has no `/`, it is parsed as a POSIX TZ string. When that parse fails, the same text is tried as a zoneinfo name under `TZDIR` or `/usr/share/zoneinfo`.
6. When the file cannot be read or is not a TZif file, the program uses UTC and prints `The timezone could not be read. Showing UTC.`

### POSIX strings

The form is:

```text
std offset [ dst [offset] [,start[/time],end[/time]] ]
```

- `std` and `dst` are at least three letters, or a quoted name of at least three characters such as `<+08>`.
- `offset` is `[+|-]hh[:mm[:ss]]`. Hours run from 0 to 167. No sign, or `+`, means hours west of UTC. `-` means east. `CST-8` and `<+08>-8` are both 8 hours east of UTC.
- If `dst` is present and its offset is omitted, daylight time is one hour east of standard time.
- `start` and `end` are POSIX rules: `Jn` (day of year, 1..365, leap day does not count), `n` (day of year, 0..365, leap day counts), or `Mm.w.d` (month, week 1..5, weekday 0=Sunday..6=Saturday; week 5 means the last such weekday). The default time is 02:00:00. The start transition is evaluated in standard time and the end transition in daylight time.
- When the rules are omitted, this program uses the common United States rule `M3.2.0/2,M11.1.0/2`, evaluated in that zone's own wall clock. `EST5EDT` therefore changes on the second Sunday in March and the first Sunday in November.

glibc treats a missing rule by reading `/usr/share/zoneinfo/posixrules` and shifting those transitions by the difference between the two standard offsets. On this machine that file is `America/New_York`. `EST5EDT` matches glibc. `CET-1CEST` does not, because glibc moves the New York transitions to Central European offsets and this program keeps the U.S. wall-clock dates. Spell the rule you want:

```sh
TZ='CET-1CEST,M3.5.0,M10.5.0/3' ./calendar
```

### Zoneinfo files

The program reads TZif versions 1, 2, and 3, up to 8192 bytes. A version 2 or 3 file uses the 64-bit transition table. The abbreviation is the designator string from the file, at most 15 characters. A file that is larger than 8192 bytes, or that is cut off before the table this program needs, falls back to UTC with the status line above.

## Test

```sh
make test
```

The test target:

1. Builds `./calendar` if it is out of date.
2. Runs `./calendar --test`. The line `calendar: N checks, 0 failed` means the civil-date arithmetic, month grids, POSIX samples, and a few TZif files (Asia/Taipei, America/New_York, UTC) agreed with the built-in oracles.
3. Compares printed months and years with `cal --reform=gregorian`, including years above 9999, then checks piped commands and `TZ` values.
4. Runs Python standard-library regression tests for BCE dates, very large years, range/overflow rejection, full titles, and navigation across the BCE/CE boundary.

Run the pieces yourself:

```sh
./calendar --test
diff -u <(./calendar --print 2024 2) <(cal --reform=gregorian 2 2024)
diff -u <(./calendar --print 1900) <(cal --reform=gregorian 1900)
printf 'q\n' | TZ=UTC ./calendar
```

`./calendar --test` does not need `cal`. The `diff` lines do.

## Files

| File           | Role                                              |
| -------------- | ------------------------------------------------- |
| `calendar.asm` | Source. Build notes are in the header comment.   |
| `Makefile`     | `make`, `make run`, `make test`, `make clean`.   |
| `README.md`    | This guide.                                       |
| `test_extended_years.py` | Extended-year and BCE regression tests. |
| `calendar.o`   | Object file. `make clean` deletes it.            |
| `calendar`     | The program. `make clean` deletes it.            |

## Limits

- Civil years must be in -2147483646..-1 or 1..2147483646. Zero, out-of-range numbers, and decimal overflow are rejected.
- One TZif file is read up to 8192 bytes.
- Commands are taken from standard input, one byte at a time, one line at a time.
- The zone is resolved once, for the current UTC instant, when the program starts. It is not recomputed if you leave that process running across a daylight-saving transition.
- There is no Julian calendar and no per-country reform date.
