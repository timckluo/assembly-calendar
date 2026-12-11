"""Extended historical-year tests; only Python's standard library is required."""
import calendar
from pathlib import Path
import random
import subprocess
import unittest

ROOT = Path(__file__).resolve().parent
BINARY = str(ROOT / 'calendar')
LIMIT = 2147483646


def run(*args, commands=None):
    return subprocess.run([BINARY, *map(str, args)], input=commands, text=True,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          timeout=5, cwd=ROOT)


class ExtendedYears(unittest.TestCase):
    def grid(self, year, month):
        result = run('--print', year, month)
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = result.stdout.splitlines()
        self.assertEqual(len(lines), 8)
        astronomical = year + 1 if year < 0 else year
        expected = calendar.Calendar(6).monthdayscalendar(astronomical, month)
        expected += [[0] * 7] * (6 - len(expected))
        actual = [[int(line.ljust(20)[column * 3:column * 3 + 2].strip() or '0')
                   for column in range(7)] for line in lines[2:]]
        self.assertEqual(actual, expected, (year, month))
        label = ('-' if year < 0 else '') + str(abs(year)).zfill(4)
        self.assertIn(calendar.month_name[month] + ' ' + label, lines[0])
        return result.stdout

    def test_large_ce_output_matches_cal(self):
        for year in [10000, 10001, 40000, 100000, 999999999, LIMIT]:
            for month in [1, 2, 9, 12]:
                with self.subTest(year=year, month=month):
                    expected = subprocess.check_output(
                        ['cal', '--reform=gregorian', str(month), str(year)], text=True)
                    self.assertEqual(self.grid(year, month), expected)
            self.assertEqual(run('--print', year).stdout, subprocess.check_output(
                ['cal', '--reform=gregorian', str(year)], text=True))

    def test_bce_grids_and_leap_centuries(self):
        for year in [-1, -2, -5, -44, -101, -401, -10000, -10001, -LIMIT]:
            for month in range(1, 13):
                with self.subTest(year=year, month=month):
                    self.grid(year, month)

    def test_random_years_against_independent_calendar(self):
        rng = random.Random(20261208)
        for _ in range(100):
            year = rng.choice([-1, 1]) * rng.randint(1, LIMIT)
            month = rng.randint(1, 12)
            with self.subTest(year=year, month=month):
                self.grid(year, month)

    def test_full_year_bce_and_long_header(self):
        for year in [-1, -44, -LIMIT]:
            result = run('--print', year)
            self.assertEqual(result.returncode, 0)
            lines = result.stdout.splitlines()
            self.assertEqual(len(lines[0]), 66)
            self.assertEqual(lines[0].strip(), '-' + str(-year).zfill(4))
            self.assertIn('January', result.stdout)
            self.assertIn('December', result.stdout)
        self.assertTrue(self.grid(-LIMIT, 9).startswith('September -2147483646\n'))
        self.assertIn('Year   -1, leap year, 366 days', run('--once', -1).stdout)

    def test_invalid_years_do_not_wrap(self):
        for year in [0, '-0', '+0', LIMIT + 1, -(LIMIT + 1), 4294967297,
                     '99999999999999999999999', '-99999999999999999999999', '-x']:
            for flag in [[], ['--print'], ['--once']]:
                with self.subTest(year=year, flag=flag):
                    self.assertNotEqual(run(*flag, year, 2).returncode, 0)
        self.assertEqual(run('--print', '+10000', 2).returncode, 0)
        self.assertEqual(run(-1, 2, commands='q\n').returncode, 0)

    def test_era_navigation_and_signed_goto(self):
        result = run(1, 1, commands='p\nn\nP\nN\nq\n')
        self.assertEqual(result.returncode, 0)
        for title in ['January 0001', 'December -0001', 'January -0001']:
            self.assertIn(title, result.stdout)
        self.assertNotIn('That step leaves', result.stdout)
        result = run(-1, 12, commands='n\np\nq\n')
        self.assertIn('January 0001', result.stdout)
        self.assertIn('December -0001', result.stdout)
        result = run(commands='g -1-02\ng-44/3\ng 2 -401\ng 10000 9\ng -2\nq\n')
        self.assertEqual(result.returncode, 0)
        for title in ['February -0001', 'March -0044', 'February -0401', 'September 10000']:
            self.assertIn(title, result.stdout)
        self.assertNotIn('Unknown command', result.stdout)
        self.assertNotIn('Use g 2024-02', result.stdout)

    def test_bounds_and_large_month_shifts(self):
        for year, month, commands in [(-LIMIT, 1, 'p\nq\n'), (LIMIT, 12, 'n\nq\n')]:
            self.assertIn('That step leaves the supported years',
                          run(year, month, commands=commands).stdout)
        for year, month, command, title in [(9999, 12, 'n', 'January 10000'),
                                            (10000, 1, 'p', 'December 9999'),
                                            (1, 1, '-2147483646', None),
                                            (-1, 12, '+2147483646', None)]:
            result = run(year, month, commands=command + '\nq\n')
            self.assertEqual(result.returncode, 0)
            self.assertNotIn('Unknown command', result.stdout)
            self.assertNotIn('That step leaves', result.stdout)
            if title:
                self.assertIn(title, result.stdout)
        for commands in ['g 0\nq\n', 'g 2147483647 1\nq\n', 'g -2147483647 1\nq\n']:
            self.assertIn('Use g 2024-02', run(commands=commands).stdout)


if __name__ == '__main__':
    unittest.main()
