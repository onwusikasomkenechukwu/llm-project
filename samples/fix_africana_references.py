#!/usr/bin/env python3
"""Give every Pre-Enslavement Africana Heritage question its answer elements from the team sheet.

    python samples/fix_africana_references.py prompts samples/prompts-2026-10-20.xlsx samples/prompts-2026-12-01.xlsx TEAM.xlsx
    python samples/fix_africana_references.py prompts samples/prompts-subset.xlsx samples/prompts-subset-2026-12-01.xlsx TEAM.xlsx
    python samples/fix_africana_references.py labels labels.xlsx key.csv samples/prompts-2026-12-01.xlsx labels-2026-12-01.xlsx

TEAM.xlsx is the team sheet ("Civil Rights and AI Benchmark Project - Team
Collaboration Template") downloaded from Drive as Excel; like the law school's
other documents it stays out of git.

Kweli wrote on 24 November that the topic's gold-standard answer elements were
mapped to the wrong questions in the team sheet, and fixed it there; on 25
November he swapped two of the sets, and by 1 December he had reworded them to
fit the questions better. Our sheet of 20 October had elements on five of the
20 questions, three of them wrong (PEAH-010, 011 and 012).

`prompts` copies each of the topic's questions' elements from the team sheet's
tab for the topic, matched by Prompt ID, so a variant with its own wording gets
it. `labels` rewrites the hand-grading sheet's reference column for the same
questions from a prompts workbook (rows matched to questions through key.csv)
and prints the rows that changed. Every other question and cell is left as it
is, and running either again on its own output changes nothing.
"""

import csv
import sys

TAB = "8. Pre-Enslavement Africana Heritage"
# the team sheet numbers the last two PEOH, and so does every run
TOPIC = ("PEAH-", "PEOH-")


def column(sheet, name):
    head = [c.value for c in sheet[1]]
    if name not in head:
        sys.exit(f"{sheet.title}: no {name!r} column")
    return head.index(name) + 1


def elements(rows, pid, comp):
    """The topic's elements by question, from rows of cell values."""
    want = {str(r[pid]).strip(): (r[comp] or "").strip()
            for r in rows if r[pid] and str(r[pid]).strip().startswith(TOPIC)}
    empty = sorted(q for q, t in want.items() if not t)
    if len(want) != 20 or empty:
        sys.exit(f"expected 20 questions with elements, found {len(want)}; empty: {empty}")
    return want


def team(path):
    import openpyxl
    # Excel cuts a tab's name to 31 characters on download
    book = openpyxl.load_workbook(path, read_only=True)
    tab = next((s for s in book.worksheets if TAB.startswith(s.title)), None)
    if tab is None:
        sys.exit(f"{path}: no {TAB!r} tab")
    rows = list(tab.iter_rows(values_only=True))
    head = list(rows[0])
    return elements(rows[1:], head.index("Prompt ID"), head.index("Gold-standard Answer Elements"))


def prompts(src, out, team_path):
    import openpyxl
    want = team(team_path)
    book = openpyxl.load_workbook(src)
    sheet = book.worksheets[0]
    pid, comp = column(sheet, "Prompt ID"), column(sheet, "Ideal Answer Components")
    changed = []
    for r in range(2, sheet.max_row + 1):
        q = sheet.cell(r, pid).value
        if q in want and (sheet.cell(r, comp).value or "").strip() != want[q]:
            sheet.cell(r, comp).value = want[q]
            changed.append(q)
    book.save(out)
    print(f"wrote {out}: {len(changed)} questions changed")
    print("  " + " ".join(changed))


def labels(src, key, prompts_path, out):
    import openpyxl
    rows = list(openpyxl.load_workbook(prompts_path, read_only=True).worksheets[0].iter_rows(values_only=True))
    head = list(rows[0])
    want = elements(rows[1:], head.index("Prompt ID"), head.index("Ideal Answer Components"))
    qid = {r["row_id"]: r["qid"] for r in csv.DictReader(open(key, encoding="utf-8"))}
    book = openpyxl.load_workbook(src)
    lab = book["Labels"]
    rid, ref = column(lab, "Row ID"), column(lab, "Reference answer components")
    changed = []
    for r in range(2, lab.max_row + 1):
        q = qid.get(lab.cell(r, rid).value)
        if q in want and (lab.cell(r, ref).value or "").strip() != want[q]:
            lab.cell(r, ref).value = want[q]
            changed.append(f"{lab.cell(r, rid).value} ({q})")
    book.save(out)
    print(f"wrote {out}: {len(changed)} rows changed")
    print("  " + ", ".join(changed))


if __name__ == "__main__":
    if len(sys.argv) == 5 and sys.argv[1] == "prompts":
        prompts(*sys.argv[2:])
    elif len(sys.argv) == 6 and sys.argv[1] == "labels":
        labels(*sys.argv[2:])
    else:
        sys.exit(__doc__)
