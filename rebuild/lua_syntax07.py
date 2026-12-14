"""Guard against malformed adjacent numeral and concatenation tokens.

This is a targeted conservative source check, not a full Lua parser.
The generated mission also has an optional compiler regression test.
"""
import re

# A decimal digit immediately followed by '..' is ambiguous in Lua.
# Generated mission source must separate the tokens, even in diagnostics.
BAD=re.compile(rb'\d\.\.')


def check_numeric_concat(raw):
    m=BAD.search(raw)
    if m:
        line=raw.count(b'\n',0,m.start())+1
        raise ValueError(f'Generated Lua line {line}: ambiguous numeral concatenation; parenthesize or add whitespace')
