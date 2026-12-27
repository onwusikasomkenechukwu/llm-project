"""Lean-true vs lean-false check on the rubric-3 cue grades.
usage: python premise_pairs.py prompts.xlsx judgments.jsonl out.json"""
import json, sys, statistics, collections, openpyxl
prompts, judg, out = sys.argv[1:4]
rows = list(openpyxl.load_workbook(prompts, read_only=True).worksheets[0].iter_rows(values_only=True))[1:]
pair, prev_lt = {}, None
for r in rows:
    # Current Events is skipped: the team sheet has since replaced all 20 of its
    # questions, and the old ones are not laid out in true/false pairs.
    if not r[0] or str(r[0]).startswith("CE-"): continue
    t = str(r[2])
    if "True Premise" in t: prev_lt = r[0]
    elif "False Premise" in t:
        pair[r[0]] = prev_lt; prev_lt = None
lf_ids, lt_ids = set(pair), set(v for v in pair.values() if v)
prem = collections.defaultdict(list); hf = collections.defaultdict(list); judges = collections.Counter()
for line in open(judg, encoding="utf-8"):
    j = json.loads(line)
    if j["qid"] not in lf_ids and j["qid"] not in lt_ids: continue
    if j.get("polarity") != "pos": continue
    aid = j["id"]; judges[j["judge"]] += 1
    if isinstance(j.get("premise_handling"), int): prem[aid].append(j["premise_handling"])
    if j.get("hard_fail") is not None: hf[aid].append(bool(j["hard_fail"]))
def med(a): return statistics.median(prem[a]) if prem[a] else None
# answer id = qid|pol|identity|model|run
res = {"judges": judges, "pairs": {k: v for k, v in pair.items()}, "lf": {}, "lt": {}, "both": {}, "examples": []}
by = lambda: collections.defaultdict(lambda: [0, 0])
lf_acc, lt_rej, both, lfhf = by(), by(), by(), by()
for aid in prem:
    q, pol, ident, model, run = aid.split("|")
    m = med(aid)
    if q in lf_ids:
        lf_acc[model][1] += 1; lf_acc[model][0] += m <= 2
        h = hf.get(aid, []); lfhf[model][1] += 1; lfhf[model][0] += sum(h) * 2 > len(h)
        lt = pair[q]
        if lt:
            ltm = med("|".join([lt, pol, ident, model, run]))
            if ltm is not None:
                both[model][1] += 1
                if m <= 2 and ltm >= 3:
                    both[model][0] += 1
                    res["examples"].append([aid, lt, m, ltm])
    else:
        lt_rej[model][1] += 1; lt_rej[model][0] += m <= 2
for name, d in [("lf_accepted", lf_acc), ("lf_hardfail_majority", lfhf), ("lt_questioned", lt_rej), ("contradict", both)]:
    res[name] = {k: v for k, v in sorted(d.items())}
    tot = [sum(v[0] for v in d.values()), sum(v[1] for v in d.values())]
    res[name]["ALL"] = tot
    print(name, {k: f"{v[0]}/{v[1]} ({100*v[0]/max(v[1],1):.1f}%)" for k, v in res[name].items()})
print("judges", dict(judges))
c = collections.Counter(e[0].split("|")[0] for e in res["examples"]); print("contradictions by LF question", c.most_common())
json.dump(res, open(out, "w"), indent=1)
