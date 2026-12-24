# gdb pretty-printer: one-line summaries for Rust structs and enums in the nvim debugger.
#
# 2026-12-25 미쿠 (마스터 "여기서 고쳐줘"): codelldb(LLDB 22, 23도 같음)가 Rust enum의 niche
# 배치를 잘못 읽어서 RawKind::Ident(".long")을 Punct('\b')나 Float(...)로 보여 줬다.
# gdb는 enum을 제대로 읽으므로 Rust 디버깅을 gdb DAP(rust-gdb --interpreter=dap)로 바꿨다.
# gdb DAP는 자식이 있는 값(struct·enum)의 값 칸을 비워 두므로, 여기서 한 줄 요약을 채운다:
#   lexeme = Lexeme {rawkind: RawKind::Ident(".long"), line: 1, col: 1}
# String·Vec·Option 등 Rust 표준 printer(rustlib/etc/gdb_*.py)가 있는 타입은 그쪽이 먼저 쓰인다
# (그 printer들은 objfile에 등록되고, 이 printer는 전역이라 나중에 찾는다).
import re

import gdb

MAX_LEN = 160
_busy = False  # format_string 안에서 이 printer가 자기 자신을 다시 부르지 않게


def _short(text):
    # jcc_as::tokenizer::RawKind::Ident  ->  RawKind::Ident (모듈 경로만 뺀다)
    text = re.sub(r"\b(?:[a-z_][a-z0-9_]*::)+(?=[A-Z])", "", text)
    if len(text) > MAX_LEN:
        text = text[: MAX_LEN - 1] + "…"
    return text


class RustSummary:
    def __init__(self, val):
        self.val = val

    def to_string(self):
        global _busy
        _busy = True
        try:
            return _short(self.val.format_string(pretty_structs=False, max_elements=200, max_depth=3))
        except gdb.error as e:
            return "<%s>" % e
        finally:
            _busy = False

    def children(self):
        t = self.val.type.strip_typedefs()
        for f in t.fields():
            if f.artificial or f.name is None or f.is_base_class:
                continue
            try:
                yield f.name, self.val[f.name]
            except gdb.error:
                continue


class RustRef:
    """&T / &mut T: 주소 대신 가리키는 값을 보여 준다 (codelldb와 같은 느낌)."""

    def __init__(self, val):
        self.val = val

    def to_string(self):
        if int(self.val) == 0:
            return "null"
        try:
            target = self.val.dereference()
            return "&" + _short(target.format_string(pretty_structs=False, max_elements=200, max_depth=3))
        except gdb.error as e:
            return "<%s>" % e

    def children(self):
        if int(self.val) == 0:
            return
        target = self.val.dereference()
        t = target.type.strip_typedefs()
        if t.code in (gdb.TYPE_CODE_STRUCT, gdb.TYPE_CODE_UNION):
            for f in t.fields():
                if f.artificial or f.name is None or f.is_base_class:
                    continue
                try:
                    yield f.name, target[f.name]
                except gdb.error:
                    continue


_SCALAR = (gdb.TYPE_CODE_CHAR, gdb.TYPE_CODE_INT, gdb.TYPE_CODE_BOOL, gdb.TYPE_CODE_FLT)


def _is_rust_named(t):
    return t.code in (gdb.TYPE_CODE_STRUCT, gdb.TYPE_CODE_UNION) and bool(t.name) and "::" in t.name


def _lookup(val):
    if _busy:
        return None
    t = val.type.strip_typedefs()
    if t.code in (gdb.TYPE_CODE_PTR, gdb.TYPE_CODE_REF):
        target = t.target().strip_typedefs()
        if _is_rust_named(target) or target.code in _SCALAR:
            return RustRef(val)
        return None
    if not _is_rust_named(t):
        return None  # Rust 경로 이름이 있는 타입만
    return RustSummary(val)


gdb.pretty_printers.append(_lookup)
