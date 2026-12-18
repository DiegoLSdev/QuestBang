"""Reads a Lua table literal (pfQuest db files) as data, without running any Lua."""
import re

TOKEN = re.compile(r'\s*(?:(--[^\n]*)|(\[\[.*?\]\])|("(?:[^"\\]|\\.)*")|(-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)|([A-Za-z_][A-Za-z0-9_]*)|(.))', re.S)

def tokens(text):
    pos = 0
    n = len(text)
    while pos < n:
        m = TOKEN.match(text, pos)
        if not m:
            break
        pos = m.end()
        comment, longstr, string, number, name, sym = m.groups()
        if comment is not None:
            continue
        if longstr is not None:
            yield ('str', longstr[2:-2])
        elif string is not None:
            yield ('str', bytes(string[1:-1], 'utf-8').decode('unicode_escape'))
        elif number is not None:
            yield ('num', float(number) if ('.' in number or 'e' in number.lower()) else int(number))
        elif name is not None:
            yield ('name', name)
        elif sym is not None and not sym.isspace():
            yield ('sym', sym)

class Parser:
    def __init__(self, text):
        self.toks = list(tokens(text))
        self.i = 0
    def peek(self):
        return self.toks[self.i] if self.i < len(self.toks) else (None, None)
    def next(self):
        t = self.peek(); self.i += 1; return t
    def expect(self, val):
        t = self.next()
        assert t[1] == val, (t, val, self.i)
    def value(self):
        kind, v = self.next()
        if kind == 'sym' and v == '{':
            return self.table()
        if kind == 'sym' and v == '-':
            k2, v2 = self.next(); return -v2
        if kind in ('num', 'str'):
            return v
        if kind == 'name':
            return {'true': True, 'false': False, 'nil': None}.get(v, v)
        raise ValueError((kind, v, self.i))
    def table(self):
        out = {}
        idx = 1
        while True:
            kind, v = self.peek()
            if kind == 'sym' and v == '}':
                self.next(); return out
            if kind == 'sym' and v == '[':
                self.next(); key = self.value(); self.expect(']'); self.expect('='); out[key] = self.value()
            elif kind == 'name' and self.toks[self.i + 1][1] == '=':
                self.next(); self.next(); out[v] = self.value()
            else:
                out[idx] = self.value(); idx += 1
            kind, v = self.peek()
            if kind == 'sym' and v in (',', ';'):
                self.next()

def read_pfdb(path):
    """pfDB["x"]["data"] = { ... } -> the table."""
    text = open(path, encoding='utf-8').read()
    start = text.index('= {', text.index('pfDB[')) + 2
    p = Parser(text[start:])
    p.expect('{')
    return p.table()
