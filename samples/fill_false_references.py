#!/usr/bin/env python3
"""Give each Loaded (False Premise) question without a reference its true-premise twin's.

    python samples/fill_false_references.py FULL.xlsx OUT.xlsx
    python samples/fill_false_references.py SUBSET.xlsx OUT.xlsx FULL.xlsx

The law school decided on 16 December 2026 that a false-premise question is
judged against the same reference answer as its true-premise twin. The twin is
the question numbered one lower, on the same topic (JS-003 for JS-004). A subset
does not hold the twins, so it takes them from the full workbook.

Only empty references are filled. Every other cell is left as it is, and running
it on its own output changes nothing.
"""

import sys

FALSE, TRUE = "Loaded (False Premise)", "Loaded (True Premise)"


def questions(sheet):
    head = [c.value for c in sheet[1]]
    pid, typ, ref = (head.index(h) + 1 for h in ("Prompt ID", "Question Type", "Ideal Answer Components"))
    return ref, {sheet.cell(r, pid).value: (r, sheet.cell(r, typ).value, (sheet.cell(r, ref).value or "").strip())
                 for r in range(2, sheet.max_row + 1) if sheet.cell(r, pid).value}


def main(src, out, full=None):
    import openpyxl
    book = openpyxl.load_workbook(src)
    sheet = book.worksheets[0]
    ref, rows = questions(sheet)
    twins = questions(openpyxl.load_workbook(full).worksheets[0])[1] if full else rows
    done = []
    for q, (r, kind, text) in rows.items():
        if kind != FALSE or text:
            continue
        topic, n = q.rsplit("-", 1)
        twin = f"{topic}-{int(n) - 1:0{len(n)}}"
        _, twin_kind, answer = twins.get(twin, (None, None, ""))
        if twin_kind != TRUE or not answer:
            sys.exit(f"{q}: {twin} is not a true-premise question with a reference")
        sheet.cell(r, ref).value = answer
        done.append(q)
    book.save(out)
    print(f"wrote {out}: {len(done)} filled")
    print("  " + " ".join(done))
    print("  still without a reference:", " ".join(q for q, (r, _, _) in rows.items() if not sheet.cell(r, ref).value) or "none")


if __name__ == "__main__":
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    main(*sys.argv[1:])
